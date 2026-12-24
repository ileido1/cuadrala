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
import '../../../shared/widgets/date_strip.dart';
import '../../../shared/widgets/dual_price.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/error_state.dart';
import '../../../shared/widgets/match_card.dart';
import '../../venues/presentation/create_match_panel.dart';
import '../data/matches_repository.dart';
import '../data/models/open_match_dto.dart';
import 'open_match_display.dart';
import 'cubit/discover_matches_cubit.dart';
import 'cubit/discover_matches_state.dart';

final class DiscoverMatchesScreen extends StatefulWidget {
  const DiscoverMatchesScreen({super.key, this.now});

  /// Fecha base de la tira de días; los tests la fijan para que los goldens
  /// no cambien con el día.
  final DateTime? now;

  @override
  State<DiscoverMatchesScreen> createState() => _DiscoverMatchesScreenState();
}

class _DiscoverMatchesScreenState extends State<DiscoverMatchesScreen> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  late final List<DateStripDay> _days;

  @override
  void initState() {
    super.initState();
    _days = buildDateStripDays(14, from: widget.now);
    context.read<DiscoverMatchesCubit>().load();
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    final position = _scrollController.position;
    if (!position.hasPixels) return;
    final remaining = position.maxScrollExtent - position.pixels;
    if (remaining < 240) {
      context.read<DiscoverMatchesCubit>().loadMore();
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  String? _selectedDayKey(DiscoverMatchesLoaded loaded) {
    final selected = loaded.selectedDate;
    if (selected == null) return null;
    for (final day in _days) {
      if (day.date.year == selected.year &&
          day.date.month == selected.month &&
          day.date.day == selected.day) {
        return day.key;
      }
    }
    return _days.first.key;
  }

  int _activeFilterCount(DiscoverMatchesLoaded state) {
    var count = state.activeTimeBuckets.length;
    if (state.categoryId != null) count++;
    if (state.gender != null) count++;
    if (!state.onlyAvailable) count++;
    return count;
  }

  Future<void> _clearFilters(
    DiscoverMatchesCubit cubit,
    DiscoverMatchesLoaded state,
  ) async {
    if (state.selectedDate != null) {
      cubit.selectDate(null);
    }
    for (final bucket in List<TimeBucket>.from(state.activeTimeBuckets)) {
      cubit.toggleTimeBucket(bucket);
    }
    if (!state.onlyAvailable) {
      cubit.setOnlyAvailable(true);
    }
    if (state.categoryId != null) {
      await cubit.setCategoryId(null);
    }
    if (state.gender != null) {
      await cubit.setGender(null);
    }
  }

  void _showFiltersSheet(BuildContext context) {
    final cubit = context.read<DiscoverMatchesCubit>();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => BlocProvider<DiscoverMatchesCubit>.value(
        value: cubit,
        child: _DiscoverFiltersSheet(
          onClear: (loaded) => _clearFilters(cubit, loaded),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _DiscoverHeader(onBack: () => Routes.popOrGoHome(context)),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: TextField(
                controller: _searchController,
                onChanged: (v) =>
                    context.read<DiscoverMatchesCubit>().setQuery(v),
                decoration: InputDecoration(
                  hintText: 'Buscar club o dirección',
                  prefixIcon: const Icon(AppIcons.search),
                  filled: true,
                  fillColor: scheme.surfaceContainerHighest,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Material(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => context.push(Routes.quickMatch),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Icon(
                          AppIcons.bolt,
                          color: scheme.onPrimaryContainer,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '¿No encontrás una opción?',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: scheme.onPrimaryContainer,
                                ),
                              ),
                              Text(
                                'Entrá a la cola y te avisamos cuando haya una partida.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: scheme.onPrimaryContainer,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          AppIcons.chevronRight,
                          color: scheme.onPrimaryContainer,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            BlocBuilder<DiscoverMatchesCubit, DiscoverMatchesState>(
              buildWhen: (prev, next) => next is DiscoverMatchesLoaded,
              builder: (context, state) {
                if (state is! DiscoverMatchesLoaded) {
                  return const SizedBox.shrink();
                }
                final activeFilterCount = _activeFilterCount(state);
                final hasAnyFilter =
                    activeFilterCount > 0 || state.selectedDate != null;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DateStrip(
                      days: _days,
                      value: _selectedDayKey(state),
                      onChanged: (key) {
                        HapticFeedback.selectionClick();
                        final cubit = context.read<DiscoverMatchesCubit>();
                        // Tocar el día ya activo vuelve a "Cualquier día".
                        if (key == _selectedDayKey(state)) {
                          cubit.selectDate(null);
                          return;
                        }
                        final day = _days.firstWhere((d) => d.key == key);
                        cubit.selectDate(day.date);
                      },
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
                      child: Row(
                        children: [
                          _FiltersTriggerButton(
                            activeCount: activeFilterCount,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              _showFiltersSheet(context);
                            },
                          ),
                          if (hasAnyFilter) ...[
                            const SizedBox(width: 8),
                            _ClearFiltersChip(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                _clearFilters(
                                  context.read<DiscoverMatchesCubit>(),
                                  state,
                                );
                              },
                            ),
                          ],
                          const Spacer(),
                          Text(
                            '${state.visibleItems.length} '
                            '${state.visibleItems.length == 1 ? 'partida' : 'partidas'}',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: scheme.onSurface,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
            Expanded(
              child: BlocBuilder<DiscoverMatchesCubit, DiscoverMatchesState>(
                builder: (context, state) {
                  if (state is DiscoverMatchesLoading ||
                      state is DiscoverMatchesInitial) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (state is DiscoverMatchesFailure) {
                    return ErrorState(
                      message: state.message,
                      onRetry: () =>
                          context.read<DiscoverMatchesCubit>().load(),
                    );
                  }

                  final loaded = state as DiscoverMatchesLoaded;
                  if (loaded.visibleItems.isEmpty) {
                    return EmptyState(
                      title: 'Nada con esos filtros',
                      message: 'Prueba otro día o crea tu propia partida.',
                      ctaLabel: 'Crear partida',
                      onCtaPressed: () => showCreateMatchSheet(context),
                    );
                  }

                  return RefreshIndicator(
                    onRefresh: () =>
                        context.read<DiscoverMatchesCubit>().load(),
                    child: ListView.separated(
                      controller: _scrollController,
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                      itemCount:
                          loaded.visibleItems.length +
                          (loaded.isLoadingMore ? 1 : 0),
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        if (index >= loaded.visibleItems.length) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 16),
                            child: Center(child: CircularProgressIndicator()),
                          );
                        }
                        final m = loaded.visibleItems[index];
                        final canJoin = m.openSpots > 0;
                        return _DiscoverMatchCard(
                          match: m,
                          exchangeRates: loaded.exchangeRates,
                          onTap: () => context.push(Routes.matchDetail(m.id)),
                          onJoin: canJoin
                              ? () {
                                  HapticFeedback.mediumImpact();
                                  showModalBottomSheet<void>(
                                    context: context,
                                    isScrollControlled: true,
                                    useSafeArea: true,
                                    builder: (_) => _JoinConfirmSheet(
                                      match: m,
                                      exchangeRates: loaded.exchangeRates,
                                      matchesRepository:
                                          getIt<MatchesRepository>(),
                                    ),
                                  );
                                }
                              : null,
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final class _DiscoverHeader extends StatelessWidget {
  const _DiscoverHeader({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 20, 12),
      child: Row(
        children: [
          IconButton(
            onPressed: onBack,
            icon: const Icon(AppIcons.arrowBack),
            style: IconButton.styleFrom(
              backgroundColor: scheme.surfaceContainerHighest,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Explorar partidas',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    color: scheme.onSurface,
                  ),
                ),
                Text(
                  'Partidas abiertas con cupos',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

final class _DiscoverMatchCard extends StatelessWidget {
  const _DiscoverMatchCard({
    required this.match,
    required this.exchangeRates,
    required this.onTap,
    this.onJoin,
  });

  final OpenMatchDto match;
  final List<ExchangeRateRow> exchangeRates;
  final VoidCallback onTap;
  final VoidCallback? onJoin;

  @override
  Widget build(BuildContext context) {
    final scheduled = match.scheduledAt;
    final currency = openMatchDisplayCurrency(match);
    final dateIso = scheduled != null
        ? localCalendarDateIsoSV(scheduled)
        : localCalendarDateIsoSV(DateTime.now());

    // `pricePerPlayerCents` almacena el costo total de la cancha en centavos; se divide entre cupos.
    final perPlayerMinor = match.maxParticipants > 0
        ? (match.pricePerPlayerCents / match.maxParticipants).round()
        : match.pricePerPlayerCents;

    return MatchCard(
      dowLabel: scheduled == null ? '—' : shortDateLabel(scheduled),
      timeLabel: scheduled == null ? '—' : formatTimeHm(scheduled),
      subDateLabel: scheduled == null ? '—' : compactCalendarDate(scheduled),
      title: openMatchTitleLine(match),
      category: match.categoryName ?? 'Cat. ${idPreview(match.categoryId)}',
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
      onTap: onTap,
      actionLabel: onJoin != null ? 'Unirse' : null,
      onAction: onJoin,
    );
  }
}

String _initialsFrom(String name) {
  final raw = name.trim();
  if (raw.isEmpty) return '';
  final parts = raw.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '';
  if (parts.length == 1) return parts.first[0].toUpperCase();
  return (parts.first[0] + parts.last[0]).toUpperCase();
}

/// Botón compacto que abre el panel de filtros y muestra el conteo activo.
final class _FiltersTriggerButton extends StatelessWidget {
  const _FiltersTriggerButton({
    required this.activeCount,
    required this.onTap,
  });

  final int activeCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasFilters = activeCount > 0;
    final label = hasFilters ? 'Filtros ($activeCount)' : 'Filtros';

    return Material(
      color: hasFilters
          ? scheme.primary.withValues(alpha: 0.22)
          : scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: hasFilters ? scheme.primary : scheme.outlineVariant,
              width: 1.5,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                AppIcons.sliders,
                size: 16,
                color: hasFilters ? scheme.primary : scheme.onSurface,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Chip compacto para restablecer los filtros activos de búsqueda.
final class _ClearFiltersChip extends StatelessWidget {
  const _ClearFiltersChip({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Text(
            'Limpiar',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

/// Chip de filtro con alto contraste en estado seleccionado y feedback háptico.
final class _DiscoverFilterChip extends StatelessWidget {
  const _DiscoverFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = selected
        ? scheme.primary.withValues(alpha: 0.22)
        : scheme.surfaceContainerHighest;
    final border = selected ? scheme.primary : scheme.outlineVariant;
    final fg = selected ? scheme.onSurface : scheme.onSurfaceVariant;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: border, width: 1.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              Icon(AppIcons.check, size: 16, color: scheme.primary),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Panel modal con los filtros secundarios de exploración de partidas.
final class _DiscoverFiltersSheet extends StatelessWidget {
  const _DiscoverFiltersSheet({required this.onClear});

  final Future<void> Function(DiscoverMatchesLoaded state) onClear;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return SafeArea(
      child: BlocBuilder<DiscoverMatchesCubit, DiscoverMatchesState>(
        buildWhen: (_, next) => next is DiscoverMatchesLoaded,
        builder: (context, state) {
          if (state is! DiscoverMatchesLoaded) {
            return const SizedBox(
              height: 200,
              child: Center(child: CircularProgressIndicator()),
            );
          }

          final hasFilters =
              state.activeTimeBuckets.isNotEmpty ||
              state.categoryId != null ||
              state.gender != null ||
              !state.onlyAvailable;

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Text(
                      'Filtros',
                      style: textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: scheme.onSurface,
                      ),
                    ),
                    const Spacer(),
                    if (hasFilters)
                      TextButton(
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          onClear(state);
                        },
                        child: const Text('Limpiar'),
                      ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(AppIcons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Horario',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                _TimePills(
                  active: state.activeTimeBuckets,
                  onToggle: (b) =>
                      context.read<DiscoverMatchesCubit>().toggleTimeBucket(b),
                ),
                const SizedBox(height: 16),
                Text(
                  'Nivel',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                _CategoryPills(items: state.items),
                const SizedBox(height: 16),
                Text(
                  'Género',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                const _GenderPills(),
                const SizedBox(height: 16),
                _AvailabilityToggle(
                  value: state.onlyAvailable,
                  onChanged: (v) {
                    HapticFeedback.selectionClick();
                    context.read<DiscoverMatchesCubit>().setOnlyAvailable(v);
                  },
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(
                      'Ver ${state.visibleItems.length} '
                      '${state.visibleItems.length == 1 ? 'partida' : 'partidas'}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

final class _TimePills extends StatelessWidget {
  const _TimePills({required this.active, required this.onToggle});

  final Set<TimeBucket> active;
  final ValueChanged<TimeBucket> onToggle;

  @override
  Widget build(BuildContext context) {
    Widget pill(String label, TimeBucket bucket) {
      return _DiscoverFilterChip(
        label: label,
        selected: active.contains(bucket),
        onTap: () => onToggle(bucket),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        pill('Mañana', TimeBucket.morning),
        pill('Tarde', TimeBucket.afternoon),
        pill('Noche', TimeBucket.evening),
      ],
    );
  }
}

final class _CategoryPills extends StatelessWidget {
  const _CategoryPills({required this.items});

  final List<OpenMatchDto> items;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<DiscoverMatchesCubit>();
    final state = context.watch<DiscoverMatchesCubit>().state;
    if (state is! DiscoverMatchesLoaded) return const SizedBox.shrink();

    final categories = <String, String>{};
    for (final item in items) {
      categories[item.categoryId] =
          item.categoryName ?? 'Cat. ${idPreview(item.categoryId)}';
    }
    if (categories.isEmpty) {
      return _DiscoverFilterChip(
        label: 'Todos',
        selected: state.categoryId == null,
        onTap: () => cubit.setCategoryId(null),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _DiscoverFilterChip(
          label: 'Todos',
          selected: state.categoryId == null,
          onTap: () => cubit.setCategoryId(null),
        ),
        for (final entry in categories.entries)
          _DiscoverFilterChip(
            label: entry.value,
            selected: state.categoryId == entry.key,
            onTap: () => cubit.setCategoryId(
              state.categoryId == entry.key ? null : entry.key,
            ),
          ),
      ],
    );
  }
}

class _GenderPills extends StatelessWidget {
  const _GenderPills();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<DiscoverMatchesCubit>().state;
    if (state is! DiscoverMatchesLoaded) return const SizedBox.shrink();
    final cubit = context.read<DiscoverMatchesCubit>();
    final current = state.gender;

    Widget chip(String label, String value) => _DiscoverFilterChip(
      label: label,
      selected: current == value,
      onTap: () => cubit.setGender(current == value ? null : value),
    );

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        chip('Masculino', 'MALE'),
        chip('Femenino', 'FEMALE'),
        chip('Mixto', 'MIXED'),
      ],
    );
  }
}

final class _AvailabilityToggle extends StatelessWidget {
  const _AvailabilityToggle({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          'Solo con cupos',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const Spacer(),
        Switch(value: value, onChanged: onChanged),
      ],
    );
  }
}

final class _JoinConfirmSheet extends StatefulWidget {
  const _JoinConfirmSheet({
    required this.match,
    required this.exchangeRates,
    required this.matchesRepository,
  });

  final OpenMatchDto match;
  final List<ExchangeRateRow> exchangeRates;
  final MatchesRepository matchesRepository;

  @override
  State<_JoinConfirmSheet> createState() => _JoinConfirmSheetState();
}

class _JoinConfirmSheetState extends State<_JoinConfirmSheet> {
  bool _loading = false;
  String? _error;

  Future<void> _join() async {
    HapticFeedback.mediumImpact();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await widget.matchesRepository.joinMatch(widget.match.id);
      if (!mounted) return;
      Navigator.of(context).pop();
      context.push(Routes.matchDetail(widget.match.id));
    } catch (e) {
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final match = widget.match;
    final scheduled = match.scheduledAt;
    final currency = openMatchDisplayCurrency(match);
    final dateIso = scheduled != null
        ? localCalendarDateIsoSV(scheduled)
        : localCalendarDateIsoSV(DateTime.now());

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: scheme.onSurfaceVariant.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            openMatchTitleLine(match),
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 4),
          if (scheduled != null)
            Text(
              '${shortDateLabel(scheduled)}, ${formatTimeHm(scheduled)}',
              style: textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Icon(AppIcons.payments, size: 18, color: scheme.primary),
              const SizedBox(width: 6),
              DualPrice(
                alignEnd: false,
                primaryLabel: formatMoneyLabel(
                  match.maxParticipants > 0
                      ? (match.pricePerPlayerCents / match.maxParticipants)
                            .round()
                      : match.pricePerPlayerCents,
                  currency,
                ),
                secondaryLabel: secondaryBsLabelSV(
                  primaryMinor: match.maxParticipants > 0
                      ? (match.pricePerPlayerCents / match.maxParticipants)
                            .round()
                      : match.pricePerPlayerCents,
                  primaryCurrency: currency,
                  rates: widget.exchangeRates,
                  effectiveDateIso: dateIso,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                'por jugador',
                style: textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            SelectableText.rich(
              TextSpan(
                text: _error,
                style: TextStyle(color: scheme.error),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              OutlinedButton(
                onPressed: _loading ? null : () => Navigator.of(context).pop(),
                child: const Text('Cancelar'),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _loading ? null : _join,
                  child: _loading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text(
                          'Unirme',
                          style: TextStyle(fontWeight: FontWeight.w900),
                        ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
