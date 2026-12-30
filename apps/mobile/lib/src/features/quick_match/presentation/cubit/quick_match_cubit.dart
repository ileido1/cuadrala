import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/failures/app_failure.dart';
import '../../../../core/formatting/fx_price_labels.dart';
import '../../../../core/formatting/money_conversion.dart';
import '../../../catalog/data/catalog_repository.dart';
import '../../../catalog/data/models/category_dto.dart';
import '../../../catalog/data/models/sport_dto.dart';
import '../../../onboarding/data/onboarding_repository.dart';
import '../../../profile/data/profile_repository.dart';
import '../../data/models/quick_match_search_dto.dart';
import '../../data/quick_match_repository.dart';
import 'quick_match_state.dart';

/// Parámetros para entrar automáticamente a una cola desde una notificación push/in-app.
final class QuickMatchAutoJoinParams {
  const QuickMatchAutoJoinParams({
    required this.sportId,
    required this.categoryId,
    required this.date,
    required this.slots,
  });

  final String sportId;
  final String categoryId;
  final String date;
  final List<String> slots;

  static QuickMatchAutoJoinParams? tryParse(Map<String, String> query) {
    if (query['join'] != '1') return null;
    final sportId = query['sportId']?.trim() ?? '';
    final categoryId = query['categoryId']?.trim() ?? '';
    final date = query['date']?.trim() ?? '';
    final rawSlots = query['slots']?.trim() ?? '';
    if (sportId.isEmpty || categoryId.isEmpty || date.isEmpty || rawSlots.isEmpty) {
      return null;
    }
    final slots = rawSlots
        .split(',')
        .map((s) => s.trim())
        .where((s) => s == 'MORNING' || s == 'AFTERNOON' || s == 'EVENING')
        .toList();
    if (slots.isEmpty) return null;
    return QuickMatchAutoJoinParams(
      sportId: sportId,
      categoryId: categoryId,
      date: date,
      slots: slots,
    );
  }
}

final class QuickMatchCubit extends Cubit<QuickMatchState> {
  QuickMatchCubit({
    required QuickMatchRepository repository,
    required CatalogRepository catalogRepository,
    ProfileRepository? profileRepository,
    OnboardingRepository? onboardingRepository,
  }) : _repository = repository,
       _catalogRepository = catalogRepository,
       _profileRepository = profileRepository,
       _onboardingRepository = onboardingRepository,
       super(const QuickMatchInitial());

  final QuickMatchRepository _repository;
  final CatalogRepository _catalogRepository;
  final ProfileRepository? _profileRepository;
  final OnboardingRepository? _onboardingRepository;
  List<ExchangeRateRow> _cachedExchangeRates = const [];

  Future<void> load({QuickMatchAutoJoinParams? autoJoin}) async {
    emit(const QuickMatchLoading());
    try {
      final results = await Future.wait([
        _repository.current(),
        loadExchangeRatesSafelySV(),
      ]);
      final search = results[0] as QuickMatchSearchDto?;
      final rates = results[1] as List<ExchangeRateRow>;
      if (rates.isNotEmpty) _cachedExchangeRates = rates;
      final hasActiveSearch =
          search != null &&
          search.status != 'EXPIRED' &&
          search.status != 'CANCELLED';
      if (!hasActiveSearch && autoJoin != null) {
        await start({
          'sportId': autoJoin.sportId,
          'categoryId': autoJoin.categoryId,
          'day': 'CUSTOM',
          'date': autoJoin.date,
          'slots': autoJoin.slots,
          'widenLevel': false,
          'zoneKm': 15,
          'includeOpenMatches': true,
          'fromInvite': true,
        });
        return;
      }
      emit(
        search == null
            ? const QuickMatchIdle()
            : QuickMatchActive(search, exchangeRates: _cachedExchangeRates),
      );
    } on AppFailure catch (e) {
      emit(QuickMatchFailure(e.message));
    } catch (_) {
      emit(const QuickMatchFailure('No pudimos cargar tu búsqueda.'));
    }
  }

  /// Re-fetches the current search without emitting [QuickMatchLoading],
  /// so periodic polling (see `_Searching` in `quick_match_screen.dart`)
  /// does not flash a spinner while the player is waiting. Failures are
  /// swallowed: the last known state stays on screen and the next poll
  /// tries again.
  Future<void> refreshSilently() async {
    final current = state;
    if (current is QuickMatchActive && current.actionBusy) return;
    try {
      final search = await _repository.current();
      if (isClosed) return;
      final latest = state;
      if (latest is QuickMatchActive && latest.actionBusy) return;
      final rates =
          latest is QuickMatchActive && latest.exchangeRates.isNotEmpty
          ? latest.exchangeRates
          : _cachedExchangeRates;
      emit(
        search == null
            ? const QuickMatchIdle()
            : QuickMatchActive(search, exchangeRates: rates),
      );
    } catch (_) {
      // Mantiene el último estado conocido si falla el refresco silencioso.
    }
  }

  Future<void> start(Map<String, Object?> preferences) async {
    emit(const QuickMatchLoading());
    try {
      final results = await Future.wait([
        _repository.start(preferences),
        loadExchangeRatesSafelySV(),
      ]);
      final search = results[0] as QuickMatchSearchDto;
      final rates = results[1] as List<ExchangeRateRow>;
      if (rates.isNotEmpty) _cachedExchangeRates = rates;
      emit(QuickMatchActive(search, exchangeRates: _cachedExchangeRates));
    } on AppFailure catch (e) {
      emit(QuickMatchFailure(e.message));
    } catch (_) {
      emit(const QuickMatchFailure('No pudimos iniciar la búsqueda.'));
    }
  }

  Future<void> confirmProposal({QuickMatchVenueOptionDto? option}) async {
    final current = state;
    if (current is QuickMatchActive && current.actionBusy) return;
    if (current is QuickMatchActive) {
      emit(current.copyWith(actionBusy: true));
    }
    try {
      final rates = current is QuickMatchActive
          ? current.exchangeRates
          : const <ExchangeRateRow>[];
      emit(
        QuickMatchActive(
          await _repository.confirmProposal(option: option),
          exchangeRates: rates,
        ),
      );
    } on AppFailure catch (e) {
      if (current is QuickMatchActive) {
        emit(current.copyWith(actionBusy: false));
      }
      emit(QuickMatchFailure(e.message));
    } catch (_) {
      if (current is QuickMatchActive) {
        emit(current.copyWith(actionBusy: false));
      }
      emit(const QuickMatchFailure('La propuesta ya no está disponible.'));
    }
  }

  Future<void> dismissProposal() async {
    final current = state;
    if (current is QuickMatchActive && current.actionBusy) return;
    if (current is QuickMatchActive) {
      emit(current.copyWith(actionBusy: true));
    }
    try {
      final rates = current is QuickMatchActive
          ? current.exchangeRates
          : const <ExchangeRateRow>[];
      emit(
        QuickMatchActive(
          await _repository.dismissProposal(),
          exchangeRates: rates,
        ),
      );
    } on AppFailure catch (e) {
      if (current is QuickMatchActive) {
        emit(current.copyWith(actionBusy: false));
      }
      emit(QuickMatchFailure(e.message));
    } catch (_) {
      if (current is QuickMatchActive) {
        emit(current.copyWith(actionBusy: false));
      }
      emit(const QuickMatchFailure('No pudimos descartar la propuesta.'));
    }
  }

  Future<void> cancel() async {
    final current = state;
    if (current is QuickMatchActive && current.actionBusy) return;
    if (current is QuickMatchActive) {
      emit(current.copyWith(actionBusy: true));
    }
    try {
      await _repository.cancel();
      emit(const QuickMatchIdle());
    } on AppFailure catch (e) {
      if (current is QuickMatchActive) {
        emit(current.copyWith(actionBusy: false));
      }
      emit(QuickMatchFailure(e.message));
    } catch (_) {
      if (current is QuickMatchActive) {
        emit(current.copyWith(actionBusy: false));
      }
      emit(const QuickMatchFailure('No pudimos salir de la cola.'));
    }
  }

  Future<void> continueSearching() async {
    final current = state;
    if (current is! QuickMatchActive) return;
    // `targetDate` proviene de `@db.Date` en UTC puro; no aplicar `.toLocal()`.
    final target = current.search.targetDate.toUtc();
    final today = DateTime.now();
    final date = DateTime(target.year, target.month, target.day);
    final todayDate = DateTime(today.year, today.month, today.day);
    final days = date.difference(todayDate).inDays;
    final body = <String, Object?>{
      'sportId': current.search.sportId,
      'categoryId': current.search.categoryId,
      'day': days == 0
          ? 'TODAY'
          : days == 1
          ? 'TOMORROW'
          : 'CUSTOM',
      if (days != 0 && days != 1)
        'date':
            '${target.year.toString().padLeft(4, '0')}-${target.month.toString().padLeft(2, '0')}-${target.day.toString().padLeft(2, '0')}',
      'slots': current.search.slots,
      'widenLevel': current.search.widenLevel,
      'zoneKm': current.search.zoneKm,
      'includeOpenMatches': current.search.includeOpenMatches,
    };
    await start(body);
  }

  Future<void> changeSchedule({
    required String day,
    required List<String> slots,
  }) async {
    final current = state;
    if (current is! QuickMatchActive) return;
    await start({
      'sportId': current.search.sportId,
      'categoryId': current.search.categoryId,
      'day': day,
      'slots': slots,
      'widenLevel': current.search.widenLevel,
      'zoneKm': current.search.zoneKm,
      'includeOpenMatches': current.search.includeOpenMatches,
    });
  }

  Future<void> expandZone() async {
    final current = state;
    if (current is! QuickMatchActive) return;
    final nextZone = (current.search.zoneKm + 10).clamp(10, 100);
    if (nextZone == current.search.zoneKm) return;
    // `targetDate` proviene de `@db.Date` en UTC puro; no aplicar `.toLocal()`.
    final target = current.search.targetDate.toUtc();
    final today = DateTime.now();
    final targetDate = DateTime(target.year, target.month, target.day);
    final todayDate = DateTime(today.year, today.month, today.day);
    final days = targetDate.difference(todayDate).inDays;
    await start({
      'sportId': current.search.sportId,
      'categoryId': current.search.categoryId,
      'day': days == 0
          ? 'TODAY'
          : days == 1
          ? 'TOMORROW'
          : 'CUSTOM',
      if (days != 0 && days != 1)
        'date':
            '${target.year.toString().padLeft(4, '0')}-${target.month.toString().padLeft(2, '0')}-${target.day.toString().padLeft(2, '0')}',
      'slots': current.search.slots,
      'widenLevel': current.search.widenLevel,
      'zoneKm': nextZone,
      'includeOpenMatches': current.search.includeOpenMatches,
    });
  }

  Future<QuickMatchConfiguration?> defaultConfiguration() async {
    final userCategoryIds = <String>{};
    final userSportIds = <String>{};
    if (_onboardingRepository != null) {
      try {
        final sportProfiles = await _onboardingRepository.listSportProfiles();
        for (final sp in sportProfiles) {
          userSportIds.add(sp.sportId);
          if (sp.categoryId != null && sp.categoryId!.isNotEmpty) {
            userCategoryIds.add(sp.categoryId!);
          }
        }
      } catch (_) {
        // Respaldo: continúa con ratings/catálogo si falla la lectura de perfiles deportivos.
      }
    }
    if (_profileRepository != null) {
      try {
        final me = await _profileRepository.getMe();
        if (me.primaryRating != null) {
          userCategoryIds.add(me.primaryRating!.categoryId);
        }
        final ratings = await _profileRepository.getUserRatings(userId: me.id);
        for (final rating in ratings) {
          userCategoryIds.add(rating.categoryId);
        }
      } catch (_) {
        // Si falla la carga de perfil, se mantiene el orden del catálogo como respaldo.
      }
    }

    final sports = await _catalogRepository.listSports();
    final options = <QuickMatchSportOption>[];
    for (final sport in sports) {
      final categories = await _catalogRepository.listCategories(
        sportId: sport.id,
      );
      if (categories.isNotEmpty) {
        // Prioriza la categoría real del perfil del jugador para evitar 403/400 al iniciar o confirmar.
        final matching = categories
            .where((c) => userCategoryIds.contains(c.id))
            .toList();
        final ordered = matching.isNotEmpty
            ? [
                ...matching,
                ...categories.where((c) => !userCategoryIds.contains(c.id)),
              ]
            : categories;
        options.add(
          QuickMatchSportOption(sport: sport, categories: ordered),
        );
      }
    }
    // Coloca primero los deportes que el jugador configuró en su perfil.
    if (userSportIds.isNotEmpty) {
      options.sort((a, b) {
        final aHas = userSportIds.contains(a.sport.id) ? 0 : 1;
        final bHas = userSportIds.contains(b.sport.id) ? 0 : 1;
        return aHas.compareTo(bHas);
      });
    }
    return options.isEmpty ? null : QuickMatchConfiguration(options);
  }
}

final class QuickMatchConfiguration {
  const QuickMatchConfiguration(this.sports);

  final List<QuickMatchSportOption> sports;
}

final class QuickMatchSportOption {
  const QuickMatchSportOption({required this.sport, required this.categories});

  final SportDto sport;
  final List<CategoryDto> categories;
}
