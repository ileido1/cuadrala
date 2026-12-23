import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:mocktail/mocktail.dart';

import 'package:cuadrala_mobile/src/core/di/service_locator.dart';
import 'package:cuadrala_mobile/src/core/theme/app_icons.dart';
import 'package:cuadrala_mobile/src/core/theme/app_theme.dart';
import 'package:cuadrala_mobile/src/features/auth/presentation/cubit/session_cubit.dart';
import 'package:cuadrala_mobile/src/features/auth/presentation/cubit/session_state.dart';
import 'package:cuadrala_mobile/src/features/onboarding/data/models/onboarding_status_dto.dart';
import 'package:cuadrala_mobile/src/features/onboarding/data/models/user_location_dto.dart';
import 'package:cuadrala_mobile/src/features/profile/data/models/player_profile_dto.dart';
import 'package:cuadrala_mobile/src/features/profile/data/models/user_me_dto.dart';
import 'package:cuadrala_mobile/src/features/profile/data/models/user_stats_dto.dart';
import 'package:cuadrala_mobile/src/features/profile/presentation/cubit/profile_cubit.dart';
import 'package:cuadrala_mobile/src/features/profile/presentation/cubit/profile_state.dart';
import 'package:cuadrala_mobile/src/router/app_router.dart';
import 'package:cuadrala_mobile/src/router/routes.dart';

class _MockSessionCubit extends MockCubit<SessionState>
    implements SessionCubit {}

class _MockProfileCubit extends MockCubit<ProfileState>
    implements ProfileCubit {}

const _me = UserMeDto(
  id: 'me-id',
  email: 'me@test.com',
  name: 'Test User',
  subscriptionType: 'FREE',
);

final _loaded = ProfileLoaded(
  me: _me,
  stats: const UserStatsDto(
    userId: 'me-id',
    matchesPlayed: 0,
    matchesWon: 0,
    matchesLost: 0,
    winRate: 0,
  ),
  ratings: const [],
  history: const [],
  playerProfile: const PlayerProfileDto(
    dominantHand: 'RIGHT',
    avatarUrl: 'https://cdn.example.test/public-avatar.png',
  ),
  onboardingStatus: const OnboardingStatusDto(
    completedSteps: [],
    pendingSteps: [],
    isComplete: true,
    completedAt: null,
  ),
  sportProfiles: const [],
  location: null,
  availability: const [],
  sports: const [],
);

void main() {
  late _MockProfileCubit profileCubit;
  late _MockSessionCubit sessionCubit;

  setUp(() async {
    await GetIt.I.reset();
    profileCubit = _MockProfileCubit();
    sessionCubit = _MockSessionCubit();
    when(() => profileCubit.state).thenReturn(_loaded);
    when(() => profileCubit.load()).thenAnswer((_) async {});
    whenListen(profileCubit, Stream.value(_loaded), initialState: _loaded);
    when(
      () => sessionCubit.state,
    ).thenReturn(const SessionState.authenticated());
    whenListen(sessionCubit, const Stream<SessionState>.empty());
    getIt.registerFactory<ProfileCubit>(() => profileCubit);
  });

  tearDown(() async {
    await GetIt.I.reset();
  });

  testWidgets('settings route renders account, privacy, and logout sections', (
    tester,
  ) async {
    final router = AppRouter(sessionCubit: sessionCubit).router;
    router.go(Routes.settings);

    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.dark(), routerConfig: router),
    );
    expect(find.text('Ajustes'), findsOneWidget);
    expect(find.text('CUENTA'), findsOneWidget);
    expect(find.text('PRIVACIDAD'), findsOneWidget);
    await tester.fling(
      find.byType(SingleChildScrollView),
      const Offset(0, -1200),
      1000,
    );
    await tester.pumpAndSettle();

    expect(find.text('Cerrar sesión'), findsOneWidget);
  });

  testWidgets('public route renders self-preview without fabricated username', (
    tester,
  ) async {
    final router = AppRouter(sessionCubit: sessionCubit).router;
    router.go(Routes.publicProfile);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    expect(find.text('Vista pública'), findsOneWidget);
    expect(find.text('Test User'), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-avatar-image')), findsOneWidget);
    expect(find.textContaining('@testuser'), findsNothing);
    expect(find.text('Sin datos'), findsOneWidget);
  });

  testWidgets(
    'public route truncates long name and location with ellipsis instead of wrapping',
    (tester) async {
      const longName = 'Jose Alejandro De La Cruz Fernandez Gonzalez Lopez';
      const longLocationLabel =
          'Barrio Residencial Muy Largo, Ciudad de Buenos Aires, Argentina';
      final loadedWithLongLabels = ProfileLoaded(
        me: const UserMeDto(
          id: 'me-id',
          email: 'me@test.com',
          name: longName,
          subscriptionType: 'FREE',
        ),
        stats: _loaded.stats,
        ratings: _loaded.ratings,
        history: _loaded.history,
        playerProfile: _loaded.playerProfile,
        onboardingStatus: _loaded.onboardingStatus,
        sportProfiles: _loaded.sportProfiles,
        location: const UserLocationDto(
          label: longLocationLabel,
          latitude: 0,
          longitude: 0,
          radiusKm: 5,
        ),
        availability: _loaded.availability,
        sports: _loaded.sports,
      );
      when(() => profileCubit.state).thenReturn(loadedWithLongLabels);
      whenListen(
        profileCubit,
        Stream.value(loadedWithLongLabels),
        initialState: loadedWithLongLabels,
      );
      final router = AppRouter(sessionCubit: sessionCubit).router;
      router.go(Routes.publicProfile);

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      final nameText = tester.widget<Text>(find.text(longName));
      expect(nameText.maxLines, 1);
      expect(nameText.overflow, TextOverflow.ellipsis);

      final locationText = tester.widget<Text>(find.text(longLocationLabel));
      expect(locationText.maxLines, 1);
      expect(locationText.overflow, TextOverflow.ellipsis);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('public route falls back to initials when avatarUrl is absent', (
    tester,
  ) async {
    final loadedWithoutAvatar = ProfileLoaded(
      me: _me,
      stats: _loaded.stats,
      ratings: _loaded.ratings,
      history: _loaded.history,
      playerProfile: const PlayerProfileDto(dominantHand: 'RIGHT'),
      onboardingStatus: _loaded.onboardingStatus,
      sportProfiles: _loaded.sportProfiles,
      location: _loaded.location,
      availability: _loaded.availability,
      sports: _loaded.sports,
    );
    when(() => profileCubit.state).thenReturn(loadedWithoutAvatar);
    whenListen(
      profileCubit,
      Stream.value(loadedWithoutAvatar),
      initialState: loadedWithoutAvatar,
    );
    final router = AppRouter(sessionCubit: sessionCubit).router;
    router.go(Routes.publicProfile);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('profile-avatar-image')), findsNothing);
    expect(find.text('TU'), findsOneWidget);
  });

  testWidgets(
    'settings pide confirmación antes de cerrar sesión y oculta chevrons en filas sin acción',
    (tester) async {
      when(() => sessionCubit.logout()).thenAnswer((_) async {});
      getIt.registerSingleton<SessionCubit>(sessionCubit);

      final router = AppRouter(sessionCubit: sessionCubit).router;
      router.go(Routes.settings);

      await tester.pumpWidget(
        MaterialApp.router(theme: AppTheme.dark(), routerConfig: router),
      );
      await tester.pumpAndSettle();

      // Solo las 2 filas activas ('Editar perfil' y 'Notificaciones') muestran chevron derecho.
      expect(find.byIcon(AppIcons.chevronRight), findsNWidgets(2));

      await tester.fling(
        find.byType(SingleChildScrollView),
        const Offset(0, -1200),
        1000,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();

      expect(
        find.text('¿Seguro que quieres cerrar tu sesión?'),
        findsOneWidget,
      );
      verifyNever(() => sessionCubit.logout());

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      verifyNever(() => sessionCubit.logout());
    },
  );

  testWidgets('public profile error state muestra AppBar y SafeArea', (
    tester,
  ) async {
    const failure = ProfileFailure(message: 'Error de red');
    when(() => profileCubit.state).thenReturn(failure);
    whenListen(
      profileCubit,
      Stream<ProfileState>.value(failure),
      initialState: failure,
    );

    final router = AppRouter(sessionCubit: sessionCubit).router;
    router.go(Routes.publicProfile);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    expect(find.byType(AppBar), findsOneWidget);
    expect(find.byType(SafeArea), findsWidgets);
    expect(find.text('Error de red'), findsOneWidget);
  });
}
