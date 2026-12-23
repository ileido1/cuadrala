import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/sport/sport_classification.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/brand_colors.dart';
import '../../../../shared/widgets/error_state.dart';
import '../../../../shared/widgets/primary_button.dart';
import '../../../../shared/widgets/skeleton_list.dart';
import '../../../../shared/widgets/segmented_control.dart';
import '../../../../shared/widgets/selectable_chip.dart';
import '../../../catalog/data/catalog_repository.dart';
import '../../../catalog/data/models/category_dto.dart';
import '../../../catalog/data/models/sport_dto.dart';
import '../../../profile/data/profile_repository.dart';
import '../../data/models/onboarding_status_dto.dart';
import '../../data/models/player_sport_profile_dto.dart';
import '../../data/onboarding_repository.dart';
import '../cubit/onboarding_cubit.dart';
import '../cubit/onboarding_state.dart';

enum _DominantHandChoice { right, left, ambidextrous }

_DominantHandChoice _dominantHandFromWire(String? raw) =>
    switch (raw?.toUpperCase()) {
      'LEFT' => _DominantHandChoice.left,
      'AMBIDEXTROUS' => _DominantHandChoice.ambidextrous,
      _ => _DominantHandChoice.right,
    };

extension on _DominantHandChoice {
  String get wire => switch (this) {
        _DominantHandChoice.right => 'RIGHT',
        _DominantHandChoice.left => 'LEFT',
        _DominantHandChoice.ambidextrous => 'AMBIDEXTROUS',
      };

  String get label => switch (this) {
        _DominantHandChoice.right => 'Diestro',
        _DominantHandChoice.left => 'Zurdo',
        _DominantHandChoice.ambidextrous => 'Ambidiestro',
      };
}

class _SportMeta {
  const _SportMeta({required this.icon, required this.color});
  final IconData icon;
  final Color color;
}

const _sportIconsByCode = <String, IconData>{
  'PADEL': AppIcons.racquetSport,
  'TENNIS': AppIcons.racquetSport,
  'PICKLEBALL': AppIcons.racquetSport,
  'BEACH_TENNIS': AppIcons.racquetSport,
  'FOOTBALL5': AppIcons.soccerBall,
  'BASKETBALL3X3': AppIcons.basketball,
  'VOLLEY_BEACH': AppIcons.volleyball,
};

_SportMeta _metaFor(SportDto sport) => _SportMeta(
      icon: _sportIconsByCode[sport.code.toUpperCase()] ?? AppIcons.racquetSport,
      color: BrandColors.sportColorForCode(sport.code),
    );

class _PerSportSelection {
  SkillBand? band;
  String? categoryId;
  SidePreference courtSide = SidePreference.any;
}

class OnboardingSportProfilesPage extends StatefulWidget {
  const OnboardingSportProfilesPage({
    super.key,
    required this.onContinue,
    this.isActive = true,
  });

  final VoidCallback onContinue;

  /// `false` mientras el `PageView` del onboarding la precarga sin que el
  /// usuario haya llegado a este paso (ver `OnboardingLocationPage`, mismo
  /// patrón): evita disparar `listSports()`/`listSportProfiles()`/
  /// `getPlayerProfile()` de más, en paralelo con las llamadas que ya hace
  /// la página activa real.
  final bool isActive;

  @override
  State<OnboardingSportProfilesPage> createState() => _OnboardingSportProfilesPageState();
}

class _OnboardingSportProfilesPageState extends State<OnboardingSportProfilesPage> {
  bool _loading = true;
  String? _loadError;
  List<SportDto> _sports = const [];
  final Set<String> _selected = {};
  final Map<String, _PerSportSelection> _configBySportId = {};
  final Map<String, List<CategoryDto>> _categoriesBySportId = {};
  final Set<String> _categoryErrors = {};
  _DominantHandChoice _dominantHand = _DominantHandChoice.right;

  bool get _needsDominantHand =>
      _sports.any((s) => _selected.contains(s.id) && isRacketSportCode(s.code));

  @override
  void initState() {
    super.initState();
    _loadSportsWhenActive();
  }

  @override
  void didUpdateWidget(covariant OnboardingSportProfilesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isActive && widget.isActive) {
      _loadSportsWhenActive();
    }
  }

  void _loadSportsWhenActive() {
    if (!widget.isActive) return;
    _loadSports();
  }

  Future<void> _loadSports() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _loadError = null;
      });
    }
    try {
      final list = await getIt<CatalogRepository>().listSports();
      if (!mounted) return;
      setState(() => _sports = list);
      await _hydrateExistingProfiles(list);
    } catch (_) {
      // Informar el fallo con opción de reintentar en lugar de dejar la vista vacía.
      if (!mounted) return;
      setState(
        () => _loadError = 'No pudimos cargar los deportes. Intenta nuevamente.',
      );
    }
    if (!mounted) return;
    setState(() => _loading = false);
  }

  /// Precarga los perfiles ya guardados.
  ///
  /// `PUT /users/me/sport-profiles` REEMPLAZA la lista completa (y las
  /// categorías del usuario). Entrar acá a agregar un deporte sin traer lo
  /// existente borraría los perfiles anteriores, así que la precarga es
  /// obligatoria, no una comodidad.
  Future<void> _hydrateExistingProfiles(List<SportDto> sports) async {
    final existing = await getIt<OnboardingRepository>().listSportProfiles();
    if (!mounted || existing.isEmpty) return;

    final knownSportIds = sports.map((s) => s.id).toSet();
    for (final profile in existing) {
      if (!knownSportIds.contains(profile.sportId)) continue;
      await _loadCategoriesForSport(profile.sportId);
      if (!mounted) return;

      final categories = _categoriesBySportId[profile.sportId] ?? const [];
      final category =
          categories.where((c) => c.id == profile.categoryId).firstOrNull;
      setState(() {
        _selected.add(profile.sportId);
        _configFor(profile.sportId)
          ..band = skillBandFromApi(category?.skillBand)
          ..categoryId = category?.id
          ..courtSide = profile.sidePreference;
      });
    }

    //? La mano dominante se re-envía en cada guardado: sin precargarla, un
    //? zurdo que vuelva a esta pantalla se guardaría como diestro.
    try {
      final player = await getIt<ProfileRepository>().getPlayerProfile();
      if (!mounted) return;
      setState(() => _dominantHand = _dominantHandFromWire(player.dominantHand));
    } catch (_) {
      // Sin perfil de jugador se mantiene el valor por defecto.
    }
  }

  Future<void> _loadCategoriesForSport(String sportId) async {
    if (_categoriesBySportId.containsKey(sportId)) return;
    if (mounted && _categoryErrors.contains(sportId)) {
      setState(() => _categoryErrors.remove(sportId));
    }
    try {
      final list = await getIt<CatalogRepository>().listCategories(sportId: sportId);
      if (!mounted) return;
      setState(() {
        _categoriesBySportId[sportId] = list;
        _categoryErrors.remove(sportId);
      });
    } catch (_) {
      // No guardar lista vacía en caché para permitir reintentar la carga.
      if (!mounted) return;
      setState(() => _categoryErrors.add(sportId));
    }
  }

  _PerSportSelection _configFor(String sportId) {
    return _configBySportId.putIfAbsent(sportId, _PerSportSelection.new);
  }

  List<CategoryDto> _categoriesForBand(SportDto sport, SkillBand band) {
    final all = _categoriesBySportId[sport.id] ?? const [];
    final bandWire = band.name.toUpperCase();
    return all.where((c) => c.skillBand?.toUpperCase() == bandWire).toList()
      ..sort((a, b) => b.sortOrder.compareTo(a.sortOrder));
  }

  Future<void> _submit() async {
    if (_selected.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Selecciona al menos un deporte.')),
      );
      return;
    }

    for (final sport in _sports.where((s) => _selected.contains(s.id))) {
      final cfg = _configFor(sport.id);
      if (cfg.band == null || cfg.categoryId == null || cfg.categoryId!.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Completa la categoría para ${sport.name}.')),
        );
        return;
      }
      if (isRacketSportCode(sport.code) && cfg.courtSide == SidePreference.any) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Indica drive o revés para ${sport.name}.')),
        );
        return;
      }
    }

    final items = <({
      String sportId,
      double skillLevel,
      SidePreference sidePreference,
      String? categoryId,
    })>[];

    for (final sport in _sports.where((s) => _selected.contains(s.id))) {
      final cfg = _configFor(sport.id);
      final cats = _categoriesBySportId[sport.id] ?? const [];
      final cat = cats.where((c) => c.id == cfg.categoryId).firstOrNull;
      final slug = cat?.slug ?? '4ta';
      final skill = isRacketSportCode(sport.code)
          ? _racketSkillFromSlug(slug)
          : _teamSkillFromSlug(slug);

      items.add((
        sportId: sport.id,
        skillLevel: skill,
        sidePreference: isRacketSportCode(sport.code) ? cfg.courtSide : SidePreference.any,
        categoryId: cfg.categoryId,
      ));
    }

    final ok = await context.read<OnboardingCubit>().saveSportProfiles(
          items: items,
          dominantHand: _needsDominantHand ? _dominantHand.wire : null,
        );
    if (!mounted) return;
    if (ok) widget.onContinue();
  }

  double _racketSkillFromSlug(String slug) => switch (slug) {
        '8va' => 1.5,
        '7ma' => 2.0,
        '6ta' => 2.5,
        '5ta' => 3.0,
        '4ta' => 3.5,
        '3ra' => 4.5,
        '2da' => 5.5,
        '1ra' => 6.5,
        _ => 3.5,
      };

  double _teamSkillFromSlug(String slug) => switch (slug) {
        'recreativo' => 2.0,
        'intermedio' => 3.5,
        'competitivo' => 5.0,
        _ => 3.5,
      };

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<OnboardingCubit, OnboardingState>(
      builder: (context, state) {
        final saving = state.savingStep == OnboardingStep.sportProfiles;
        final scheme = Theme.of(context).colorScheme;

        if (_loading) {
          return const SkeletonList();
        }
        if (_loadError != null) {
          return SafeArea(
            child: ErrorState(
              icon: AppIcons.warning,
              message: _loadError!,
              onRetry: _loadSports,
            ),
          );
        }
        if (_sports.isEmpty) {
          return SafeArea(
            child: ErrorState(
              icon: AppIcons.warning,
              message: 'No hay deportes disponibles en este momento.',
              onRetry: _loadSports,
            ),
          );
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Tus deportes', style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 6),
                Text(
                  'Elige deportes, categoría y datos técnicos.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 14),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            mainAxisSpacing: 10,
                            crossAxisSpacing: 10,
                            childAspectRatio: 2.4,
                          ),
                          itemCount: _sports.length,
                          itemBuilder: (_, i) {
                            final sport = _sports[i];
                            final selected = _selected.contains(sport.id);
                            return _SportTile(
                              sport: sport,
                              selected: selected,
                              onTap: () async {
                                setState(() {
                                  if (selected) {
                                    _selected.remove(sport.id);
                                  } else {
                                    _selected.add(sport.id);
                                  }
                                });
                                if (!selected) {
                                  await _loadCategoriesForSport(sport.id);
                                }
                              },
                            );
                          },
                        ),
                        const SizedBox(height: 20),
                        for (final sport in _sports.where((s) => _selected.contains(s.id)))
                          _SportClassificationCard(
                            sport: sport,
                            config: _configFor(sport.id),
                            categories: _categoriesBySportId[sport.id],
                            hasCategoryError: _categoryErrors.contains(sport.id),
                            onRetryCategories: () => _loadCategoriesForSport(sport.id),
                            onBandChanged: (b) => setState(() {
                              _configFor(sport.id).band = b;
                              _configFor(sport.id).categoryId = null;
                            }),
                            onCategoryChanged: (id) =>
                                setState(() => _configFor(sport.id).categoryId = id),
                            onCourtSideChanged: (side) =>
                                setState(() => _configFor(sport.id).courtSide = side),
                            categoriesForBand: _categoriesForBand,
                          ),
                        if (_needsDominantHand) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Mano dominante',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w900,
                                ),
                          ),
                          const SizedBox(height: 8),
                          SegmentedControl<_DominantHandChoice>(
                            options: _DominantHandChoice.values
                                .map((h) => SegmentedOption(value: h, label: h.label))
                                .toList(),
                            value: _dominantHand,
                            onChanged: (h) => setState(() => _dominantHand = h),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (state.errorMessage != null && !saving)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      state.errorMessage!,
                      style: TextStyle(color: scheme.error),
                    ),
                  ),
                PrimaryButton(
                  label: 'Continuar',
                  icon: AppIcons.arrowForward,
                  height: 54,
                  isLoading: saving,
                  onPressed: _submit,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SportClassificationCard extends StatelessWidget {
  const _SportClassificationCard({
    required this.sport,
    required this.config,
    required this.categories,
    required this.hasCategoryError,
    required this.onRetryCategories,
    required this.onBandChanged,
    required this.onCategoryChanged,
    required this.onCourtSideChanged,
    required this.categoriesForBand,
  });

  final SportDto sport;
  final _PerSportSelection config;
  final List<CategoryDto>? categories;
  final bool hasCategoryError;
  final VoidCallback onRetryCategories;
  final ValueChanged<SkillBand> onBandChanged;
  final ValueChanged<String> onCategoryChanged;
  final ValueChanged<SidePreference> onCourtSideChanged;
  final List<CategoryDto> Function(SportDto sport, SkillBand band) categoriesForBand;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isRacket = isRacketSportCode(sport.code);
    final isTeam = isTeamSportCode(sport.code);

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              sport.name,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
            ),
            const SizedBox(height: 10),
            Text(
              isRacket ? 'Tu banda de nivel' : 'Tu nivel',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: SkillBand.values.map((band) {
                final selected = config.band == band;
                return SelectableChip(
                  label: skillBandLabel(band),
                  selected: selected,
                  onTap: () => onBandChanged(band),
                );
              }).toList(),
            ),
            if (config.band != null) ...[
              const SizedBox(height: 6),
              Text(
                isRacket
                    ? skillBandDescription(config.band!)
                    : teamBandDescription(config.band!),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 10),
              Text(
                isRacket ? 'Categoría' : 'Nivel',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 6),
              if (hasCategoryError)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'No pudimos cargar las categorías.',
                        style: TextStyle(color: scheme.error, fontSize: 12),
                      ),
                    ),
                    TextButton(
                      onPressed: onRetryCategories,
                      child: const Text('Reintentar'),
                    ),
                  ],
                )
              else if (categories == null)
                const LinearProgressIndicator()
              else if (categoriesForBand(sport, config.band!).isEmpty)
                Text(
                  'No hay categorías disponibles para este nivel.',
                  style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: categoriesForBand(sport, config.band!).map((c) {
                    final selected = config.categoryId == c.id;
                    return SelectableChip(
                      label: c.name,
                      selected: selected,
                      onTap: () => onCategoryChanged(c.id),
                    );
                  }).toList(),
                ),
            ],
            if (isRacket && config.categoryId != null) ...[
              const SizedBox(height: 12),
              Text(
                'Lado preferido en cancha',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 6),
              SegmentedControl<SidePreference>(
                options: const [
                  SegmentedOption(value: SidePreference.right, label: 'Drive (derecha)'),
                  SegmentedOption(value: SidePreference.left, label: 'Revés (izquierda)'),
                ],
                value: config.courtSide,
                onChanged: onCourtSideChanged,
              ),
            ],
            if (!isRacket && !isTeam)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Selecciona banda y categoría si el deporte lo requiere.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SportTile extends StatelessWidget {
  const _SportTile({
    required this.sport,
    required this.selected,
    required this.onTap,
  });

  final SportDto sport;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final meta = _metaFor(sport);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          color: selected ? scheme.primary.withValues(alpha: .08) : scheme.surface,
          border: Border.all(
            color: selected ? scheme.primary : scheme.outlineVariant,
            width: 1.5,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: meta.color,
              ),
              child: Icon(meta.icon, color: Colors.white, size: 21),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                sport.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
              ),
            ),
            if (selected) Icon(AppIcons.check, size: 18, color: scheme.primary),
          ],
        ),
      ),
    );
  }
}
