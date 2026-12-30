import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/service_locator.dart';
import '../../../core/formatting/fx_price_labels.dart';
import '../../../core/formatting/id_preview.dart';
import '../../../core/formatting/money_conversion.dart';
import '../../../core/formatting/money_format.dart';
import '../../../core/formatting/scheduled_label.dart';
import '../../../core/theme/app_icons.dart';
import '../../../router/routes.dart';
import '../../matches/data/models/open_match_dto.dart';
import '../../quick_match/data/quick_match_repository.dart';
import '../../quick_match/data/models/quick_match_search_dto.dart';
import '../../quick_match/presentation/quick_match_screen.dart'
    show showQuickMatchConfigurationSheet;
import '../../venues/presentation/create_match_panel.dart';
import '../../matches/presentation/open_match_display.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/error_state.dart';
import '../../../shared/widgets/match_card.dart';
import '../../../shared/widgets/skeleton_list.dart';
import 'cubit/home_cubit.dart';
import 'cubit/home_state.dart';

final class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    context.read<HomeCubit>().load();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<HomeCubit, HomeState>(
      builder: (context, state) {
        if (state is HomeLoading || state is HomeInitial) {
          return const Scaffold(
            body: SafeArea(child: SkeletonList(itemCount: 5)),
          );
        }

        if (state is HomeFailure) {
          return Scaffold(
            appBar: AppBar(title: const Text('Inicio')),
            body: RefreshIndicator(
              onRefresh: () => context.read<HomeCubit>().load(),
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: ErrorState(
                  message: state.message,
                  onRetry: () => context.read<HomeCubit>().load(),
                ),
              ),
            ),
          );
        }

        final loaded = state as HomeLoaded;

        return Scaffold(
          body: SafeArea(
            child: RefreshIndicator(
              onRefresh: () => context.read<HomeCubit>().load(),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                children: [
                  _HomeHeader(
                    greetingName: loaded.greetingName,
                    levelCategory: loaded.levelCategory,
                    levelElo: loaded.levelElo,
                    onBellTap: () => context.go(Routes.avisos),
                  ),
                  const SizedBox(height: 16),
                  const _QuickMatchHomeBanner(),
                  const SizedBox(height: 20),
                  _MyMatchesSection(
                    myMatches: loaded.myMatches,
                    exchangeRates: loaded.exchangeRates,
                    myMatchesLoadFailed: loaded.myMatchesLoadFailed,
                    onVerTodas: () =>
                        StatefulNavigationShell.of(context).goBranch(1),
                    onMatchTap: (id) => context.push(Routes.matchDetail(id)),
                  ),
                  const SizedBox(height: 20),
                  _SectionHeader(
                    title: 'Cerca de ti',
                    onAction: () => context.push(Routes.discoverMatches),
                  ),
                  const SizedBox(height: 10),
                  if (loaded.openMatches.isEmpty)
                    EmptyState(
                      title: 'Sin partidas cerca de ti',
                      message:
                          'No hay partidas cerca de ti por ahora. ¡Explora nuevas!',
                      ctaLabel: 'Explorar partidas',
                      onCtaPressed: () => context.push(Routes.discoverMatches),
                    )
                  else
                    ...loaded.openMatches
                        .take(2)
                        .map(
                          (m) => Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _MatchCardFor(
                              match: m,
                              exchangeRates: loaded.exchangeRates,
                              live: false,
                              onTap: () =>
                                  context.push(Routes.matchDetail(m.id)),
                            ),
                          ),
                        ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// True cuando la partida arranca dentro de los próximos 30 min y está
/// programada o en curso.
bool _isLiveMatch(OpenMatchDto m) {
  final scheduled = m.scheduledAt;
  if (scheduled == null) return false;
  final now = DateTime.now();
  final threshold = now.add(const Duration(minutes: 30));
  final isUpcoming =
      scheduled.isAfter(now.subtract(const Duration(seconds: 1))) &&
      scheduled.isBefore(threshold);
  final status = m.status.toUpperCase();
  return isUpcoming && (status == 'SCHEDULED' || status == 'IN_PROGRESS');
}

// ---------------------------------------------------------------------------
// MatchCard adapter — maps an OpenMatchDto to the shared presentational card
// ---------------------------------------------------------------------------

final class _MatchCardFor extends StatelessWidget {
  const _MatchCardFor({
    required this.match,
    required this.onTap,
    required this.exchangeRates,
    this.live = false,
  });

  final OpenMatchDto match;
  final VoidCallback onTap;
  final List<ExchangeRateRow> exchangeRates;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final scheduled = match.scheduledAt;
    final currency = openMatchDisplayCurrency(match);
    final perPlayerMinor = match.maxParticipants > 0
        ? (match.pricePerPlayerCents / match.maxParticipants).round()
        : match.pricePerPlayerCents;
    final dateIso = scheduled != null
        ? localCalendarDateIsoSV(scheduled)
        : localCalendarDateIsoSV(DateTime.now());

    return MatchCard(
      dowLabel: scheduled == null ? '—' : shortDateLabel(scheduled),
      timeLabel: scheduled == null ? '—' : formatTimeHm(scheduled),
      subDateLabel: scheduled == null ? '—' : compactCalendarDate(scheduled),
      title: openMatchTitleLine(match),
      category: match.categoryName ?? 'Cat. ${idPreview(match.categoryId)}',
      surfaceTag: match.surfaceType,
      locationLabel: match.locationLabel,
      participantInitials: match.participantPreview
          .map((p) => _initialsFrom(p.displayName))
          .where((s) => s.isNotEmpty)
          .toList(),
      participantCount: match.participantCount,
      maxParticipants: match.maxParticipants,
      primaryPriceLabel: formatMoneyLabel(perPlayerMinor, currency),
      secondaryPriceLabel: secondaryBsLabelSV(
        primaryMinor: perPlayerMinor,
        primaryCurrency: currency,
        rates: exchangeRates,
        effectiveDateIso: dateIso,
      ),
      live: live || _isLiveMatch(match),
      onTap: onTap,
    );
  }
}

String _initialsFrom(String name) {
  final raw = name.trim();
  if (raw.isEmpty) return '';
  final parts = raw.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '';
  if (parts.length == 1) return parts.first.characters.first.toUpperCase();
  return (parts.first.characters.first + parts.last.characters.first)
      .toUpperCase();
}

// ---------------------------------------------------------------------------
// ---------------------------------------------------------------------------
// Quick Match home hero — the primary entry point from the supplied handoff.
// ---------------------------------------------------------------------------

/// Tamaño del grupo NEW_GROUP de partida rápida.
const _quickMatchGroupSize = 4;

final class _QuickMatchHomeBanner extends StatefulWidget {
  const _QuickMatchHomeBanner();

  @override
  State<_QuickMatchHomeBanner> createState() => _QuickMatchHomeBannerState();
}

final class _QuickMatchHomeBannerState extends State<_QuickMatchHomeBanner> {
  /// Cada cuánto se re-consulta mientras hay una búsqueda activa.
  static const _pollInterval = Duration(seconds: 15);

  late Future<QuickMatchSearchDto?> _search = _fetchSearch();
  StreamSubscription<void>? _changesSub;
  Timer? _pollTimer;

  //? El push no siempre llega (p. ej. la sesión web sin permiso de
  //? notificaciones): mientras haya búsqueda activa se consulta cada
  //? [_pollInterval] para que el ready check aparezca igual. Sin búsqueda
  //? activa no se programa nada.
  Future<QuickMatchSearchDto?> _fetchSearch() async {
    _pollTimer?.cancel();
    QuickMatchSearchDto? search;
    try {
      search = getIt.isRegistered<QuickMatchRepository>()
          ? await getIt<QuickMatchRepository>().current()
          : null;
    } catch (_) {
      // Error transitorio de red: reintenta en el próximo ciclo sin matar el polling.
      if (mounted) {
        _pollTimer = Timer(_pollInterval, _refresh);
      }
      return null;
    }
    if (mounted && _visibleSearch(search) != null) {
      _pollTimer = Timer(_pollInterval, _refresh);
    }
    return search;
  }

  void _refresh() {
    if (!mounted) return;
    setState(() {
      _search = _fetchSearch();
    });
  }

  @override
  void initState() {
    super.initState();
    //? El inicio sigue montado al volver de la cola con go(home): sin
    //? re-consultar, mostraba la búsqueda vieja como "activa".
    if (getIt.isRegistered<QuickMatchRepository>()) {
      _changesSub = getIt<QuickMatchRepository>().changes.listen(
        (_) => _refresh(),
      );
    }
  }

  @override
  void dispose() {
    _changesSub?.cancel();
    _pollTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<QuickMatchSearchDto?>(
    future: _search,
    builder: (context, snapshot) {
      final activeSearch = _visibleSearch(snapshot.data);
      return _HeroCard(
        activeSearch: activeSearch,
        onFind: activeSearch == null
            ? () => showQuickMatchConfigurationSheet(context)
            : () => context.push(Routes.quickMatch),
        onCreate: () => showCreateMatchSheet(context),
        onExplore: () => context.push(Routes.discoverMatches),
      );
    },
  );

  QuickMatchSearchDto? _visibleSearch(QuickMatchSearchDto? search) {
    //? EXPIRED: el jugador no aceptó a tiempo y salió de la cola (S5).
    if (search == null ||
        search.status == 'CANCELLED' ||
        search.status == 'EXPIRED') {
      return null;
    }
    // Issue #122: CONFIRMED significa dos cosas distintas — "confirmé mi
    // cupo, el grupo sigue formándose" (sin partido todavía) y "el grupo se
    // completó, ya existe un partido". Solo la segunda debe ocultar el
    // banner; la primera sigue siendo una búsqueda activa que el jugador
    // necesita poder reabrir.
    if (search.status == 'CONFIRMED' && search.proposal?.matchId != null) {
      return null;
    }
    return search;
  }
}

final class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.onFind,
    required this.onCreate,
    required this.onExplore,
    this.activeSearch,
  });

  final VoidCallback onFind;
  final VoidCallback onCreate;
  final VoidCallback onExplore;
  final QuickMatchSearchDto? activeSearch;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final active = activeSearch;
    final proposalReady = active?.status == 'PROPOSAL';
    final proposal = active?.proposal;
    final newGroupPending =
        proposalReady &&
        proposal?.type == 'NEW_GROUP' &&
        proposal?.status == 'PENDING';
    //? S12: invitación por disponibilidad. Se usa el flag, no la cantidad de
    //? jugadores: un ready check que perdió a alguien también tiene menos de 4.
    final invitation = newGroupPending && active!.invitedByAvailability;
    final readyCheck = newGroupPending && !invitation;
    //? S1: lobby que se llena de a uno; se muestra cuántos ya están.
    final lobbySize =
        active?.status == 'SEARCHING' &&
            proposal?.type == 'NEW_GROUP' &&
            proposal?.status == 'LOBBY'
        ? proposal!.playerIds.length
        : null;

    return Container(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: Alignment.topRight,
          radius: 1.35,
          colors: [
            scheme.primary.withValues(alpha: 0.22),
            scheme.surfaceContainerLow,
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.outlineVariant, width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  alignment: Alignment.center,
                  child: Icon(AppIcons.bolt, size: 24, color: scheme.onPrimary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '¿Jugamos hoy?',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              fontWeight: FontWeight.w800,
                              fontSize: 27,
                              letterSpacing: -0.6,
                              color: scheme.onSurface,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Encontramos jugadores según tu horario y nivel.',
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                          fontSize: 14.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (active == null)
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton.icon(
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    onFind();
                  },
                  style: FilledButton.styleFrom(
                    elevation: 6,
                    shadowColor: scheme.primary.withValues(alpha: 0.4),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(AppIcons.bolt, size: 19),
                  label: const Text(
                    'Encontrar partida',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                ),
              )
            else
              _ActiveSearchCallout(
                proposalReady: proposalReady,
                readyCheck: readyCheck,
                invitation: invitation,
                lobbySize: lobbySize,
                onTap: () {
                  HapticFeedback.lightImpact();
                  onFind();
                },
              ),
            const SizedBox(height: 10),
            // Acciones secundarias simétricas de una sola línea para evitar saltos.
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 44,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        onCreate();
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: scheme.onSurface,
                        backgroundColor: scheme.surfaceContainerHighest,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        side: BorderSide(
                          color: scheme.outlineVariant,
                          width: 1.5,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(AppIcons.add, size: 17),
                      label: const Text(
                        'Crear partida',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        softWrap: false,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 44,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        onExplore();
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: scheme.primary,
                        backgroundColor: scheme.surfaceContainerHighest,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        side: BorderSide(
                          color: scheme.outlineVariant,
                          width: 1.5,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      iconAlignment: IconAlignment.end,
                      icon: const Icon(AppIcons.arrowForward, size: 16),
                      label: const Text(
                        'Explorar',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        softWrap: false,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

final class _ActiveSearchCallout extends StatelessWidget {
  const _ActiveSearchCallout({
    required this.proposalReady,
    required this.readyCheck,
    required this.invitation,
    required this.lobbySize,
    required this.onTap,
  });

  final bool proposalReady;

  /// Ready check NEW_GROUP pendiente de aceptar.
  final bool readyCheck;

  /// Invitación por disponibilidad a un lobby abierto (S12).
  final bool invitation;

  /// Jugadores en el lobby del jugador (S1); `null` si no está en uno.
  final int? lobbySize;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = proposalReady
        ? scheme.onPrimary
        : scheme.onPrimaryContainer;

    return Material(
      color: proposalReady ? scheme.primary : scheme.primaryContainer,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Icon(
                proposalReady ? AppIcons.bolt : AppIcons.target,
                size: 20,
                color: foreground,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      readyCheck
                          ? '¡Partida encontrada!'
                          : invitation
                          ? 'Te invitaron a un grupo'
                          : lobbySize != null
                          ? 'Grupo armándose ($lobbySize de $_quickMatchGroupSize)'
                          : proposalReady
                          ? '¡Tu propuesta está lista!'
                          : 'Tu búsqueda está activa',
                      style: TextStyle(
                        color: foreground,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      readyCheck
                          ? 'Acepta antes de que termine el tiempo.'
                          : invitation
                          ? 'Coincide con tu horario. Responde a tiempo.'
                          : lobbySize != null
                          ? 'Te avisamos cuando el grupo se complete.'
                          : proposalReady
                          ? 'Tenés tiempo limitado para confirmar.'
                          : 'Te avisamos cuando encontremos una opción.',
                      style: TextStyle(color: foreground, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Icon(AppIcons.chevronRight, color: foreground),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Section header row — title + "Ver todas" action
// ---------------------------------------------------------------------------

final class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.onAction});

  final String title;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              fontSize: 19,
            ),
          ),
        ),
        TextButton(
          onPressed: onAction,
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(
            'Ver todas',
            style: TextStyle(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// "Mis partidas" section
// ---------------------------------------------------------------------------

final class _MyMatchesSection extends StatelessWidget {
  const _MyMatchesSection({
    required this.myMatches,
    required this.exchangeRates,
    required this.onVerTodas,
    required this.onMatchTap,
    this.myMatchesLoadFailed = false,
  });

  final List<OpenMatchDto> myMatches;
  final List<ExchangeRateRow> exchangeRates;
  final VoidCallback onVerTodas;
  final void Function(String matchId) onMatchTap;
  final bool myMatchesLoadFailed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final visible = myMatches.take(2).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(title: 'Mis partidas', onAction: onVerTodas),
        const SizedBox(height: 8),
        if (visible.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    myMatchesLoadFailed
                        ? 'No pudimos cargar tus partidas'
                        : 'No tienes partidas. ¡Busca una!',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: onVerTodas,
                  child: const Text('Explorar'),
                ),
              ],
            ),
          )
        else
          ...visible.map(
            (m) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _MatchCardFor(
                match: m,
                exchangeRates: exchangeRates,
                onTap: () => onMatchTap(m.id),
              ),
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Header — avatar (lime ring) + greeting + H1 + bell button
// ---------------------------------------------------------------------------

final class _HomeHeader extends StatelessWidget {
  const _HomeHeader({
    required this.greetingName,
    required this.onBellTap,
    this.levelCategory,
    this.levelElo,
  });

  final String greetingName;
  final VoidCallback onBellTap;
  final String? levelCategory;
  final int? levelElo;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final initials = greetingName.isNotEmpty
        ? greetingName.trim().substring(0, 1).toUpperCase()
        : '?';
    final hasLevel = levelCategory != null || levelElo != null;

    return Row(
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: scheme.primary,
            border: Border.all(color: scheme.tertiary, width: 2),
          ),
          alignment: Alignment.center,
          child: Text(
            initials,
            style: TextStyle(
              color: scheme.onPrimary,
              fontWeight: FontWeight.w800,
              fontSize: 19,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Hola, $greetingName',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              if (hasLevel) ...[
                const SizedBox(height: 4),
                _LevelRow(category: levelCategory, elo: levelElo),
              ],
            ],
          ),
        ),
        const SizedBox(width: 8),
        _BellButton(onTap: onBellTap),
      ],
    );
  }
}

/// Fila de nivel: categoría + ELO inline (handoff).
final class _LevelRow extends StatelessWidget {
  const _LevelRow({this.category, this.elo});

  final String? category;
  final int? elo;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(AppIcons.target, size: 13, color: scheme.primary),
        const SizedBox(width: 5),
        if (category != null)
          Text(
            category!,
            style: TextStyle(
              color: scheme.onSurface,
              fontWeight: FontWeight.w800,
              fontSize: 13.5,
            ),
          ),
        if (category != null && elo != null) ...[
          const SizedBox(width: 5),
          Text('·', style: TextStyle(color: scheme.onSurfaceVariant)),
          const SizedBox(width: 5),
        ],
        if (elo != null) ...[
          Text(
            '$elo',
            style: TextStyle(
              color: scheme.onSurface,
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            'ELO',
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
        ],
      ],
    );
  }
}

final class _BellButton extends StatelessWidget {
  const _BellButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainer,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: scheme.outlineVariant, width: 1.5),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(AppIcons.bell, color: scheme.onSurface, size: 20),
              Positioned(
                top: 10,
                right: 11,
                child: Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: scheme.tertiary,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: scheme.surfaceContainer,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
