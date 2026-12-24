import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/formatting/fx_price_labels.dart';
import '../../../core/formatting/money_conversion.dart';
import '../../../core/formatting/money_format.dart';
import '../../../core/models/currency_code.dart';
import '../../../core/theme/app_icons.dart';
import '../../../shared/widgets/date_strip.dart';
import '../../../shared/widgets/dual_price.dart';
import '../../../shared/widgets/error_state.dart';
import '../../../shared/widgets/segmented_control.dart';
import 'cubit/venue_booking_cubit.dart';
import 'cubit/venue_booking_state.dart';
import 'widgets/court_picker.dart';

/// Formulario de reserva autocontenible (rediseño Crear partida).
///
/// [VenueBookingCubit] debe estar provisto por encima de este widget.
/// [onMatchCreated] se dispara con el ID del partido al crearlo con éxito.
final class VenueBookingForm extends StatefulWidget {
  const VenueBookingForm({super.key, required this.onMatchCreated, this.now});

  final void Function(String matchId) onMatchCreated;

  /// Fecha base de la tira de días; los tests la fijan para que los goldens
  /// no cambien con el día.
  final DateTime? now;

  @override
  State<VenueBookingForm> createState() => _VenueBookingFormState();
}

class _VenueBookingFormState extends State<VenueBookingForm> {
  /// Días disponibles para la tira de fecha (3 semanas desde hoy).
  late final List<DateStripDay> _days = buildDateStripDays(
    21,
    from: widget.now,
  );
  final _scrollController = ScrollController();
  List<ExchangeRateRow> _exchangeRates = const [];

  @override
  void initState() {
    super.initState();
    _loadExchangeRates();
  }

  Future<void> _loadExchangeRates() async {
    final venue = context.read<VenueBookingCubit>().state.venue;
    final rates = await loadExchangeRatesSafelySV(
      countryCode: venue.countryCode ?? 'VE',
    );
    if (mounted) setState(() => _exchangeRates = rates);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  String _keyFor(DateTime date) {
    final normalized = DateTime(date.year, date.month, date.day);
    for (final d in _days) {
      if (d.date == normalized) return d.key;
    }
    return _days.first.key;
  }

  DateStripDay _dayFor(DateTime date) {
    final normalized = DateTime(date.year, date.month, date.day);
    return _days.firstWhere(
      (d) => d.date == normalized,
      orElse: () => _days.first,
    );
  }

  void _scrollToTop() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<VenueBookingCubit, VenueBookingState>(
      listener: (context, state) {
        final matchId = state.submittedMatchId;
        if (matchId != null) {
          widget.onMatchCreated(matchId);
          return;
        }
        final error = state.error;
        final isInitialLoadError =
            error != null && state.courts.isEmpty && state.sportId == null;
        if (error != null &&
            !state.loading &&
            !state.submitting &&
            !isInitialLoadError) {
          ScaffoldMessenger.of(context)
            ..clearSnackBars()
            ..showSnackBar(SnackBar(content: Text(error)));
        }
      },
      builder: (context, state) {
        final cubit = context.read<VenueBookingCubit>();

        if (state.loading) {
          return const Center(child: CircularProgressIndicator());
        }

        // Si falló la carga inicial (sin canchas ni deporte), muestra estado de error con reintento.
        if (state.error != null &&
            state.courts.isEmpty &&
            state.sportId == null) {
          return ErrorState(
            icon: AppIcons.warning,
            message: state.error!,
            onRetry: cubit.load,
          );
        }

        final selectedDay = _dayFor(state.selectedDate);
        final dateLabel = '${selectedDay.dowLabel} ${selectedDay.date.day}';
        final activeCourts = state.courts
            .where((c) => c.status == 'ACTIVE')
            .toList();

        return Column(
          children: [
            Expanded(
              child: ListView(
                controller: _scrollController,
                padding: const EdgeInsets.fromLTRB(0, 8, 0, 16),
                children: [
                  if (!state.venue.isPartner) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                      child: Container(
                        key: const Key('venue.booking.directory_notice'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              AppIcons.info,
                              size: 18,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Este club aún no está integrado: Cuádrala cuadra la partida y tú reservas la cancha directo con el club.',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  height: 1.35,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  // ── Cuándo ───────────────────────────────────────────────
                  //? La tira de fechas trae su propio padding lateral de 20,
                  //? pero la cabecera no: se sangra igual que las demás.
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: _SectionLabel('Cuándo'),
                  ),
                  const SizedBox(height: 10),
                  DateStrip(
                    days: _days,
                    value: _keyFor(state.selectedDate),
                    onChanged: (key) {
                      final day = _days.firstWhere(
                        (d) => d.key == key,
                        orElse: () => _days.first,
                      );
                      cubit.selectDate(day.date);
                    },
                  ),
                  const SizedBox(height: 24),

                  // ── Cancha y horario ─────────────────────────────────────
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: _SectionLabel('Cancha y horario', required: true),
                  ),
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: CourtPicker(
                      courts: activeCourts,
                      selectedCourtId: state.selectedCourtId,
                      selectedSlot: state.selectedSlot,
                      slotsByCourtId: state.slotsByCourtId,
                      errorByCourtId: state.slotsErrorByCourtId,
                      loadingCourtId: state.slotsLoadingCourtId,
                      dateLabel: dateLabel,
                      onSelectCourt: cubit.selectCourt,
                      onSelectSlot: cubit.selectSlot,
                      onChangeDate: _scrollToTop,
                    ),
                  ),
                  const SizedBox(height: 24),

                  // ── Ajustes de la partida ────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: MatchSettingsSection(state: state, cubit: cubit),
                  ),
                ],
              ),
            ),
            VenueBookingStickyFooter(
              state: state,
              dateLabel: dateLabel,
              onSubmit: cubit.submit,
              exchangeRates: _exchangeRates,
              selectedDate: state.selectedDate,
            ),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Section label
// ---------------------------------------------------------------------------

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label, {this.required = false});

  final String label;
  final bool required;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Text.rich(
      TextSpan(
        text: label.toUpperCase(),
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
          color: scheme.onSurfaceVariant,
        ),
        children: [
          if (required)
            TextSpan(
              text: '  •',
              style: TextStyle(color: scheme.primary),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Match settings
// ---------------------------------------------------------------------------

class MatchSettingsSection extends StatelessWidget {
  const MatchSettingsSection({
    super.key,
    required this.state,
    required this.cubit,
  });

  final VenueBookingState state;
  final VenueBookingCubit cubit;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionLabel('Categoría', required: true),
        const SizedBox(height: 10),
        _CategoryReadOnly(
          label: state.playerCategoryLabel,
          hasCategory: state.selectedCategoryId != null,
        ),
        const SizedBox(height: 20),

        // Afecta ELO
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: scheme.outlineVariant, width: 1.5),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(AppIcons.target, size: 20, color: scheme.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      state.affectsElo
                          ? 'Partida competitiva'
                          : 'Partida casual',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                    Text(
                      state.affectsElo
                          ? 'El resultado modifica tu ELO'
                          : 'El resultado no modifica tu ELO',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(value: state.affectsElo, onChanged: cubit.setAffectsElo),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Género
        const _SectionLabel('Género'),
        const SizedBox(height: 10),
        SegmentedControl<String>(
          value: state.gender ?? 'MALE',
          onChanged: (g) => cubit.setGender(g),
          options: const [
            SegmentedOption(value: 'MALE', label: 'Masculino'),
            SegmentedOption(value: 'FEMALE', label: 'Femenino'),
            SegmentedOption(value: 'MIXED', label: 'Mixto'),
          ],
        ),
        const SizedBox(height: 20),

        // Jugadores
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Jugadores',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                  Text(
                    'Cupos totales en la partida',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            _Stepper(
              value: state.maxParticipants,
              min: 2,
              max: 8,
              onChanged: cubit.setMaxParticipants,
            ),
          ],
        ),
        const SizedBox(height: 20),

        // Notas
        const _SectionLabel('Notas (opcional)'),
        const SizedBox(height: 10),
        TextField(
          minLines: 3,
          maxLines: 5,
          maxLength: 300,
          onChanged: cubit.setNotes,
          decoration: const InputDecoration(
            hintText: 'Nivel esperado, si llevas pelotas, parking…',
          ),
        ),
      ],
    );
  }
}

/// Categoría de la partida: fija a la del jugador, NO editable. El jugador no
/// puede subir/bajar de categoría a mano (eso depende del ELO). Si no tiene
/// categoría en este deporte, muestra un mensaje y el submit queda bloqueado.
class _CategoryReadOnly extends StatelessWidget {
  const _CategoryReadOnly({required this.label, required this.hasCategory});

  final String? label;
  final bool hasCategory;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    if (!hasCategory) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: scheme.errorContainer,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            Icon(AppIcons.info, size: 18, color: scheme.onErrorContainer),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Necesitás una categoría en este deporte para crear partidas.',
                style: TextStyle(fontSize: 13, color: scheme.onErrorContainer),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.outlineVariant, width: 1.5),
      ),
      child: Row(
        children: [
          Icon(AppIcons.medal, size: 18, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label ?? 'Tu categoría',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
          ),
          Icon(AppIcons.lock, size: 16, color: scheme.onSurfaceVariant),
        ],
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final int value;
  final int min;
  final int max;
  final void Function(int value) onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant, width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _StepperButton(
            icon: AppIcons.remove,
            enabled: value > min,
            onTap: () => onChanged(value - 1),
          ),
          SizedBox(
            width: 32,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
          ),
          _StepperButton(
            icon: AppIcons.add,
            enabled: value < max,
            onTap: () => onChanged(value + 1),
          ),
        ],
      ),
    );
  }
}

class _StepperButton extends StatelessWidget {
  const _StepperButton({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? onTap : null,
      child: SizedBox(
        width: 38,
        height: 38,
        child: Icon(
          icon,
          size: 18,
          color: enabled
              ? scheme.onSurface
              : scheme.onSurfaceVariant.withValues(alpha: 0.45),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Sticky footer (summary + CTA)
// ---------------------------------------------------------------------------

class VenueBookingStickyFooter extends StatelessWidget {
  const VenueBookingStickyFooter({
    super.key,
    required this.state,
    required this.dateLabel,
    required this.onSubmit,
    this.exchangeRates = const [],
    required this.selectedDate,
  });

  final VenueBookingState state;
  final String dateLabel;
  final VoidCallback onSubmit;
  final List<ExchangeRateRow> exchangeRates;
  final DateTime selectedDate;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final court = state.selectedCourt;
    final hasSlot = court != null && state.selectedSlot != null;
    final ready = state.canSubmit;
    final currency = CurrencyCode.resolve(
      pricingCurrency: state.venue.pricingCurrency,
    );
    final dateIso = localCalendarDateIsoSV(selectedDate);

    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        MediaQuery.of(context).padding.bottom + 16,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            scheme.surfaceContainerLow.withValues(alpha: 0),
            scheme.surfaceContainerLow,
          ],
        ),
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasSlot) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${state.venue.name} · ${court.name} · '
                    '${_slotTime(state.selectedSlot!, court.durationMinutes)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                if (state.pricePerPlayerCents != null)
                  DualPrice(
                    primaryLabel: formatMoneyFromMinor(
                      state.pricePerPlayerCents!,
                      currency,
                    ),
                    secondaryLabel: secondaryBsLabelSV(
                      primaryMinor: state.pricePerPlayerCents!,
                      primaryCurrency: currency,
                      rates: exchangeRates,
                      effectiveDateIso: dateIso,
                    ),
                    suffix: 'costo total',
                  ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          SizedBox(
            width: double.infinity,
            height: 54,
            child: FilledButton.icon(
              onPressed: ready ? onSubmit : null,
              icon: state.submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(AppIcons.check),
              label: Text(ready ? 'Crear partida' : 'Elige cancha y horario'),
            ),
          ),
        ],
      ),
    );
  }

  static String _slotTime(String iso, int durationMinutes) {
    // Convención wall-clock-as-UTC: hora local de la sede en componentes UTC.
    final dt = DateTime.tryParse(iso);
    if (dt == null) return iso;
    final end = dt.add(Duration(minutes: durationMinutes));
    String hhmm(DateTime d) =>
        '${d.hour.toString().padLeft(2, '0')}:'
        '${d.minute.toString().padLeft(2, '0')}';
    return '${hhmm(dt)} - ${hhmm(end)}';
  }
}
