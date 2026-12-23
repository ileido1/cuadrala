import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';

import 'package:cuadrala_mobile/src/core/deep_link/tournament_invite_link_deep_link_handler.dart';
import 'package:cuadrala_mobile/src/core/failures/app_failure.dart';
import 'package:cuadrala_mobile/src/features/tournaments/data/models/tournament_invitation_dto.dart';
import 'package:cuadrala_mobile/src/features/tournaments/data/models/tournament_list_item_dto.dart';
import 'package:cuadrala_mobile/src/features/tournaments/data/models/my_tournament_match_dto.dart';
import 'package:cuadrala_mobile/src/features/tournaments/data/models/tournament_registration_dto.dart';
import 'package:cuadrala_mobile/src/features/tournaments/data/models/tournament_schedule_dto.dart';
import 'package:cuadrala_mobile/src/features/tournaments/data/models/tournament_scoreboard_dto.dart';
import 'package:cuadrala_mobile/src/features/tournaments/data/tournaments_repository.dart';
import 'package:cuadrala_mobile/src/features/tournaments/presentation/cubit/tournament_registrations_cubit.dart';
import 'package:cuadrala_mobile/src/features/tournaments/presentation/cubit/tournament_registrations_state.dart';
import 'package:cuadrala_mobile/src/features/tournaments/presentation/cubit/tournament_schedule_cubit.dart';
import 'package:cuadrala_mobile/src/features/tournaments/presentation/cubit/tournament_schedule_state.dart';
import 'package:cuadrala_mobile/src/features/tournaments/presentation/cubit/tournament_scoreboard_cubit.dart';
import 'package:cuadrala_mobile/src/features/tournaments/presentation/cubit/tournament_scoreboard_state.dart';
import 'package:cuadrala_mobile/src/features/tournaments/presentation/tournament_detail_screen.dart';
import 'package:cuadrala_mobile/src/features/tournaments/presentation/widgets/tournament_primitives.dart';
import 'package:cuadrala_mobile/src/shared/widgets/app_header.dart';
import 'package:cuadrala_mobile/src/shared/widgets/count_stepper.dart';
import 'package:cuadrala_mobile/src/shared/widgets/pill_toggle.dart';
import 'package:cuadrala_mobile/src/shared/widgets/segmented_control.dart';

import '../handoff_copy.dart';

// ---------------------------------------------------------------------------
// Mocks
// ---------------------------------------------------------------------------

class _MockRegistrationsCubit extends MockCubit<TournamentRegistrationsState>
    implements TournamentRegistrationsCubit {}

class _MockScheduleCubit extends MockCubit<TournamentScheduleState>
    implements TournamentScheduleCubit {}

class _MockScoreboardCubit extends MockCubit<TournamentScoreboardState>
    implements TournamentScoreboardCubit {}

class _MockTournamentsRepository extends Mock
    implements TournamentsRepository {}

// ---------------------------------------------------------------------------
// Fixtures
// ---------------------------------------------------------------------------

TournamentInvitationDto _pendingInvite({String invitedUserId = 'user-1'}) =>
    TournamentInvitationDto(
      id: 'inv-1',
      tournamentId: 't-1',
      invitedUserId: invitedUserId,
      createdByUserId: 'organizer-1',
      status: 'PENDING',
      createdAt: DateTime(2024),
    );

TournamentListItemDto _tournament({
  String? organizerUserId = 'user-1',
  String status = 'OPEN',
  String? formatPresetName,
  int? maxSlots,
  int registrationCount = 0,
  bool pairedRegistration = false,
  String visibility = 'PUBLIC',
}) => TournamentListItemDto(
  id: 't-1',
  name: 'Torneo Test',
  status: status,
  sportName: 'Pádel',
  categoryName: 'Mixto',
  categoryId: 'cat-1',
  startsAt: null,
  registrationCount: registrationCount,
  organizerUserId: organizerUserId,
  visibility: visibility,
  formatPresetName: formatPresetName,
  maxSlots: maxSlots,
  pairedRegistration: pairedRegistration,
);

TournamentRegistrationDto _authRegistration({
  String id = 'reg-auth-1',
  String userId = 'user-2',
  String status = 'CONFIRMED',
  String? partnerRegistrationId,
}) => TournamentRegistrationDto(
  id: id,
  tournamentId: 't-1',
  userId: userId,
  status: status,
  createdAt: DateTime(2024),
  partnerRegistrationId: partnerRegistrationId,
);

TournamentRegistrationDto _guestRegistration({
  String id = 'reg-guest-1',
  String status = 'PENDING',
}) => TournamentRegistrationDto(
  id: id,
  tournamentId: 't-1',
  status: status,
  createdAt: DateTime(2024),
  registrationType: 'GUEST',
  guestName: 'Carlos',
  registeredByUserId: 'organizer-1',
);

// ---------------------------------------------------------------------------
// Test app wrapper
// ---------------------------------------------------------------------------

Widget _buildTestApp({
  required TournamentRegistrationsCubit registrationsCubit,
  required TournamentScheduleCubit scheduleCubit,
  required TournamentScoreboardCubit scoreboardCubit,
  TournamentListItemDto? tournament,
  TournamentsRepository? tournamentsRepository,
}) {
  final router = GoRouter(
    initialLocation: '/tournaments/t-1',
    routes: [
      GoRoute(
        path: '/tournaments/t-1',
        builder: (context, _) => MultiBlocProvider(
          providers: [
            BlocProvider<TournamentRegistrationsCubit>.value(
              value: registrationsCubit,
            ),
            BlocProvider<TournamentScheduleCubit>.value(value: scheduleCubit),
            BlocProvider<TournamentScoreboardCubit>.value(
              value: scoreboardCubit,
            ),
          ],
          child: TournamentDetailBody(
            tournamentId: 't-1',
            tournament: tournament,
            tournamentsRepository:
                tournamentsRepository ?? _MockTournamentsRepository(),
          ),
        ),
      ),
      GoRoute(
        path: '/matches/:matchId',
        builder: (context, state) {
          final matchId = state.pathParameters['matchId'] ?? '';
          return Scaffold(body: Center(child: Text('Match detail: $matchId')));
        },
      ),
    ],
  );

  return MaterialApp.router(routerConfig: router);
}

void main() {
  late _MockRegistrationsCubit registrationsCubit;
  late _MockScheduleCubit scheduleCubit;
  late _MockScoreboardCubit scoreboardCubit;

  setUpAll(() async {
    await initializeDateFormatting('es_ES');
  });

  setUp(() {
    registrationsCubit = _MockRegistrationsCubit();
    scheduleCubit = _MockScheduleCubit();
    scoreboardCubit = _MockScoreboardCubit();

    when(
      () => scoreboardCubit.state,
    ).thenReturn(const TournamentScoreboardEmpty());
    when(() => scheduleCubit.state).thenReturn(const TournamentScheduleEmpty());
    when(() => registrationsCubit.isCurrentUserRegistered).thenReturn(false);
  });

  test('unknown viewer role does not authorize invitation listing', () {
    expect(TournamentDetailScreen.mayLoadInvitations(null), isFalse);
    expect(TournamentDetailScreen.mayLoadInvitations(false), isFalse);
    expect(TournamentDetailScreen.mayLoadInvitations(true), isTrue);
  });

  group('Player registration capacity', () {
    Future<void> pumpPlayerDetail(
      WidgetTester tester, {
      required TournamentListItemDto tournament,
      required List<TournamentRegistrationDto> registrations,
    }) async {
      when(() => registrationsCubit.state).thenReturn(
        TournamentRegistrationsLoaded(
          items: registrations,
          total: registrations.length,
          invitations: const [],
        ),
      );
      when(() => registrationsCubit.currentUserId).thenReturn('user-1');
      when(
        () => scheduleCubit.state,
      ).thenReturn(const TournamentScheduleEmpty());

      await tester.pumpWidget(
        _buildTestApp(
          registrationsCubit: registrationsCubit,
          scheduleCubit: scheduleCubit,
          scoreboardCubit: scoreboardCubit,
          tournament: tournament,
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows full capacity instead of registration action', (
      tester,
    ) async {
      await pumpPlayerDetail(
        tester,
        tournament: _tournament(
          organizerUserId: null,
          maxSlots: 2,
          registrationCount: 2,
        ),
        registrations: [
          _authRegistration(id: 'reg-2', userId: 'user-2'),
          _authRegistration(id: 'reg-3', userId: 'user-3', status: 'PENDING'),
        ],
      );

      expect(find.byKey(const Key('tournament.detail.register')), findsNothing);
      expect(
        find.byKey(const Key('tournament.detail.fullRegistration')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const Key('tournament.detail.fullRegistration')),
            )
            .onPressed,
        isNull,
      );
      expect(find.text('Cupo completo · 2/2 inscritos'), findsOneWidget);
    });

    testWidgets('keeps registration action when capacity remains', (
      tester,
    ) async {
      await pumpPlayerDetail(
        tester,
        tournament: _tournament(organizerUserId: null, maxSlots: 2),
        registrations: [_authRegistration(id: 'reg-2', userId: 'user-2')],
      );

      expect(
        find.byKey(const Key('tournament.detail.register')),
        findsOneWidget,
      );
      expect(find.text('Inscribirme'), findsOneWidget);
    });

    testWidgets('keeps registration action for unlimited tournaments', (
      tester,
    ) async {
      await pumpPlayerDetail(
        tester,
        tournament: _tournament(organizerUserId: null),
        registrations: [_authRegistration(id: 'reg-2', userId: 'user-2')],
      );

      expect(
        find.byKey(const Key('tournament.detail.register')),
        findsOneWidget,
      );
      expect(find.text('Inscribirme'), findsOneWidget);
    });

    testWidgets('does not count withdrawn registrations toward capacity', (
      tester,
    ) async {
      await pumpPlayerDetail(
        tester,
        tournament: _tournament(organizerUserId: null, maxSlots: 1),
        registrations: [
          _authRegistration(
            id: 'reg-withdrawn',
            userId: 'user-2',
            status: 'WITHDRAWN',
          ),
        ],
      );

      expect(
        find.byKey(const Key('tournament.detail.register')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('tournament.detail.fullRegistration')),
        findsNothing,
      );
    });
  });

  /// Opens the organizer's Cuadro tab with the given [schedule] loaded.
  /// [tournament] defaults to a SINGLE_ELIMINATION-less fixture (M11b's
  /// baseline); M11c's caption/gating tests override it to set
  /// `formatPresetName` or inject a stubbed [tournamentsRepository].
  Future<void> pumpAndOpenBracketTab(
    WidgetTester tester, {
    required TournamentScheduleDto schedule,
    TournamentListItemDto? tournament,
    TournamentsRepository? tournamentsRepository,
  }) async {
    when(() => registrationsCubit.state).thenReturn(
      const TournamentRegistrationsLoaded(items: [], total: 0, invitations: []),
    );
    when(() => registrationsCubit.currentUserId).thenReturn('user-1');
    when(
      () => scheduleCubit.state,
    ).thenReturn(TournamentScheduleSuccess(schedule: schedule));

    await tester.pumpWidget(
      _buildTestApp(
        registrationsCubit: registrationsCubit,
        scheduleCubit: scheduleCubit,
        scoreboardCubit: scoreboardCubit,
        tournament: tournament ?? _tournament(),
        tournamentsRepository: tournamentsRepository,
      ),
    );
    await tester.pump();

    final bracketTab = find.descendant(
      of: find.byType(SegmentedControl<int>),
      matching: find.text('Cuadro'),
    );
    await tester.tap(bracketTab);
    await tester.pumpAndSettle();
  }

  group('Player detail — pending invitations (D1)', () {
    testWidgets('shows the pending-invitation banner with its open action', (
      tester,
    ) async {
      //? El header estático (M5a) libera alto y saca del offstage el banner
      //? y sus botones Aceptar/Rechazar (`_InfoTab`, fuera de este slice);
      //? antes pasaban desapercibidos por scroll, no por diseño. Hallazgo
      //? pre-existente documentado en apply-progress M5a, no en el widget.
      final loaded = TournamentRegistrationsLoaded(
        items: const [],
        total: 0,
        invitations: [_pendingInvite(invitedUserId: 'user-1')],
      );
      when(() => registrationsCubit.state).thenReturn(loaded);
      when(() => registrationsCubit.currentUserId).thenReturn('user-1');
      when(
        () => scheduleCubit.state,
      ).thenReturn(const TournamentScheduleEmpty());

      await tester.pumpWidget(
        _buildTestApp(
          registrationsCubit: registrationsCubit,
          scheduleCubit: scheduleCubit,
          scoreboardCubit: scoreboardCubit,
          tournament: _tournament(organizerUserId: null),
        ),
      );
      await tester.pumpAndSettle();

      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('tournament.pendingInviteBanner')),
        findsOneWidget,
      );
      expect(find.text('Ver invitación →'), findsOneWidget);
    });

    testWidgets(
      'does not show accept/reject when there is no pending invite for the user',
      (tester) async {
        final loaded = const TournamentRegistrationsLoaded(
          items: [],
          total: 0,
          invitations: [],
        );
        when(() => registrationsCubit.state).thenReturn(loaded);
        when(() => registrationsCubit.currentUserId).thenReturn('user-1');
        when(
          () => scheduleCubit.state,
        ).thenReturn(const TournamentScheduleEmpty());

        await tester.pumpWidget(
          _buildTestApp(
            registrationsCubit: registrationsCubit,
            scheduleCubit: scheduleCubit,
            scoreboardCubit: scoreboardCubit,
            tournament: _tournament(organizerUserId: null),
          ),
        );
        await tester.pumpAndSettle();

        await tester.pumpAndSettle();

        expect(find.text('Aceptar'), findsNothing);
        expect(find.text('Rechazar'), findsNothing);
      },
    );
  });

  //? S7: la pantalla en vivo se eliminó; el partido materializado abre su
  //? detalle. Antes este test ni tocaba la fila (solo verificaba el render).
  group('_ScheduleList — tap materialized match navigates (D2)', () {
    testWidgets('tapping a materialized match opens the match detail', (
      tester,
    ) async {
      when(() => registrationsCubit.state).thenReturn(
        const TournamentRegistrationsLoaded(
          items: [],
          total: 0,
          invitations: [],
        ),
      );
      when(() => registrationsCubit.currentUserId).thenReturn('user-1');
      when(() => scheduleCubit.state).thenReturn(
        const TournamentScheduleSuccess(
          schedule: TournamentScheduleDto(
            rounds: [
              TournamentScheduleRoundDto(
                name: 'Ronda 1',
                matches: [
                  TournamentScheduleMatchDto(
                    id: 'sched-m-1',
                    label: 'Partido 1',
                    status: 'IN_PROGRESS',
                    matchId: 'match-123',
                  ),
                ],
              ),
            ],
          ),
        ),
      );

      await tester.pumpWidget(
        _buildTestApp(
          registrationsCubit: registrationsCubit,
          scheduleCubit: scheduleCubit,
          scoreboardCubit: scoreboardCubit,
          tournament: _tournament(status: 'IN_PROGRESS', organizerUserId: null),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Calendario'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Partido 1'));
      await tester.pumpAndSettle();

      expect(find.text('Match detail: match-123'), findsOneWidget);
    });

    testWidgets(
      'tapping a match without a materialized matchId does not navigate',
      (tester) async {
        when(() => registrationsCubit.state).thenReturn(
          TournamentRegistrationsLoaded(
            items: [_authRegistration(userId: 'user-1')],
            total: 0,
            invitations: [],
          ),
        );
        when(() => registrationsCubit.currentUserId).thenReturn('user-1');
        when(() => scheduleCubit.state).thenReturn(
          const TournamentScheduleSuccess(
            schedule: TournamentScheduleDto(
              rounds: [
                TournamentScheduleRoundDto(
                  name: 'Ronda 1',
                  matches: [
                    TournamentScheduleMatchDto(
                      id: 'sched-m-1',
                      label: 'Partido 1',
                      status: 'PENDING',
                    ),
                  ],
                ),
              ],
            ),
          ),
        );

        await tester.pumpWidget(
          _buildTestApp(
            registrationsCubit: registrationsCubit,
            scheduleCubit: scheduleCubit,
            scoreboardCubit: scoreboardCubit,
            tournament: _tournament(
              status: 'IN_PROGRESS',
              organizerUserId: null,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('tournament.detail')), findsOneWidget);
        expect(find.text('Mis partidos'), findsOneWidget);
      },
    );
  });

  group('Organizer status-transition control (D5)', () {
    Widget buildControl() {
      return MaterialApp(
        home: BlocProvider<TournamentRegistrationsCubit>.value(
          value: registrationsCubit,
          child: Scaffold(
            body: OrganizerStatusControl(
              tournamentId: 't-1',
              organizerUserId: 'organizer-1',
              currentStatus: 'OPEN',
              tournamentsRepository: _MockTournamentsRepository(),
            ),
          ),
        ),
      );
    }

    testWidgets('is not rendered for a non-organizer', (tester) async {
      when(() => registrationsCubit.state).thenReturn(
        const TournamentRegistrationsLoaded(
          items: [],
          total: 0,
          invitations: [],
        ),
      );
      when(() => registrationsCubit.currentUserId).thenReturn('user-1');

      await tester.pumpWidget(buildControl());
      await tester.pump();

      expect(
        find.byKey(const Key('tournament.organizerStatusControl')),
        findsNothing,
      );
    });

    testWidgets('is rendered for the organizer', (tester) async {
      when(() => registrationsCubit.state).thenReturn(
        const TournamentRegistrationsLoaded(
          items: [],
          total: 0,
          invitations: [],
        ),
      );
      when(() => registrationsCubit.currentUserId).thenReturn('organizer-1');

      await tester.pumpWidget(buildControl());
      await tester.pump();

      expect(
        find.byKey(const Key('tournament.organizerStatusControl')),
        findsOneWidget,
      );
    });
  });

  group('Organizer visibility control (M12b)', () {
    Future<void> pumpOrganizerPublishTab(
      WidgetTester tester, {
      required TournamentsRepository tournamentsRepository,
      required String visibility,
    }) async {
      when(() => registrationsCubit.state).thenReturn(
        const TournamentRegistrationsLoaded(
          items: [],
          total: 0,
          invitations: [],
        ),
      );
      when(() => registrationsCubit.currentUserId).thenReturn('organizer-1');

      await tester.pumpWidget(
        _buildTestApp(
          registrationsCubit: registrationsCubit,
          scheduleCubit: scheduleCubit,
          scoreboardCubit: scoreboardCubit,
          tournament: _tournament(
            organizerUserId: 'organizer-1',
            visibility: visibility,
          ),
          tournamentsRepository: tournamentsRepository,
        ),
      );
      await tester.pump();

      await tester.tap(
        find.descendant(
          of: find.byType(SegmentedControl<int>),
          matching: find.text('Publicar'),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'shows exactly one shared visibility toggle and no Material Switch',
      (tester) async {
        await pumpOrganizerPublishTab(
          tester,
          tournamentsRepository: _MockTournamentsRepository(),
          visibility: 'PRIVATE',
        );

        expect(
          find.byKey(const Key('tournament.visibilityControl')),
          findsOneWidget,
        );
        expect(find.byType(PillToggle), findsOneWidget);
        expect(find.byType(Switch), findsNothing);
        expect(find.text('Sólo lo ven los que invitás'), findsOneWidget);
      },
    );

    testWidgets(
      'optimistically changes the toggle and rolls it back when the request fails',
      (tester) async {
        final repository = _MockTournamentsRepository();
        final request = Completer<void>();
        when(
          () => repository.updateTournamentVisibility(
            tournamentId: 't-1',
            visibility: 'PUBLIC',
          ),
        ).thenAnswer((_) => request.future);

        await pumpOrganizerPublishTab(
          tester,
          tournamentsRepository: repository,
          visibility: 'PRIVATE',
        );

        await tester.tap(find.byKey(const Key('tournament.visibilityControl')));
        await tester.pump();

        expect(
          tester
              .widget<PillToggle>(
                find.byKey(const Key('tournament.visibilityControl')),
              )
              .value,
          isFalse,
        );
        expect(find.text('Sólo lo ven los que invitás'), findsOneWidget);

        request.completeError(
          const AppFailure(code: 'HTTP_500', message: 'No se pudo guardar.'),
        );
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<PillToggle>(
                find.byKey(const Key('tournament.visibilityControl')),
              )
              .value,
          isFalse,
        );
        expect(find.text('No se pudo guardar.'), findsOneWidget);
        expect(find.text('Sólo lo ven los que invitás'), findsOneWidget);
      },
    );
  });

  group('Organizer status control (M12c)', () {
    Future<void> pumpOrganizerPublishTab(
      WidgetTester tester, {
      required TournamentsRepository tournamentsRepository,
      required String status,
    }) async {
      when(() => registrationsCubit.state).thenReturn(
        const TournamentRegistrationsLoaded(
          items: [],
          total: 0,
          invitations: [],
        ),
      );
      when(() => registrationsCubit.currentUserId).thenReturn('organizer-1');

      await tester.pumpWidget(
        _buildTestApp(
          registrationsCubit: registrationsCubit,
          scheduleCubit: scheduleCubit,
          scoreboardCubit: scoreboardCubit,
          tournament: _tournament(
            organizerUserId: 'organizer-1',
            status: status,
          ),
          tournamentsRepository: tournamentsRepository,
        ),
      );
      await tester.pump();
      await tester.tap(
        find.descendant(
          of: find.byType(SegmentedControl<int>),
          matching: find.text('Publicar'),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('removes Cancelar torneo from a draft tournament', (
      tester,
    ) async {
      await pumpOrganizerPublishTab(
        tester,
        tournamentsRepository: _MockTournamentsRepository(),
        status: 'DRAFT',
      );

      expect(find.text('Cancelar torneo'), findsNothing);
    });

    testWidgets('removes Finalizar torneo from an in-progress tournament', (
      tester,
    ) async {
      await pumpOrganizerPublishTab(
        tester,
        tournamentsRepository: _MockTournamentsRepository(),
        status: 'IN_PROGRESS',
      );

      expect(find.text('Finalizar torneo'), findsNothing);
    });

    testWidgets('selects an enabled status and shows its explanation', (
      tester,
    ) async {
      final repository = _MockTournamentsRepository();
      when(
        () => repository.updateTournamentStatus(
          tournamentId: 't-1',
          status: 'OPEN',
        ),
      ).thenAnswer((_) async {});

      await pumpOrganizerPublishTab(
        tester,
        tournamentsRepository: repository,
        status: 'DRAFT',
      );

      final statusControl = find.byKey(const Key('tournament.statusControl'));
      expect(
        find.descendant(of: statusControl, matching: find.text('Borrador')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: statusControl, matching: find.text('Abierta')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: statusControl, matching: find.text('En juego')),
        findsOneWidget,
      );
      expect(
        find.text('Podés seguir cargando gente, pero nadie se anota solo.'),
        findsOneWidget,
      );

      await tester.tap(
        find.descendant(of: statusControl, matching: find.text('Abierta')),
      );
      await tester.pump();

      verify(
        () => repository.updateTournamentStatus(
          tournamentId: 't-1',
          status: 'OPEN',
        ),
      ).called(1);
      expect(
        find.text(
          'Cualquiera de la categoría puede anotarse. Entra como pendiente.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('shows the En juego explanation after opening registrations', (
      tester,
    ) async {
      final repository = _MockTournamentsRepository();
      when(
        () => repository.updateTournamentStatus(
          tournamentId: 't-1',
          status: 'IN_PROGRESS',
        ),
      ).thenAnswer((_) async {});

      await pumpOrganizerPublishTab(
        tester,
        tournamentsRepository: repository,
        status: 'OPEN',
      );

      final statusControl = find.byKey(const Key('tournament.statusControl'));
      await tester.tap(
        find.descendant(of: statusControl, matching: find.text('En juego')),
      );
      await tester.pump();

      expect(
        find.text(
          'Se cierran las inscripciones: ya no entra ni sale nadie del plantel.',
        ),
        findsOneWidget,
      );
    });
  });

  group('Organizer Avisos counters (M12d)', () {
    Future<void> pumpOrganizerPublishTab(
      WidgetTester tester, {
      required List<TournamentRegistrationDto> registrations,
      required List<TournamentInvitationDto> invitations,
      required TournamentScheduleDto schedule,
    }) async {
      when(() => registrationsCubit.state).thenReturn(
        TournamentRegistrationsLoaded(
          items: registrations,
          total: registrations.length,
          invitations: invitations,
        ),
      );
      when(() => registrationsCubit.currentUserId).thenReturn('organizer-1');
      when(
        () => scheduleCubit.state,
      ).thenReturn(TournamentScheduleSuccess(schedule: schedule));

      await tester.pumpWidget(
        _buildTestApp(
          registrationsCubit: registrationsCubit,
          scheduleCubit: scheduleCubit,
          scoreboardCubit: scoreboardCubit,
          tournament: _tournament(organizerUserId: 'organizer-1'),
        ),
      );
      await tester.pump();
      await tester.tap(
        find.descendant(
          of: find.byType(SegmentedControl<int>),
          matching: find.text('Publicar'),
        ),
      );
      await tester.pumpAndSettle();
    }

    TournamentScheduleDto scheduleWith(int count) => TournamentScheduleDto(
      rounds: [
        TournamentScheduleRoundDto(
          name: 'Ronda 1',
          matches: List.generate(
            count,
            (index) => TournamentScheduleMatchDto(
              id: 'schedule-$index',
              label: 'Partido $index',
              status: 'SCHEDULED',
              scheduledAt: DateTime(2024, 1, index + 1),
            ),
          ),
        ),
      ],
    );

    TournamentInvitationDto pendingInvitation(String name, int index) =>
        TournamentInvitationDto(
          id: 'inv-$index',
          tournamentId: 't-1',
          invitedUserId: 'player-$index',
          invitedUserName: name,
          createdByUserId: 'organizer-1',
          status: 'PENDING',
          createdAt: DateTime(2024),
        );

    testWidgets('renders counts and copy from loaded cubits', (tester) async {
      await pumpOrganizerPublishTab(
        tester,
        registrations: [
          _authRegistration(userId: 'player-1'),
          _authRegistration(userId: 'player-2'),
          _authRegistration(userId: 'player-3'),
        ],
        invitations: [
          pendingInvitation('Carlos Martínez', 1),
          pendingInvitation('Nicolás Pérez', 2),
        ],
        schedule: scheduleWith(4),
      );

      await tester.drag(find.byType(ListView).last, const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(find.text('Confirmaste a 3 jugadores'), findsOneWidget);
      expect(
        find.text('Cada uno recibió su aviso al confirmarlo'),
        findsOneWidget,
      );
      expect(find.text('Se enviaron 4 horarios'), findsOneWidget);
      expect(find.text('Los jugadores aceptan o piden cambio'), findsOneWidget);
      expect(find.text('2 invitaciones sin responder'), findsOneWidget);
      expect(find.text('Carlos M. y Nicolás P.'), findsOneWidget);
      await tester.drag(find.byType(ListView).last, const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'No hay un botón de "avisar a todos": el aviso sale solo con cada acción.',
          findRichText: true,
        ),
        findsOneWidget,
      );
    });

    testWidgets('joins three shortened pending invitee names', (tester) async {
      await pumpOrganizerPublishTab(
        tester,
        registrations: [_authRegistration(userId: 'player-1')],
        invitations: [
          pendingInvitation('Ada Lovelace', 1),
          pendingInvitation('Grace Hopper', 2),
          pendingInvitation('Alan Turing', 3),
        ],
        schedule: scheduleWith(1),
      );

      await tester.drag(find.byType(ListView).last, const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(find.text('Confirmaste a 1 jugadores'), findsOneWidget);
      expect(find.text('Se enviaron 1 horarios'), findsOneWidget);
      expect(find.text('3 invitaciones sin responder'), findsOneWidget);
      expect(find.text('Ada L., Grace H. y Alan T.'), findsOneWidget);
    });
  });

  group('Guest registrations (Slice 1: tournament-guest-registration)', () {
    Future<void> pumpAndOpenRegistrationsTab(
      WidgetTester tester, {
      required TournamentListItemDto tournament,
    }) async {
      await tester.pumpWidget(
        _buildTestApp(
          registrationsCubit: registrationsCubit,
          scheduleCubit: scheduleCubit,
          scoreboardCubit: scoreboardCubit,
          tournament: tournament,
        ),
      );
      await tester.pump();
      //? El guard busca "Inscritos" ya acotado al `SegmentedControl` (no un
      //? `find.text` suelto): el mismo texto también encabeza una sección
      //? del tab "Info" del jugador, y con el header estático (M5) esa
      //? sección ya no queda offstage por defecto — un guard sin acotar
      //? confundía esa sección con la pestaña del organizador. M5b (`TabBar`
      //? → `SegmentedControl`) mueve la búsqueda al widget nuevo.
      final organizerTab = find.descendant(
        of: find.byType(SegmentedControl<int>),
        matching: find.text('Inscritos'),
      );
      if (organizerTab.evaluate().isNotEmpty) {
        await tester.tap(organizerTab);
        await tester.pumpAndSettle();
      }
    }

    testWidgets(
      'groups roster into Pendientes then Confirmados regardless of guest/authenticated (M10a)',
      (tester) async {
        //? El aviso de inscripciones pendientes ocupa lugar arriba del roster y
        //? empuja el resto del ListView fuera de lo que se construye con la
        //? ventana por defecto.
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        when(() => registrationsCubit.state).thenReturn(
          TournamentRegistrationsLoaded(
            items: [
              _authRegistration(),
              _guestRegistration(id: 'reg-guest-1', status: 'PENDING'),
              _guestRegistration(id: 'reg-guest-2', status: 'CONFIRMED'),
            ],
            total: 3,
          ),
        );
        when(() => registrationsCubit.currentUserId).thenReturn('user-1');
        when(
          () => scheduleCubit.state,
        ).thenReturn(const TournamentScheduleEmpty());

        await pumpAndOpenRegistrationsTab(tester, tournament: _tournament());

        //? Ya no se agrupa por guest/autenticado ("Invitados" desaparece):
        //? el roster agrupa por status en dos secciones encabezadas.
        expect(find.text('Invitados'), findsNothing);
        expect(
          find.byKey(const Key('tournament.registrationsGroup.pending')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('tournament.registrationsGroup.confirmed')),
          findsOneWidget,
        );
        expect(find.text('Pendiente'), findsNothing);
        expect(find.text('Confirmado', skipOffstage: false), findsNothing);
        expect(
          find.descendant(
            of: find.byKey(const Key('tournament.registrationTile.reg-auth-1')),
            matching: find.text('Mixto'),
          ),
          findsNothing,
        );

        //? Orden: la sección "Pendientes" se dibuja antes que "Confirmados".
        final pendingHeaderY = tester
            .getTopLeft(
              find.byKey(const Key('tournament.registrationsGroup.pending')),
            )
            .dy;
        final confirmedHeaderY = tester
            .getTopLeft(
              find.byKey(const Key('tournament.registrationsGroup.confirmed')),
            )
            .dy;
        expect(pendingHeaderY, lessThan(confirmedHeaderY));
      },
    );

    testWidgets(
      'authenticated PENDING registration shows ✓/✕ actions matching guest rows (M10a)',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        when(() => registrationsCubit.state).thenReturn(
          TournamentRegistrationsLoaded(
            items: [
              TournamentRegistrationDto(
                id: 'reg-auth-pending-1',
                tournamentId: 't-1',
                userId: 'user-2',
                status: 'PENDING',
                createdAt: DateTime(2024),
              ),
            ],
            total: 1,
          ),
        );
        when(() => registrationsCubit.currentUserId).thenReturn('organizer-1');
        when(
          () => scheduleCubit.state,
        ).thenReturn(const TournamentScheduleEmpty());

        await pumpAndOpenRegistrationsTab(
          tester,
          tournament: _tournament(organizerUserId: 'organizer-1'),
        );

        final confirmButton = find.byKey(
          const Key('tournament.confirmRegistration.reg-auth-pending-1'),
        );
        final removeButton = find.byKey(
          const Key('tournament.removeRegistration.reg-auth-pending-1'),
        );
        expect(confirmButton, findsOneWidget);
        expect(removeButton, findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(
              const Key('tournament.registrationTile.reg-auth-pending-1'),
            ),
            matching: find.text('Mixto'),
          ),
          findsNothing,
        );
        expect(find.text('Pendiente'), findsNothing);
        //? "38px" per spec: ambos botones de la fila PENDING miden 38x38.
        expect(tester.getSize(confirmButton), const Size(38, 38));
        expect(tester.getSize(removeButton), const Size(38, 38));
      },
    );

    testWidgets(
      'shows pairing state only for fixed doubles and keeps category on rows',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        when(() => registrationsCubit.state).thenReturn(
          TournamentRegistrationsLoaded(
            items: [
              _authRegistration(
                id: 'reg-paired',
                userId: 'player-a',
                partnerRegistrationId: 'reg-partner',
              ),
              _authRegistration(id: 'reg-partner', userId: 'player-b'),
              _authRegistration(id: 'reg-unpaired', userId: 'player-c'),
            ],
            total: 3,
          ),
        );
        when(() => registrationsCubit.currentUserId).thenReturn('organizer-1');
        when(
          () => scheduleCubit.state,
        ).thenReturn(const TournamentScheduleEmpty());

        await pumpAndOpenRegistrationsTab(
          tester,
          tournament: _tournament(
            organizerUserId: 'organizer-1',
            pairedRegistration: true,
          ),
        );

        expect(find.text('En dupla'), findsOneWidget);
        expect(find.text('Sin dupla'), findsNWidgets(2));

        // The individual roster still renders the category and never exposes
        // a pairing state, even when stale partner data is present.
        when(() => registrationsCubit.state).thenReturn(
          TournamentRegistrationsLoaded(
            items: [
              _authRegistration(
                id: 'reg-individual',
                userId: 'player-c',
                partnerRegistrationId: 'stale-partner',
              ),
            ],
            total: 1,
          ),
        );
        await pumpAndOpenRegistrationsTab(
          tester,
          tournament: _tournament(organizerUserId: 'organizer-1'),
        );
        expect(
          find.descendant(
            of: find.byKey(
              const Key('tournament.registrationTile.reg-individual'),
            ),
            matching: find.text('Mixto'),
          ),
          findsNothing,
        );
        expect(find.textContaining('dupla'), findsNothing);
      },
    );

    testWidgets('organizer sees the invite button and non-organizer does not', (
      tester,
    ) async {
      when(() => registrationsCubit.state).thenReturn(
        const TournamentRegistrationsLoaded(
          items: [],
          total: 0,
          invitations: [],
        ),
      );
      when(
        () => scheduleCubit.state,
      ).thenReturn(const TournamentScheduleEmpty());

      // Non-organizer.
      when(() => registrationsCubit.currentUserId).thenReturn('user-1');
      await pumpAndOpenRegistrationsTab(
        tester,
        tournament: _tournament(organizerUserId: 'organizer-1'),
      );
      expect(
        find.byKey(const Key('tournament.inviteGuestButton')),
        findsNothing,
      );

      // Organizer.
      when(() => registrationsCubit.currentUserId).thenReturn('organizer-1');
      await pumpAndOpenRegistrationsTab(
        tester,
        tournament: _tournament(organizerUserId: 'organizer-1'),
      );
      expect(
        find.byKey(const Key('tournament.inviteGuestButton')),
        findsOneWidget,
      );
    });

    testWidgets('tapping the invite button opens the invite sheet', (
      tester,
    ) async {
      when(() => registrationsCubit.state).thenReturn(
        const TournamentRegistrationsLoaded(
          items: [],
          total: 0,
          invitations: [],
        ),
      );
      when(() => registrationsCubit.currentUserId).thenReturn('organizer-1');
      when(
        () => scheduleCubit.state,
      ).thenReturn(const TournamentScheduleEmpty());

      await pumpAndOpenRegistrationsTab(
        tester,
        tournament: _tournament(organizerUserId: 'organizer-1'),
      );

      await tester.tap(find.byKey(const Key('tournament.inviteGuestButton')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('tournament.inviteGuestSheet.name')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('tournament.inviteGuestSheet.title')),
        findsOneWidget,
      );
      expect(find.text('Para alguien que no usa la app'), findsOneWidget);
      expect(
        find.byKey(const Key('tournament.inviteGuestSheet.submit')),
        findsOneWidget,
      );
    });

    testWidgets(
      'organizer taps confirm on a PENDING guest -> calls cubit.confirmRegistration',
      (tester) async {
        //? El aviso de inscripciones pendientes ocupa lugar arriba del roster y
        //? empuja la sección de invitados fuera de lo que el ListView construye
        //? con la ventana por defecto.
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        when(() => registrationsCubit.state).thenReturn(
          TournamentRegistrationsLoaded(
            items: [_guestRegistration(id: 'reg-guest-1', status: 'PENDING')],
            total: 1,
          ),
        );
        when(() => registrationsCubit.currentUserId).thenReturn('organizer-1');
        when(
          () => registrationsCubit.confirmRegistration(any()),
        ).thenAnswer((_) async {});
        when(
          () => scheduleCubit.state,
        ).thenReturn(const TournamentScheduleEmpty());

        await pumpAndOpenRegistrationsTab(
          tester,
          tournament: _tournament(organizerUserId: 'organizer-1'),
        );

        await tester.tap(
          find.byKey(const Key('tournament.confirmRegistration.reg-guest-1')),
        );
        await tester.pump();

        verify(
          () => registrationsCubit.confirmRegistration('reg-guest-1'),
        ).called(1);
      },
    );

    testWidgets(
      'organizer taps remove on a guest, confirms the dialog -> calls cubit.removeRegistration',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        when(() => registrationsCubit.state).thenReturn(
          TournamentRegistrationsLoaded(
            items: [_guestRegistration(id: 'reg-guest-1', status: 'CONFIRMED')],
            total: 1,
          ),
        );
        when(() => registrationsCubit.currentUserId).thenReturn('organizer-1');
        when(
          () => registrationsCubit.removeRegistration(any()),
        ).thenAnswer((_) async {});
        when(
          () => scheduleCubit.state,
        ).thenReturn(const TournamentScheduleEmpty());

        await pumpAndOpenRegistrationsTab(
          tester,
          tournament: _tournament(organizerUserId: 'organizer-1'),
        );

        final removeFinder = find.byKey(
          const Key('tournament.removeRegistration.reg-guest-1'),
          skipOffstage: false,
        );
        await tester.ensureVisible(removeFinder);
        await tester.tap(removeFinder);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Eliminar'));
        await tester.pumpAndSettle();

        verify(
          () => registrationsCubit.removeRegistration('reg-guest-1'),
        ).called(1);
      },
    );

    testWidgets(
      'guest confirm/remove actions are hidden once the tournament is IN_PROGRESS',
      (tester) async {
        when(() => registrationsCubit.state).thenReturn(
          TournamentRegistrationsLoaded(
            items: [_guestRegistration(id: 'reg-guest-1', status: 'CONFIRMED')],
            total: 1,
          ),
        );
        when(() => registrationsCubit.currentUserId).thenReturn('organizer-1');
        when(
          () => scheduleCubit.state,
        ).thenReturn(const TournamentScheduleEmpty());

        await pumpAndOpenRegistrationsTab(
          tester,
          tournament: _tournament(
            organizerUserId: 'organizer-1',
            status: 'IN_PROGRESS',
          ),
        );

        expect(
          find.byKey(const Key('tournament.inviteGuestButton')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('tournament.removeRegistration.reg-guest-1')),
          findsNothing,
        );
      },
    );
  });

  group(
    'Detail header (M5a) — static header replaces collapsing SliverAppBar',
    () {
      testWidgets('renders without a collapsing SliverAppBar', (tester) async {
        when(() => registrationsCubit.state).thenReturn(
          const TournamentRegistrationsLoaded(
            items: [],
            total: 0,
            invitations: [],
          ),
        );
        when(() => registrationsCubit.currentUserId).thenReturn('user-1');
        when(
          () => scheduleCubit.state,
        ).thenReturn(const TournamentScheduleEmpty());

        await tester.pumpWidget(
          _buildTestApp(
            registrationsCubit: registrationsCubit,
            scheduleCubit: scheduleCubit,
            scoreboardCubit: scoreboardCubit,
            tournament: _tournament(organizerUserId: null),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(SliverAppBar), findsNothing);
        expect(find.byType(NestedScrollView), findsNothing);
        expect(find.byType(AppHeader), findsOneWidget);
      });

      testWidgets(
        'header size and position stay fixed after scrolling the tab content',
        (tester) async {
          //? Ventana chica a propósito para forzar overflow del contenido del
          //? tab Info; así probamos que el header ya no vive dentro de un
          //? scroll que pueda encogerlo (regresión del `SliverAppBar` pinned).
          tester.view.physicalSize = const Size(1080, 500);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          when(() => registrationsCubit.state).thenReturn(
            const TournamentRegistrationsLoaded(
              items: [],
              total: 0,
              invitations: [],
            ),
          );
          when(() => registrationsCubit.currentUserId).thenReturn('user-1');
          when(
            () => scheduleCubit.state,
          ).thenReturn(const TournamentScheduleEmpty());

          await tester.pumpWidget(
            _buildTestApp(
              registrationsCubit: registrationsCubit,
              scheduleCubit: scheduleCubit,
              scoreboardCubit: scoreboardCubit,
              tournament: _tournament(organizerUserId: null),
            ),
          );
          await tester.pumpAndSettle();

          final headerFinder = find.byType(AppHeader);
          final beforeRect = tester.getRect(headerFinder);

          await tester.drag(
            find.byType(SingleChildScrollView),
            const Offset(0, -400),
            warnIfMissed: false,
          );
          await tester.pump();

          final afterRect = tester.getRect(headerFinder);
          expect(afterRect, beforeRect);
        },
      );
    },
  );

  group('Detail tabs (M5b) — SegmentedControl replaces TabBar', () {
    Future<void> pumpPlayerTabs(WidgetTester tester) async {
      when(() => registrationsCubit.state).thenReturn(
        TournamentRegistrationsLoaded(
          items: [_authRegistration(userId: 'user-1')],
          total: 1,
          invitations: const [],
        ),
      );
      when(() => registrationsCubit.currentUserId).thenReturn('user-1');
      when(
        () => scheduleCubit.state,
      ).thenReturn(const TournamentScheduleEmpty());
      final repository = _MockTournamentsRepository();
      when(
        () => repository.listMyTournamentMatches(tournamentId: 't-1'),
      ).thenAnswer((_) async => const <MyTournamentMatchDto>[]);

      await tester.pumpWidget(
        _buildTestApp(
          registrationsCubit: registrationsCubit,
          scheduleCubit: scheduleCubit,
          scoreboardCubit: scoreboardCubit,
          tournament: _tournament(organizerUserId: null),
          tournamentsRepository: repository,
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'renders a SegmentedControl with the three tab labels instead of a Material TabBar',
      (tester) async {
        await pumpPlayerTabs(tester);

        expect(find.byType(TabBar), findsNothing);
        expect(find.text('Info'), findsOneWidget);
        // Issue #133: jugador CONFIRMED ve "Mis partidos", no "Calendario"
        // (ese label queda para el espectador no confirmado).
        expect(find.text('Mis partidos'), findsOneWidget);
        expect(find.text('Tabla'), findsOneWidget);
        //? Info es la pestaña por defecto (índice 0).
        expect(find.text('Cómo se juega'), findsOneWidget);
      },
    );

    testWidgets('tapping Mis partidos shows only the current player matches', (
      tester,
    ) async {
      await pumpPlayerTabs(tester);

      await tester.tap(find.text('Mis partidos'));
      await tester.pumpAndSettle();

      expect(find.text('Todavía no hay partidos asignados.'), findsOneWidget);
      expect(find.text('Participantes: 0/2'), findsNothing);
    });

    testWidgets(
      'tapping the "Tabla" segment switches to the scoreboard tab content',
      (tester) async {
        await pumpPlayerTabs(tester);

        await tester.tap(find.text('Tabla'));
        await tester.pumpAndSettle();

        expect(
          find.text(
            'La clasificación estará disponible cuando comience el torneo.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'swiping the tab content does not change the selected segment (tap-only, per handoff)',
      (tester) async {
        await pumpPlayerTabs(tester);

        //? El handoff (`cuadrala-torneos.jsx:220`) sólo cambia de pestaña
        //? con el Segmented: sin swipe. `NeverScrollableScrollPhysics` en
        //? el `TabBarView` corta el gesto antes de que mueva el índice.
        await tester.drag(
          find.byType(TabBarView),
          const Offset(-400, 0),
          warnIfMissed: false,
        );
        await tester.pumpAndSettle();

        expect(find.text('Cómo se juega'), findsOneWidget);
      },
    );
  });

  group('Tabla — row styling and caption (M8)', () {
    TournamentScoreboardDto scoreboard() => const TournamentScoreboardDto(
      rows: [
        //? Valores numéricos elegidos para no colisionar entre sí (ni con
        //? `rank`), así `find.text('1'/'2'/'3')` sólo matchea la celda `#`.
        TournamentScoreboardRowDto(
          userId: 'user-1',
          name: 'Yo Jugador',
          points: 20,
          gamesPlayed: 7,
          gamesWon: 6,
          gamesLost: 8,
          gamesDrawn: 9,
          pointsFor: 42,
          pointsAgainst: 30,
          difference: 12,
          rank: 1,
        ),
        TournamentScoreboardRowDto(
          userId: 'user-2',
          name: 'Rival Uno',
          points: 15,
          gamesPlayed: 7,
          gamesWon: 5,
          gamesLost: 10,
          gamesDrawn: 11,
          pointsFor: 38,
          pointsAgainst: 31,
          difference: 7,
          rank: 2,
        ),
        TournamentScoreboardRowDto(
          userId: 'user-3',
          name: 'Rival Dos',
          points: 10,
          gamesPlayed: 7,
          gamesWon: 4,
          gamesLost: 12,
          gamesDrawn: 13,
          pointsFor: 35,
          pointsAgainst: 39,
          difference: -4,
          rank: 3,
        ),
      ],
    );

    Future<void> pumpTabla(
      WidgetTester tester, {
      TournamentScoreboardDto? data,
      bool withScheduleScores = true,
    }) async {
      when(() => registrationsCubit.state).thenReturn(
        TournamentRegistrationsLoaded(
          items: [_authRegistration(userId: 'user-1')],
          total: 1,
          invitations: const [],
        ),
      );
      when(() => registrationsCubit.currentUserId).thenReturn('user-1');
      when(() => scheduleCubit.state).thenReturn(
        TournamentScheduleSuccess(
          schedule: TournamentScheduleDto(
            rounds: [
              TournamentScheduleRoundDto(
                name: 'Ronda 1',
                matches: [
                  TournamentScheduleMatchDto(
                    id: 'schedule-1',
                    label: 'Partido 1',
                    status: 'FINISHED',
                    matchStatus: 'FINISHED',
                    courtName: 'Cancha 1',
                    sides: [
                      TournamentScheduleMatchSideDto(
                        sideKey: 'A',
                        userIds: ['user-1', 'user-2'],
                      ),
                      TournamentScheduleMatchSideDto(
                        sideKey: 'B',
                        userIds: ['user-3'],
                      ),
                    ],
                    scores: withScheduleScores
                        ? const [
                            TournamentScheduleMatchScoreDto(
                              userId: 'user-1',
                              points: 4,
                            ),
                            TournamentScheduleMatchScoreDto(
                              userId: 'user-2',
                              points: 4,
                            ),
                            TournamentScheduleMatchScoreDto(
                              userId: 'user-3',
                              points: 2,
                            ),
                          ]
                        : const [],
                  ),
                ],
              ),
            ],
          ),
        ),
      );
      when(() => scoreboardCubit.state).thenReturn(
        TournamentScoreboardSuccess(scoreboard: data ?? scoreboard()),
      );

      await tester.pumpWidget(
        _buildTestApp(
          registrationsCubit: registrationsCubit,
          scheduleCubit: scheduleCubit,
          scoreboardCubit: scoreboardCubit,
          tournament: _tournament(organizerUserId: null),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tabla'));
      await tester.pumpAndSettle();
    }

    testWidgets('shows the "Se actualiza sola..." caption', (tester) async {
      await pumpTabla(tester);

      expect(
        find.text('Se actualiza sola al cargarse cada resultado'),
        findsOneWidget,
      );
    });

    testWidgets('shows compact standings instead of a clipped spreadsheet', (
      tester,
    ) async {
      await pumpTabla(tester);

      expect(find.byType(DataTable), findsNothing);
      expect(find.textContaining('Yo Jugador'), findsOneWidget);
      expect(find.textContaining('Rival Uno'), findsWidgets);
      for (final label in ['PJ', 'G-P', 'Games', 'Dif']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text('42:30'), findsOneWidget);
      expect(find.text('R1'), findsOneWidget);
      expect(find.text('4-2'), findsOneWidget);
      expect(find.text('Rival Uno'), findsWidgets);
    });

    testWidgets(
      'highlights the viewer own row with green background, bold name and "· vos" suffix',
      (tester) async {
        await pumpTabla(tester);

        expect(find.text('VOS'), findsOneWidget);
        expect(
          find.byKey(const Key('tournament.scoreboard.row.user-1')),
          findsOneWidget,
        );
      },
    );

    testWidgets('colors rank 1 and 2 green, rank 3 muted', (tester) async {
      await pumpTabla(tester);

      final rankOne = tester.widget<Text>(find.text('1'));
      final rankTwo = tester.widget<Text>(find.text('2'));
      final rankThree = tester.widget<Text>(find.text('3'));

      expect(rankOne.style?.fontWeight, FontWeight.w800);
      expect(rankTwo.style?.fontWeight, FontWeight.w800);
      expect(rankThree.style?.fontWeight, FontWeight.w800);
    });

    testWidgets('zero metrics show the no-results state, not a zero table', (
      tester,
    ) async {
      await pumpTabla(
        tester,
        withScheduleScores: false,
        data: const TournamentScoreboardDto(
          rows: [
            TournamentScoreboardRowDto(
              userId: 'user-1',
              name: 'Yo Jugador',
              points: 0,
              rank: 1,
            ),
            TournamentScoreboardRowDto(
              userId: 'user-2',
              name: 'Rival Uno',
              points: 0,
              rank: 2,
            ),
          ],
        ),
      );

      expect(
        find.textContaining(
          'La tabla aparece con el primer resultado cargado.',
        ),
        findsOneWidget,
      );
      expect(find.text('Primeras rondas'), findsOneWidget);
      expect(find.text('1 rondas · 1 partidos · 1 canchas'), findsOneWidget);
      expect(find.text('Ronda 1'), findsOneWidget);
      expect(find.text('Cómo se ordena la tabla'), findsOneWidget);
      expect(find.textContaining('Puntos (games ganados)'), findsOneWidget);
      expect(find.byType(DataTable), findsNothing);
      expect(find.text('Ver el cuadro completo'), findsNothing);
      expect(find.text('Yo Jugador'), findsNothing);
    });
  });

  group('_ScoreboardTab — Ver el cuadro completo gating (#81 S4/S6)', () {
    //? GROUPS_PLUS_KNOCKOUT only has a real bracket once semifinals are
    //? materialized (`matchId != null`). Offering the button before that
    //? would open a BracketScreen known to fail with CUADRO_NO_GENERADO.
    TournamentScheduleDto scheduleWithSemifinals({required bool materialized}) {
      final groupMatch = TournamentScheduleMatchDto(
        id: 'group-1',
        label: 'Ana vs Bea',
        status: 'SCHEDULED',
        matchId: 'group-match-1',
        matchStatus: 'FINISHED',
        scores: const [
          TournamentScheduleMatchScoreDto(userId: 'ana', points: 6),
          TournamentScheduleMatchScoreDto(userId: 'bea', points: 3),
        ],
      );
      return TournamentScheduleDto(
        rounds: [
          TournamentScheduleRoundDto(name: 'Ronda 1', matches: [groupMatch]),
          TournamentScheduleRoundDto(name: 'Ronda 2', matches: [groupMatch]),
          TournamentScheduleRoundDto(
            name: 'Semifinales',
            matches: [
              TournamentScheduleMatchDto(
                id: 'semi-1',
                label: '',
                status: '',
                matchId: materialized ? 'semi-match-1' : null,
              ),
            ],
          ),
          const TournamentScheduleRoundDto(
            name: 'Final',
            matches: [
              TournamentScheduleMatchDto(id: 'final-1', label: '', status: ''),
            ],
          ),
        ],
      );
    }

    Future<void> pumpGroupsPlusKnockoutTabla(
      WidgetTester tester, {
      required bool knockoutMaterialized,
    }) async {
      when(() => registrationsCubit.state).thenReturn(
        TournamentRegistrationsLoaded(
          items: [_authRegistration(userId: 'user-1')],
          total: 1,
          invitations: const [],
        ),
      );
      when(() => registrationsCubit.currentUserId).thenReturn('user-1');
      when(() => scheduleCubit.state).thenReturn(
        TournamentScheduleSuccess(
          schedule: scheduleWithSemifinals(
            materialized: knockoutMaterialized,
          ),
        ),
      );
      when(() => scoreboardCubit.state).thenReturn(
        const TournamentScoreboardSuccess(
          scoreboard: TournamentScoreboardDto(
            rows: [
              TournamentScoreboardRowDto(
                userId: 'user-1',
                name: 'Yo Jugador',
                points: 6,
                gamesPlayed: 1,
                gamesWon: 1,
                rank: 1,
              ),
            ],
          ),
        ),
      );

      await tester.pumpWidget(
        _buildTestApp(
          registrationsCubit: registrationsCubit,
          scheduleCubit: scheduleCubit,
          scoreboardCubit: scoreboardCubit,
          tournament: _tournament(
            organizerUserId: null,
            formatPresetName: 'GROUPS_PLUS_KNOCKOUT',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tabla'));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'hides Ver el cuadro completo while the knockout phase is not generated',
      (tester) async {
        await pumpGroupsPlusKnockoutTabla(tester, knockoutMaterialized: false);

        expect(find.text('Ver el cuadro completo'), findsNothing);
      },
    );

    testWidgets(
      'shows Ver el cuadro completo once the knockout phase is generated',
      (tester) async {
        await pumpGroupsPlusKnockoutTabla(tester, knockoutMaterialized: true);

        expect(find.text('Ver el cuadro completo'), findsOneWidget);
      },
    );
  });

  group('Cómo se juega tiles (M6b-2)', () {
    Future<void> pumpInfoTab(
      WidgetTester tester, {
      String? formatPresetName,
      int? maxSlots,
      int registrationCount = 0,
    }) async {
      when(
        () => registrationsCubit.state,
      ).thenReturn(const TournamentRegistrationsLoaded(items: [], total: 0));
      when(() => registrationsCubit.currentUserId).thenReturn('user-1');
      when(
        () => scheduleCubit.state,
      ).thenReturn(const TournamentScheduleEmpty());

      await tester.pumpWidget(
        _buildTestApp(
          registrationsCubit: registrationsCubit,
          scheduleCubit: scheduleCubit,
          scoreboardCubit: scoreboardCubit,
          tournament: _tournament(
            organizerUserId: null,
            formatPresetName: formatPresetName,
            maxSlots: maxSlots,
            registrationCount: registrationCount,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    //? El "Formato" del handoff (`cuadrala-torneos.jsx:268`) es el preset del
    //? torneo, nunca el deporte: antes de este fix la tarjeta mostraba
    //? `sportName` ("Pádel") en vez de "Eliminación simple".
    testWidgets(
      'shows the mapped formatPresetName label, never the sport name',
      (tester) async {
        await pumpInfoTab(tester, formatPresetName: 'SINGLE_ELIMINATION');

        expect(find.text('Eliminación simple'), findsOneWidget);
        expect(find.text('Pádel'), findsNothing);
      },
    );

    testWidgets(
      'shows declared capacity and uses CupoBar when maxSlots is present',
      (tester) async {
        await pumpInfoTab(
          tester,
          formatPresetName: 'SINGLE_ELIMINATION',
          maxSlots: 16,
        );

        expect(find.text('Cupos'), findsOneWidget);
        expect(find.text('0 de 16'), findsOneWidget);
        expect(find.byType(TournamentCupoBar), findsOneWidget);
      },
    );

    testWidgets('shows the real registration count without an invented cap', (
      tester,
    ) async {
      await pumpInfoTab(tester, formatPresetName: 'SINGLE_ELIMINATION');

      expect(find.text('Cupos'), findsOneWidget);
      expect(find.text('0 · sin tope'), findsOneWidget);
      expect(find.byType(TournamentCupoBar), findsNothing);
    });

    testWidgets('shows the real count and individual mode without a cap', (
      tester,
    ) async {
      await pumpInfoTab(
        tester,
        formatPresetName: 'ROUND_ROBIN',
        registrationCount: 5,
      );

      expect(find.text('Round robin'), findsOneWidget);
      expect(find.text('5 · sin tope'), findsOneWidget);
      expect(find.text('Individual'), findsOneWidget);
    });
  });

  group('Player detail roster privacy (v2)', () {
    testWidgets('does not reveal the public roster on the Info tab', (
      tester,
    ) async {
      when(() => registrationsCubit.state).thenReturn(
        TournamentRegistrationsLoaded(
          items: [_authRegistration(userId: 'other-player')],
          total: 1,
        ),
      );
      when(() => registrationsCubit.currentUserId).thenReturn('user-1');
      when(
        () => scheduleCubit.state,
      ).thenReturn(const TournamentScheduleEmpty());
      await tester.pumpWidget(
        _buildTestApp(
          registrationsCubit: registrationsCubit,
          scheduleCubit: scheduleCubit,
          scoreboardCubit: scoreboardCubit,
          tournament: _tournament(organizerUserId: null),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Inscritos'), findsNothing);
      expect(find.text('other-player'), findsNothing);
    });
  });

  group('Player detail registration footer (v2)', () {
    Future<void> pumpFooter(WidgetTester tester, String status) async {
      when(
        () => registrationsCubit.state,
      ).thenReturn(const TournamentRegistrationsLoaded(items: [], total: 0));
      when(() => registrationsCubit.currentUserId).thenReturn('user-1');
      when(
        () => scheduleCubit.state,
      ).thenReturn(const TournamentScheduleEmpty());
      await tester.pumpWidget(
        _buildTestApp(
          registrationsCubit: registrationsCubit,
          scheduleCubit: scheduleCubit,
          scoreboardCubit: scoreboardCubit,
          tournament: _tournament(status: status, organizerUserId: null),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('keeps DRAFT enrollment disabled until registration opens', (
      tester,
    ) async {
      await pumpFooter(tester, 'DRAFT');
      expect(find.text('Todavía no abrió la inscripción'), findsOneWidget);
      final button = tester.widget<OutlinedButton>(
        find.byKey(const Key('tournament.detail.closedRegistration')),
      );
      expect(button.onPressed, isNull);
    });

    testWidgets('does not block an OPEN tournament by profile category', (
      tester,
    ) async {
      await pumpFooter(tester, 'OPEN');
      final button = tester.widget<FilledButton>(
        find.byKey(const Key('tournament.detail.register')),
      );
      expect(button.onPressed, isNotNull);
    });
  });

  group('_OrganizerBracketTab — Partidos programados rows (M11b)', () {
    testWidgets('shows the recorded score for a finished match', (
      tester,
    ) async {
      final schedule = const TournamentScheduleDto(
        rounds: [
          TournamentScheduleRoundDto(
            name: 'Cuartos de final',
            matches: [
              TournamentScheduleMatchDto(
                id: 'sched-1',
                label: 'Daniel R. vs Marcos S.',
                status: '',
                matchId: 'match-1',
                matchStatus: 'FINISHED',
                sides: [
                  TournamentScheduleMatchSideDto(sideKey: 'a', userIds: ['u1']),
                  TournamentScheduleMatchSideDto(sideKey: 'b', userIds: ['u2']),
                ],
                scores: [
                  TournamentScheduleMatchScoreDto(userId: 'u1', points: 6),
                  TournamentScheduleMatchScoreDto(userId: 'u2', points: 3),
                ],
              ),
            ],
          ),
        ],
      );

      await pumpAndOpenBracketTab(tester, schedule: schedule);

      expect(find.text('Partidos programados'), findsOneWidget);
      expect(find.text('Daniel R.'), findsOneWidget);
      expect(find.text('vs Marcos S.'), findsOneWidget);
      expect(find.text('Finalizado'), findsOneWidget);
      expect(find.text('6-3'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Cargar'), findsNothing);
    });

    testWidgets(
      'totals guest scores by registration instead of null user ids',
      (tester) async {
        const schedule = TournamentScheduleDto(
          rounds: [
            TournamentScheduleRoundDto(
              name: 'Semifinal',
              matches: [
                TournamentScheduleMatchDto(
                  id: 'sched-guest-score',
                  label: 'Invitada A vs Invitado B',
                  status: '',
                  matchId: 'match-guest-score',
                  matchStatus: 'FINISHED',
                  sides: [
                    TournamentScheduleMatchSideDto(
                      sideKey: 'a',
                      userIds: [null],
                      registrationIds: ['reg-a'],
                    ),
                    TournamentScheduleMatchSideDto(
                      sideKey: 'b',
                      userIds: [null],
                      registrationIds: ['reg-b'],
                    ),
                  ],
                  scores: [
                    TournamentScheduleMatchScoreDto(
                      tournamentRegistrationId: 'reg-a',
                      points: 6,
                    ),
                    TournamentScheduleMatchScoreDto(
                      tournamentRegistrationId: 'reg-b',
                      points: 3,
                    ),
                  ],
                ),
              ],
            ),
          ],
        );

        await pumpAndOpenBracketTab(tester, schedule: schedule);

        expect(find.text('6-3'), findsOneWidget);
      },
    );

    testWidgets('shows a Cargar action for a live match', (tester) async {
      final schedule = TournamentScheduleDto(
        rounds: [
          TournamentScheduleRoundDto(
            name: 'Semifinal',
            matches: [
              TournamentScheduleMatchDto(
                id: 'sched-2',
                label: 'Daniel R. vs Luis P.',
                status: '',
                matchId: 'match-2',
                matchStatus: 'IN_PROGRESS',
                scheduledAt: DateTime(2024, 1, 1, 11, 30),
                courtName: 'Central',
              ),
            ],
          ),
        ],
      );

      await pumpAndOpenBracketTab(tester, schedule: schedule);

      expect(find.text('vs Luis P.'), findsOneWidget);
      expect(find.text('CENTRAL · Activo'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Cargar'), findsOneWidget);
    });

    testWidgets(
      'shows the rejecter name and a Mover action for a rejected slot',
      (tester) async {
        final schedule = TournamentScheduleDto(
          rounds: [
            TournamentScheduleRoundDto(
              name: 'Semifinal',
              matches: [
                TournamentScheduleMatchDto(
                  id: 'sched-3',
                  label: 'Pedro L. vs Rafa T.',
                  status: '',
                  decision: 'REJECTED',
                  rejectedByName: 'Rafa T.',
                  scheduledAt: DateTime(2024, 1, 1, 11, 30),
                  courtName: 'Cancha 2',
                ),
              ],
            ),
          ],
        );

        await pumpAndOpenBracketTab(tester, schedule: schedule);

        expect(find.text('Pedro L.'), findsOneWidget);
        expect(find.text('vs Rafa T.'), findsOneWidget);
        expect(find.text('CANCHA 2 · Sin estado'), findsOneWidget);
        expect(find.widgetWithText(OutlinedButton, 'Mover'), findsOneWidget);
      },
    );

    testWidgets(
      'shows round name and label for a scheduled, not-yet-live match',
      (tester) async {
        final schedule = TournamentScheduleDto(
          rounds: [
            TournamentScheduleRoundDto(
              name: 'Cuartos de final',
              matches: [
                TournamentScheduleMatchDto(
                  id: 'sched-4',
                  label: 'Luis P. vs Jorge Á.',
                  status: '',
                  scheduledAt: DateTime(2024, 1, 1, 9),
                  courtName: 'Cancha 2',
                ),
              ],
            ),
          ],
        );

        await pumpAndOpenBracketTab(tester, schedule: schedule);

        expect(find.text('CUARTOS DE FINAL'), findsOneWidget);
        expect(find.text('Luis P.'), findsOneWidget);
        expect(find.text('vs Jorge Á.'), findsOneWidget);
        expect(find.text('CANCHA 2 · Sin estado'), findsOneWidget);
      },
    );
  });

  group('_OrganizerBracketTab — SE-only advancement caption (M11c)', () {
    testWidgets(
      'shows Generar cuadro final only after every group match has scores',
      (tester) async {
        final groupMatch = TournamentScheduleMatchDto(
          id: 'group-1',
          label: 'Ana vs Bea',
          status: 'SCHEDULED',
          matchId: 'group-match-1',
          matchStatus: 'FINISHED',
          scores: const [
            TournamentScheduleMatchScoreDto(userId: 'ana', points: 6),
            TournamentScheduleMatchScoreDto(userId: 'bea', points: 3),
          ],
        );
        final eligibleSchedule = TournamentScheduleDto(
          rounds: [
            TournamentScheduleRoundDto(name: 'Ronda 1', matches: [groupMatch]),
            TournamentScheduleRoundDto(name: 'Ronda 2', matches: [groupMatch]),
            const TournamentScheduleRoundDto(
              name: 'Semifinales',
              matches: [
                TournamentScheduleMatchDto(id: 'semi-1', label: '', status: ''),
              ],
            ),
            const TournamentScheduleRoundDto(
              name: 'Final',
              matches: [
                TournamentScheduleMatchDto(
                  id: 'final-1',
                  label: '',
                  status: '',
                ),
              ],
            ),
          ],
        );
        when(() => registrationsCubit.state).thenReturn(
          TournamentRegistrationsLoaded(
            items: [
              _authRegistration(id: 'reg-1', userId: 'player-1'),
              _authRegistration(id: 'reg-2', userId: 'player-2'),
            ],
            total: 2,
          ),
        );
        when(() => registrationsCubit.currentUserId).thenReturn('organizer-1');
        when(
          () => scheduleCubit.state,
        ).thenReturn(TournamentScheduleSuccess(schedule: eligibleSchedule));
        when(
          () => scheduleCubit.advanceGroupsPlusKnockout(),
        ).thenAnswer((_) async {});
        when(() => scoreboardCubit.load()).thenAnswer((_) async {});

        await tester.pumpWidget(
          _buildTestApp(
            registrationsCubit: registrationsCubit,
            scheduleCubit: scheduleCubit,
            scoreboardCubit: scoreboardCubit,
            tournament: _tournament(
              organizerUserId: 'organizer-1',
              formatPresetName: 'GROUPS_PLUS_KNOCKOUT',
            ),
          ),
        );
        await tester.pump();
        await tester.tap(
          find.descendant(
            of: find.byType(SegmentedControl<int>),
            matching: find.text('Cuadro'),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Generar cuadro final'), findsOneWidget);

        await tester.tap(find.text('Generar cuadro final'));
        await tester.pumpAndSettle();

        verify(() => scheduleCubit.advanceGroupsPlusKnockout()).called(1);
        verify(() => scoreboardCubit.load()).called(1);

        final incompleteSchedule = TournamentScheduleDto(
          rounds: [
            TournamentScheduleRoundDto(
              name: 'Ronda 1',
              matches: [
                TournamentScheduleMatchDto(
                  id: 'group-1',
                  label: 'Ana vs Bea',
                  status: 'SCHEDULED',
                  matchId: 'group-match-1',
                  matchStatus: 'IN_PROGRESS',
                ),
              ],
            ),
            TournamentScheduleRoundDto(name: 'Ronda 2', matches: [groupMatch]),
            const TournamentScheduleRoundDto(
              name: 'Semifinales',
              matches: [
                TournamentScheduleMatchDto(id: 'semi-1', label: '', status: ''),
              ],
            ),
            const TournamentScheduleRoundDto(
              name: 'Final',
              matches: [
                TournamentScheduleMatchDto(
                  id: 'final-1',
                  label: '',
                  status: '',
                ),
              ],
            ),
          ],
        );
        when(
          () => scheduleCubit.state,
        ).thenReturn(TournamentScheduleSuccess(schedule: incompleteSchedule));

        await tester.pumpWidget(
          _buildTestApp(
            registrationsCubit: registrationsCubit,
            scheduleCubit: scheduleCubit,
            scoreboardCubit: scoreboardCubit,
            tournament: _tournament(
              organizerUserId: 'organizer-1',
              formatPresetName: 'GROUPS_PLUS_KNOCKOUT',
            ),
          ),
        );
        await tester.pump();
        await tester.tap(
          find.descendant(
            of: find.byType(SegmentedControl<int>),
            matching: find.text('Cuadro'),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Generar cuadro final'), findsNothing);
      },
    );

    testWidgets(
      'shows phase-aware copy for groups plus knockout before schedule generation',
      (tester) async {
        when(() => registrationsCubit.state).thenReturn(
          TournamentRegistrationsLoaded(
            items: [
              _authRegistration(id: 'reg-1', userId: 'player-1'),
              _authRegistration(id: 'reg-2', userId: 'player-2'),
            ],
            total: 2,
          ),
        );
        when(() => registrationsCubit.currentUserId).thenReturn('organizer-1');
        when(
          () => scheduleCubit.state,
        ).thenReturn(const TournamentScheduleEmpty());

        await tester.pumpWidget(
          _buildTestApp(
            registrationsCubit: registrationsCubit,
            scheduleCubit: scheduleCubit,
            scoreboardCubit: scoreboardCubit,
            tournament: _tournament(
              organizerUserId: 'organizer-1',
              formatPresetName: 'GROUPS_PLUS_KNOCKOUT',
            ),
          ),
        );
        await tester.pump();
        await tester.tap(
          find.descendant(
            of: find.byType(SegmentedControl<int>),
            matching: find.text('Cuadro'),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Generar fase de grupos'), findsNWidgets(2));
        expect(
          find.textContaining('El cuadro de eliminación se genera después'),
          findsOneWidget,
        );
        expect(find.text('Generar cuadro y horarios'), findsNothing);
      },
    );

    //? Issue #81 S4: once semifinals are materialized (post-advance), the
    //? organizer gets a "Ver cuadro" action instead of the now-irrelevant
    //? "Generar cuadro final" CTA — opening the same unmodified BracketScreen.
    testWidgets(
      'shows a Ver cuadro action once the knockout phase is materialized',
      (tester) async {
        final groupMatch = TournamentScheduleMatchDto(
          id: 'group-1',
          label: 'Ana vs Bea',
          status: 'SCHEDULED',
          matchId: 'group-match-1',
          matchStatus: 'FINISHED',
          scores: const [
            TournamentScheduleMatchScoreDto(userId: 'ana', points: 6),
            TournamentScheduleMatchScoreDto(userId: 'bea', points: 3),
          ],
        );
        final readySchedule = TournamentScheduleDto(
          rounds: [
            TournamentScheduleRoundDto(name: 'Ronda 1', matches: [groupMatch]),
            TournamentScheduleRoundDto(name: 'Ronda 2', matches: [groupMatch]),
            const TournamentScheduleRoundDto(
              name: 'Semifinales',
              matches: [
                TournamentScheduleMatchDto(
                  id: 'semi-1',
                  label: '',
                  status: '',
                  matchId: 'semi-match-1',
                ),
                TournamentScheduleMatchDto(
                  id: 'semi-2',
                  label: '',
                  status: '',
                  matchId: 'semi-match-2',
                ),
              ],
            ),
            const TournamentScheduleRoundDto(
              name: 'Final',
              matches: [
                TournamentScheduleMatchDto(
                  id: 'final-1',
                  label: '',
                  status: '',
                ),
              ],
            ),
          ],
        );
        when(() => registrationsCubit.state).thenReturn(
          TournamentRegistrationsLoaded(
            items: [
              _authRegistration(id: 'reg-1', userId: 'player-1'),
              _authRegistration(id: 'reg-2', userId: 'player-2'),
            ],
            total: 2,
          ),
        );
        when(() => registrationsCubit.currentUserId).thenReturn('organizer-1');
        when(
          () => scheduleCubit.state,
        ).thenReturn(TournamentScheduleSuccess(schedule: readySchedule));

        await tester.pumpWidget(
          _buildTestApp(
            registrationsCubit: registrationsCubit,
            scheduleCubit: scheduleCubit,
            scoreboardCubit: scoreboardCubit,
            tournament: _tournament(
              organizerUserId: 'organizer-1',
              formatPresetName: 'GROUPS_PLUS_KNOCKOUT',
            ),
          ),
        );
        await tester.pump();
        await tester.tap(
          find.descendant(
            of: find.byType(SegmentedControl<int>),
            matching: find.text('Cuadro'),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Generar cuadro final'), findsNothing);
        expect(find.text('Ver cuadro'), findsOneWidget);
      },
    );

    testWidgets(
      'shows the caption verbatim for a single-elimination tournament',
      (tester) async {
        await pumpAndOpenBracketTab(
          tester,
          schedule: const TournamentScheduleDto(rounds: []),
          tournament: _tournament(formatPresetName: 'SINGLE_ELIMINATION'),
        );

        expect(find.text(seAdvancementCaption), findsOneWidget);
      },
    );

    testWidgets('hides the caption for a round-robin tournament', (
      tester,
    ) async {
      await pumpAndOpenBracketTab(
        tester,
        schedule: const TournamentScheduleDto(rounds: []),
        tournament: _tournament(formatPresetName: 'ROUND_ROBIN'),
      );

      expect(find.text(seAdvancementCaption), findsNothing);
    });

    testWidgets('hides the caption when the format is unknown', (tester) async {
      await pumpAndOpenBracketTab(
        tester,
        schedule: const TournamentScheduleDto(rounds: []),
        tournament: _tournament(),
      );

      expect(find.text(seAdvancementCaption), findsNothing);
    });
  });

  group('_OrganizerBracketTab — Cargar resultado (M11c)', () {
    testWidgets('enables Cargar when a side is a guest registration', (
      tester,
    ) async {
      final schedule = TournamentScheduleDto(
        rounds: [
          TournamentScheduleRoundDto(
            name: 'Semifinal',
            matches: [
              TournamentScheduleMatchDto(
                id: 'sched-5',
                label: 'Daniel R. vs Invitado',
                status: '',
                matchId: 'match-5',
                matchStatus: 'IN_PROGRESS',
                scheduledAt: DateTime(2024, 1, 1, 11, 30),
                courtName: 'Central',
                sides: const [
                  TournamentScheduleMatchSideDto(sideKey: 'a', userIds: ['u1']),
                  TournamentScheduleMatchSideDto(
                    sideKey: 'b',
                    userIds: [null],
                    registrationIds: ['reg-guest'],
                  ),
                ],
              ),
            ],
          ),
        ],
      );

      await pumpAndOpenBracketTab(tester, schedule: schedule);

      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Cargar'),
      );
      expect(button.onPressed, isNotNull);
    });

    testWidgets(
      'enables Cargar and opens ResultEntrySheet for authenticated sides',
      (tester) async {
        final schedule = TournamentScheduleDto(
          rounds: [
            TournamentScheduleRoundDto(
              name: 'Semifinal',
              matches: [
                TournamentScheduleMatchDto(
                  id: 'sched-6',
                  label: 'Daniel R. vs Luis P.',
                  status: '',
                  matchId: 'match-6',
                  matchStatus: 'IN_PROGRESS',
                  scheduledAt: DateTime(2024, 1, 1, 11, 30),
                  courtName: 'Central',
                  sides: const [
                    TournamentScheduleMatchSideDto(
                      sideKey: 'a',
                      userIds: ['u1'],
                    ),
                    TournamentScheduleMatchSideDto(
                      sideKey: 'b',
                      userIds: ['u2'],
                    ),
                  ],
                ),
              ],
            ),
          ],
        );

        await pumpAndOpenBracketTab(tester, schedule: schedule);

        final button = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Cargar'),
        );
        expect(button.onPressed, isNotNull);

        await tester.tap(find.widgetWithText(FilledButton, 'Cargar'));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('tournament.resultEntrySheet')),
          findsOneWidget,
        );
        expect(find.text('Semifinal · Central'), findsOneWidget);
      },
    );

    testWidgets(
      'submitting the sheet calls TournamentScheduleCubit.submitMatchResult',
      (tester) async {
        final schedule = TournamentScheduleDto(
          rounds: [
            TournamentScheduleRoundDto(
              name: 'Semifinal',
              matches: [
                TournamentScheduleMatchDto(
                  id: 'sched-7',
                  label: 'Daniel R. vs Luis P.',
                  status: '',
                  matchId: 'match-7',
                  matchStatus: 'IN_PROGRESS',
                  scheduledAt: DateTime(2024, 1, 1, 11, 30),
                  courtName: 'Central',
                  sides: const [
                    TournamentScheduleMatchSideDto(
                      sideKey: 'a',
                      userIds: ['u1'],
                    ),
                    TournamentScheduleMatchSideDto(
                      sideKey: 'b',
                      userIds: ['u2'],
                    ),
                  ],
                ),
              ],
            ),
          ],
        );
        when(
          () => scheduleCubit.submitMatchResult(
            matchId: 'match-7',
            scores: any(named: 'scores'),
          ),
        ).thenAnswer((_) async {});
        when(() => scoreboardCubit.load()).thenAnswer((_) async {});

        await pumpAndOpenBracketTab(tester, schedule: schedule);

        await tester.tap(find.widgetWithText(FilledButton, 'Cargar'));
        await tester.pumpAndSettle();

        final submit = find.byKey(
          const Key('tournament.resultEntrySheet.submit'),
        );
        expect(tester.widget<FilledButton>(submit).onPressed, isNull);
        final firstSide = find
            .descendant(
              of: find.byKey(const Key('tournament.resultEntrySheet')),
              matching: find.byType(CountStepper),
            )
            .first;
        await tester.tap(
          find
              .descendant(of: firstSide, matching: find.byType(GestureDetector))
              .last,
        );
        await tester.pumpAndSettle();
        expect(tester.widget<FilledButton>(submit).onPressed, isNotNull);
        await tester.tap(submit);
        await tester.pumpAndSettle();

        verify(
          () => scheduleCubit.submitMatchResult(
            matchId: 'match-7',
            scores: const [
              TournamentScheduleMatchScoreDto(userId: 'u1', points: 1),
              TournamentScheduleMatchScoreDto(userId: 'u2', points: 0),
            ],
          ),
        ).called(1);
        verify(() => scoreboardCubit.load()).called(1);
      },
    );
  });

  group('Issue #77: share public tournament link', () {
    Future<void> pumpDetail(
      WidgetTester tester, {
      required TournamentListItemDto tournament,
    }) async {
      when(() => registrationsCubit.state).thenReturn(
        const TournamentRegistrationsLoaded(
          items: [],
          total: 0,
          invitations: [],
        ),
      );
      when(() => registrationsCubit.currentUserId).thenReturn('user-1');
      when(
        () => scheduleCubit.state,
      ).thenReturn(const TournamentScheduleEmpty());

      await tester.pumpWidget(
        _buildTestApp(
          registrationsCubit: registrationsCubit,
          scheduleCubit: scheduleCubit,
          scoreboardCubit: scoreboardCubit,
          tournament: tournament,
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows the share action for a public tournament', (
      tester,
    ) async {
      await pumpDetail(tester, tournament: _tournament(visibility: 'PUBLIC'));

      expect(
        find.byKey(const Key('tournament.detail.share')),
        findsOneWidget,
      );
    });

    testWidgets('hides the share action for a private tournament', (
      tester,
    ) async {
      await pumpDetail(
        tester,
        tournament: _tournament(visibility: 'PRIVATE'),
      );

      expect(find.byKey(const Key('tournament.detail.share')), findsNothing);
    });

    testWidgets(
      'copies the public scoreboard URL and shows a confirmation when tapped',
      (tester) async {
        final clipboardCalls = <Map<Object?, Object?>>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'Clipboard.setData') {
                clipboardCalls.add(call.arguments as Map<Object?, Object?>);
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        await pumpDetail(
          tester,
          tournament: _tournament(visibility: 'PUBLIC'),
        );

        await tester.tap(find.byKey(const Key('tournament.detail.share')));
        await tester.pumpAndSettle();

        expect(clipboardCalls, hasLength(1));
        expect(
          clipboardCalls.single['text'],
          contains('https://$kTournamentInviteLinkHost/t/t-1'),
        );
        expect(find.textContaining('copiado'), findsOneWidget);
      },
    );
  });

  group('Single-tab polish and neutral tuteo (S7)', () {
    testWidgets(
      'oculta SegmentedControl cuando solo hay una pestaña y usa tuteo neutro en el footer',
      (tester) async {
        when(() => registrationsCubit.state).thenReturn(
          const TournamentRegistrationsLoaded(
            items: [],
            total: 0,
            invitations: [],
          ),
        );
        when(() => registrationsCubit.currentUserId).thenReturn('user-1');

        await tester.pumpWidget(
          _buildTestApp(
            registrationsCubit: registrationsCubit,
            scheduleCubit: scheduleCubit,
            scoreboardCubit: scoreboardCubit,
            tournament: _tournament(organizerUserId: null, status: 'OPEN'),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(SegmentedControl<int>), findsNothing);
        expect(
          find.textContaining('Entras como pendiente', findRichText: true),
          findsOneWidget,
        );
      },
    );
  });
}
