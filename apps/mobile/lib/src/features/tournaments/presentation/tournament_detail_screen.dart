import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/deep_link/tournament_invite_link_deep_link_handler.dart';
import '../../../core/di/service_locator.dart';
import '../../../core/failures/app_failure.dart';
import '../../../core/formatting/money_format.dart';
import '../../../core/models/currency_code.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/theme/tournament_theme.dart';
import '../../../router/routes.dart';
import '../../../shared/widgets/app_header.dart';
import '../../../shared/widgets/pill_toggle.dart';
import '../../../shared/widgets/segmented_control.dart';
import '../../profile/data/models/user_rating_dto.dart';
import '../../profile/data/profile_repository.dart';
import '../../matches/data/matches_repository.dart';
import '../../venues/data/venues_repository.dart';
import '../data/models/tournament_invitation_dto.dart';
import '../data/models/tournament_list_item_dto.dart';
import '../data/models/my_tournament_match_dto.dart';
import '../data/models/viewer_tournament_dto.dart';
import 'tournament_format_label.dart';
import '../data/models/tournament_registration_dto.dart';
import '../data/models/tournament_schedule_dto.dart';
import '../data/models/tournament_scoreboard_dto.dart';
import '../data/tournaments_repository.dart';
import '../domain/tournament_status_transitions.dart';
import 'cubit/tournament_registrations_cubit.dart';
import 'cubit/tournament_registrations_state.dart';
import 'cubit/tournament_publish_cubit.dart';
import 'cubit/tournament_publish_state.dart';
import 'cubit/tournament_schedule_cubit.dart';
import 'cubit/tournament_schedule_state.dart';
import 'cubit/tournament_scoreboard_cubit.dart';
import 'cubit/tournament_scoreboard_state.dart';
import 'tournament_roster_grouping.dart';
import 'widgets/result_entry_sheet.dart';
import 'widgets/reschedule_sheet.dart';
import 'widgets/tournament_entry_check.dart';
import 'widgets/tournament_pairing_section.dart';
import 'screens/bracket_screen.dart';
import 'tournament_invitation_screen.dart';
import 'widgets/invite_guest_sheet.dart';
import 'widgets/my_tournament_match_card.dart';
import 'widgets/tournament_status_pill.dart';
import 'widgets/tournament_primitives.dart';
part 'tournament_detail/header_footer.dart';
part 'tournament_detail/player_tabs.dart';
part 'tournament_detail/org_bracket_tab.dart';
part 'tournament_detail/org_publish_tab.dart';
part 'tournament_detail/org_registrations_tab.dart';
part 'tournament_detail/info_tab.dart';

/// Etiquetas de las pestañas del detalle, en orden.
///
/// Público a propósito: los tests navegan tocando estas etiquetas, y el
/// nombre de la tercera cambió dos veces en dos días
/// (Inscripciones → Inscritos → Registrados) dejando la suite en rojo cada
/// vez, porque el texto estaba duplicado en los tests. Renombrar acá ahora
/// arrastra a los tests con él.
const tournamentDetailTabLabels = <String>['Info', 'Calendario', 'Tabla'];

/// Índice de la pestaña de información del torneo.
const tournamentInfoTabIndex = 0;

/// Índice de la pestaña de inscripciones dentro de [tournamentDetailTabLabels].
const tournamentRegistrationsTabIndex = 0;

/// Índice de la pestaña de tabla (bracket) dentro de [tournamentDetailTabLabels].
const tournamentBracketTabIndex = 2;

/// Tournament statuses that still allow generating/regenerating the
/// schedule and managing guest registrations (organizer confirm/remove),
/// mirroring the backend's `STATUSES_ALLOWING_SCHEDULE_GENERATION` /
/// registration guards.
const _kOrganizerManageableStatuses = {'DRAFT', 'OPEN'};

/// Helper para verificar si un usuario es el organizador del torneo.
/// Evita duplicar la lógica `organizerUserId != null && currentUserId == organizerUserId`
/// en múltiples widgets.
bool _isOrganizer(String? organizerUserId, String? currentUserId) {
  return organizerUserId != null &&
      currentUserId != null &&
      organizerUserId == currentUserId;
}

/// `MALE`/`FEMALE`/`MIXED` → la etiqueta en español del handoff, mismo mapeo
/// que `tournament_list_item_tile.dart:_genderTagLabel` (privado a ese
/// archivo, por eso se repite acá en vez de exponerlo). Un código
/// desconocido no se inventa: la etiqueta desaparece.
String? _headerGenderLabel(String? gender) => switch (gender) {
  'MALE' => 'Masculino',
  'FEMALE' => 'Femenino',
  'MIXED' => 'Mixto',
  _ => null,
};

/// Subtítulo del header del detalle: "{venue} · {gender} {categoría}",
/// igual al handoff (`cuadrala-torneos.jsx:216`). Los datos que el
/// organizador no declaró no se inventan: esa parte desaparece en vez de
/// mostrar un placeholder (mismo criterio que `TournamentListItemTile`).
String? _tournamentHeaderSubtitle(TournamentListItemDto? tournament) {
  if (tournament == null) return null;
  final genderLabel = _headerGenderLabel(tournament.gender);
  final categoryPart = genderLabel != null
      ? '$genderLabel ${tournament.categoryName}'
      : tournament.categoryName;
  final parts = [
    if (tournament.venueName != null) tournament.venueName!,
    categoryPart,
  ];
  return parts.join(' · ');
}

final class TournamentDetailScreen extends StatefulWidget {
  const TournamentDetailScreen({
    super.key,
    required this.tournamentId,
    this.extra,
    this.viewerIsOrganizer,
    this.openInvitation = false,
  });

  final String tournamentId;
  final Object? extra;
  final bool? viewerIsOrganizer;
  final bool openInvitation;

  @visibleForTesting
  static bool mayLoadInvitations(bool? viewerIsOrganizer) =>
      viewerIsOrganizer == true;

  @override
  State<TournamentDetailScreen> createState() => _TournamentDetailScreenState();
}

final class _TournamentDetailScreenState extends State<TournamentDetailScreen> {
  late final TournamentScheduleCubit _scheduleCubit;
  late final TournamentScoreboardCubit _scoreboardCubit;
  late final TournamentRegistrationsCubit _registrationsCubit;
  late final TournamentsRepository _tournamentsRepository;

  TournamentListItemDto? _tournament;
  bool? _viewerIsOrganizer;
  bool _loadingTournament = false;
  bool _tournamentLoadFailed = false;
  bool _invitationOpened = false;
  String? _pendingInvitationId;
  List<UserRatingDto>? _playerRatings;

  @override
  void initState() {
    super.initState();
    //? Lazy-load cubits only when tabs are accessed (not in initState)
    //? This prevents unnecessary 404s and loading states
    _scheduleCubit = getIt<TournamentScheduleCubit>(
      param1: widget.tournamentId,
    );
    _scoreboardCubit = getIt<TournamentScoreboardCubit>(
      param1: widget.tournamentId,
    );
    final viewerTournament = widget.extra is ViewerTournamentDto
        ? widget.extra as ViewerTournamentDto
        : null;
    _pendingInvitationId = viewerTournament?.pendingInvitationId;
    _tournament =
        viewerTournament?.tournament ??
        (widget.extra is TournamentListItemDto
            ? widget.extra as TournamentListItemDto
            : null);
    _viewerIsOrganizer =
        widget.viewerIsOrganizer ?? viewerTournament?.isOrganizer;
    _registrationsCubit =
        getIt<TournamentRegistrationsCubit>(param1: widget.tournamentId)..load(
          loadInvitationList: TournamentDetailScreen.mayLoadInvitations(
            _viewerIsOrganizer,
          ),
        );
    _tournamentsRepository = getIt<TournamentsRepository>();
    //? Only load registrations eagerly; others load on tab switch

    //? Cargar ratings del jugador en background para saber eligibilidad
    //? No awaitar acá para que el detalle se muestre rápido; el resolver
    //? maneja ratings == null como "no determinado aún".
    Future.microtask(_loadPlayerRatings);
    _loadOrganizerData();
    //? Solo fetch si: 1) no tenemos extra, 2) falta organizerUserId, o
    //? 3) el item del listado todavía no trae el preset de formato.
    //? Con organizerUserId en el listado DTO, evitamos spinner en 90% de los casos.
    if (_tournament == null) {
      _loadingTournament = true;
      _fetchTournament();
    } else if (_tournament!.organizerUserId == null ||
        _tournament!.formatPresetName == null) {
      //? Raro pero posible: tournament viene sin organizerUserId (API old version?)
      //? Fetch para asegurar que se carga
      _loadingTournament = true;
      _fetchTournament();
    }
    _openPendingInvitationIfRequested();
  }

  Future<void> _fetchTournament() async {
    try {
      final t = await getIt<TournamentsRepository>().getTournamentById(
        tournamentId: widget.tournamentId,
      );
      if (!mounted) return;
      setState(() {
        _tournament = t;
        _loadingTournament = false;
        _tournamentLoadFailed = false;
      });
      _loadOrganizerData();
      _openPendingInvitationIfRequested();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingTournament = false;
        _tournamentLoadFailed = true;
      });
    }
  }

  void _loadOrganizerData() {
    final isOrganizer =
        _viewerIsOrganizer ??
        _isOrganizer(
          _tournament?.organizerUserId,
          _registrationsCubit.currentUserId,
        );
    if (!isOrganizer) return;
    if (_scheduleCubit.state is TournamentScheduleInitial) {
      _scheduleCubit.load();
    }
    if (_scoreboardCubit.state is TournamentScoreboardInitial) {
      _scoreboardCubit.load();
    }
  }

  Future<void> _loadPlayerRatings() async {
    try {
      final ratings = await getIt<ProfileRepository>().getUserRatings(
        userId: 'me',
      );
      if (!mounted) return;
      setState(() => _playerRatings = ratings);
    } catch (_) {
      //? Eligibility resolver maneja ratings == null como desconocido.
      //? Si falla el fetch, simplemente no bloqueamos al usuario.
    }
  }

  @override
  void dispose() {
    _scheduleCubit.close();
    _scoreboardCubit.close();
    _registrationsCubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider.value(value: _scheduleCubit),
        BlocProvider.value(value: _scoreboardCubit),
        BlocProvider.value(value: _registrationsCubit),
      ],
      child:
          BlocListener<
            TournamentRegistrationsCubit,
            TournamentRegistrationsState
          >(
            listener: (_, state) {
              if (state is TournamentRegistrationsLoaded) {
                _loadOrganizerData();
              }
            },
            child: _loadingTournament
                ? const Scaffold(
                    body: Center(child: CircularProgressIndicator()),
                  )
                : _tournamentLoadFailed
                ? Scaffold(
                    appBar: AppBar(title: const Text('Torneo')),
                    body: SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Center(
                          child: _ErrorBox(
                            message: 'No se pudo cargar el torneo.',
                            onRetry: () {
                              setState(() => _loadingTournament = true);
                              _fetchTournament();
                            },
                          ),
                        ),
                      ),
                    ),
                  )
                : TournamentDetailBody(
                    tournamentId: widget.tournamentId,
                    tournament: _tournament,
                    viewerIsOrganizer: _viewerIsOrganizer,
                    playerRatings: _playerRatings,
                    tournamentsRepository: _tournamentsRepository,
                    onTournamentUpdated: _fetchTournament,
                  ),
          ),
    );
  }

  void _openPendingInvitationIfRequested() {
    if (!widget.openInvitation ||
        _invitationOpened ||
        _tournament == null ||
        _pendingInvitationId == null) {
      return;
    }
    _invitationOpened = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => BlocProvider.value(
            value: _registrationsCubit,
            child: TournamentInvitationScreen(
              tournament: _tournament!,
              invitationId: _pendingInvitationId!,
            ),
          ),
        ),
      );
    });
  }
}

/// Body of [TournamentDetailScreen], separated so it can be pumped directly
/// in widget tests against mocked cubits (see `tournament_detail_screen_test.dart`).
@visibleForTesting
final class TournamentDetailBody extends StatelessWidget {
  const TournamentDetailBody({
    super.key,
    required this.tournamentId,
    required this.tournament,
    this.viewerIsOrganizer,
    this.playerRatings,
    required this.tournamentsRepository,
    this.onTournamentUpdated,
  });

  final String tournamentId;
  final TournamentListItemDto? tournament;
  final bool? viewerIsOrganizer;
  final List<UserRatingDto>? playerRatings;
  final TournamentsRepository tournamentsRepository;
  final VoidCallback? onTournamentUpdated;

  @override
  Widget build(BuildContext context) {
    final registrationsState = context
        .watch<TournamentRegistrationsCubit>()
        .state;
    final registrationsCubit = context.read<TournamentRegistrationsCubit>();
    final currentRegistration =
        registrationsState is TournamentRegistrationsLoaded &&
            registrationsCubit.currentUserId != null
        ? registrationsState.registrationFor(registrationsCubit.currentUserId!)
        : null;
    final isOrganizer =
        viewerIsOrganizer ??
        _isOrganizer(
          tournament?.organizerUserId,
          registrationsCubit.currentUserId,
        );
    final showPlayerTabs =
        currentRegistration?.status == 'CONFIRMED' ||
        const {'IN_PROGRESS', 'COMPLETED'}.contains(tournament?.status);
    // Issue #133: el label de la segunda pestaña depende de qué contenido
    // muestra realmente (ver más abajo, línea ~576): "Mis partidos" para un
    // jugador CONFIRMED (muestra _MyMatchesTab), "Calendario" para el
    // espectador no confirmado (muestra _ScheduleTab).
    final tabs = isOrganizer
        ? const <String>['Inscritos', 'Cuadro', 'Publicar']
        : showPlayerTabs
        ? [
            tournamentDetailTabLabels[0],
            currentRegistration?.status == 'CONFIRMED'
                ? 'Mis partidos'
                : tournamentDetailTabLabels[1],
            tournamentDetailTabLabels[2],
          ]
        : const <String>['Info'];
    final invited =
        registrationsState is TournamentRegistrationsLoaded &&
        registrationsCubit.currentUserId != null &&
        registrationsState.pendingInvitationFor(
              registrationsCubit.currentUserId!,
            ) !=
            null;
    final pendingInvitation =
        registrationsState is TournamentRegistrationsLoaded &&
            registrationsCubit.currentUserId != null
        ? registrationsState.pendingInvitationFor(
            registrationsCubit.currentUserId!,
          )
        : null;

    // A `DefaultTabController` is required by the `TabBar`/`TabBarView` pair
    // below; without it, mounting this screen throws
    // "No TabController for TabBarView" (pre-existing gap fixed here since
    // it blocks every tab, including the invitations/schedule work below).
    // Mejora el contraste de acentos verdes ("Abierta", check de NIVEL) en
    // superficies oscuras sin alterar el fondo de los botones primarios.
    final baseTournamentTheme = TournamentTheme.apply(Theme.of(context));
    final isDark = baseTournamentTheme.brightness == Brightness.dark;
    final detailTheme = isDark
        ? baseTournamentTheme.copyWith(
            colorScheme: baseTournamentTheme.colorScheme.copyWith(
              primary: BrandColors.successGreen,
            ),
            extensions: [
              ...baseTournamentTheme.extensions.values.where(
                (e) => e is! TournamentTheme,
              ),
              (baseTournamentTheme.extension<TournamentTheme>() ??
                      const TournamentTheme(muted2: BrandColors.darkMuted2))
                  .copyWith(green: BrandColors.successGreen),
            ],
          )
        : baseTournamentTheme;

    return Theme(
      data: detailTheme,
      child: DefaultTabController(
        key: ValueKey(tabs.join('|')),
        length: tabs.length,
        child: Scaffold(
          key: const Key('tournament.detail'),
          body: Column(
            children: [
              // Static header (req. 5): replaces the collapsing `SliverAppBar` +
              // `_TournamentHeaderBg` pair. Scrolling the tab content below no
              // longer resizes or hides this header.
              AppHeader(
                title: tournament?.name ?? '',
                subtitle: _tournamentHeaderSubtitle(tournament),
                showBack: true,
                onBack: () {
                  //? Si entramos vía context.go (p. ej. tras crear el torneo)
                  //? no hay historial que hacer pop; caemos al home de torneos.
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go(Routes.torneosHome);
                  }
                },
                tournamentStyle: true,
                rightAction: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TournamentStatusPill(
                      status: tournament?.status,
                      small: true,
                      short: true,
                    ),
                    if (isOrganizer) ...[
                      const SizedBox(width: 6),
                      const _OrgBadge(),
                    ],
                    if (tournament != null) ...[
                      const SizedBox(width: 2),
                      IconButton(
                        key: const Key('tournament.detail.chat'),
                        onPressed: () => context.push(
                          Routes.tournamentChat(tournament!.id),
                        ),
                        icon: const Icon(AppIcons.chat, size: 18),
                        tooltip: 'Chat del torneo',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                    // Issue #77: sharing a private tournament's scoreboard
                    // makes no sense — nobody but its own participants could
                    // open it — so the action only shows up for PUBLIC ones.
                    if (tournament?.visibility == 'PUBLIC') ...[
                      const SizedBox(width: 2),
                      _ShareTournamentButton(tournament: tournament!),
                    ],
                  ],
                ),
              ),

              // Oculta la barra segmentada cuando solo existe una pestaña para
              // liberar espacio vertical en la parte superior.
              if (tabs.length > 1)
                Container(
                  color: Theme.of(context).colorScheme.surface,
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                  // `Builder` obtiene el `TabController` desde un contexto
                  // descendiente del `DefaultTabController` superior.
                  child: Builder(
                    builder: (context) {
                      final tabController = DefaultTabController.of(context);
                      return AnimatedBuilder(
                        animation: tabController,
                        builder: (context, _) => SegmentedControl<int>(
                          options: [
                            for (var i = 0; i < tabs.length; i++)
                              SegmentedOption(value: i, label: tabs[i]),
                          ],
                          value: tabController.index,
                          // Salto directo de índice al tocar cada segmento.
                          onChanged: (index) {
                            tabController.index = index;
                            final organizer = isOrganizer;
                            if (organizer && index == 1) {
                              if (context.read<TournamentScheduleCubit>().state
                                  is TournamentScheduleInitial) {
                                context.read<TournamentScheduleCubit>().load();
                              }
                              if (context
                                      .read<TournamentScoreboardCubit>()
                                      .state
                                  is TournamentScoreboardInitial) {
                                context
                                    .read<TournamentScoreboardCubit>()
                                    .load();
                              }
                            } else if (!organizer &&
                                index == 1 &&
                                currentRegistration?.status != 'CONFIRMED' &&
                                context.read<TournamentScheduleCubit>().state
                                    is TournamentScheduleInitial) {
                              context.read<TournamentScheduleCubit>().load();
                            } else if (index == 2 &&
                                context.read<TournamentScoreboardCubit>().state
                                    is TournamentScoreboardInitial) {
                              context.read<TournamentScoreboardCubit>().load();
                            }
                            if (!organizer &&
                                index == 2 &&
                                context.read<TournamentScheduleCubit>().state
                                    is TournamentScheduleInitial) {
                              context.read<TournamentScheduleCubit>().load();
                            }
                          },
                        ),
                      );
                    },
                  ),
                ),

              Expanded(
                child: TabBarView(
                  //? Sin swipe: el handoff cambia de pestaña únicamente con el
                  //? `Segmented` de arriba (`cuadrala-torneos.jsx:220`).
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    if (isOrganizer) ...[
                      _RegistrationsTab(
                        tournamentId: tournamentId,
                        organizerUserId: tournament?.organizerUserId,
                        organizerName: tournament?.organizerName,
                        tournamentStatus: tournament?.status,
                        viewerIsOrganizer: isOrganizer,
                        pairedRegistration:
                            tournament?.pairedRegistration ?? false,
                        maxSlots: tournament?.maxSlots,
                      ),
                      _OrganizerBracketTab(
                        tournamentId: tournamentId,
                        organizerUserId: tournament?.organizerUserId,
                        tournamentsRepository: tournamentsRepository,
                        formatPresetName: tournament?.formatPresetName,
                        venueId: tournament?.venueId,
                        tournamentStatus: tournament?.status,
                      ),
                      _OrganizerPublishTab(
                        tournament: tournament,
                        tournamentId: tournamentId,
                        organizerUserId: tournament?.organizerUserId,
                        tournamentsRepository: tournamentsRepository,
                        onTournamentUpdated: onTournamentUpdated,
                      ),
                    ] else ...[
                      _InfoTab(
                        tournament: tournament,
                        playerRatings: playerRatings,
                        registration: currentRegistration,
                        registrationsState: registrationsState,
                        invited: invited,
                        invitation: pendingInvitation,
                        onOpenInvitation: pendingInvitation == null
                            ? null
                            : () {
                                final cubit = context
                                    .read<TournamentRegistrationsCubit>();
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => BlocProvider.value(
                                      value: cubit,
                                      child: TournamentInvitationScreen(
                                        tournament: tournament!,
                                        invitationId: pendingInvitation.id,
                                      ),
                                    ),
                                  ),
                                );
                              },
                      ),
                      if (showPlayerTabs)
                        currentRegistration?.status == 'CONFIRMED'
                            ? _MyMatchesTab(
                                tournamentId: tournamentId,
                                tournamentsRepository: tournamentsRepository,
                              )
                            : _ScheduleTab(
                                tournamentId: tournamentId,
                                organizerUserId: tournament?.organizerUserId,
                              ),
                      if (showPlayerTabs)
                        _ScoreboardTab(
                          tournamentId: tournamentId,
                          tournament: tournament,
                          tournamentsRepository: tournamentsRepository,
                        ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          bottomNavigationBar: isOrganizer
              ? null
              : Builder(
                  builder: (context) {
                    final controller = DefaultTabController.of(context);
                    return AnimatedBuilder(
                      animation: controller,
                      builder: (context, _) => controller.index == 0
                          ? _TournamentFooter(tournament: tournament)
                          : const SizedBox.shrink(),
                    );
                  },
                ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Original tab classes
// ---------------------------------------------------------------------------
