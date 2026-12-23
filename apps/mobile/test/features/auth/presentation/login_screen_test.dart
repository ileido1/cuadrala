import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:cuadrala_mobile/src/core/theme/app_theme.dart';
import 'package:cuadrala_mobile/src/features/auth/data/models/login_request.dart';
import 'package:cuadrala_mobile/src/features/auth/presentation/cubit/login_cubit.dart';
import 'package:cuadrala_mobile/src/features/auth/presentation/cubit/login_state.dart';
import 'package:cuadrala_mobile/src/features/auth/presentation/login_screen.dart';

class _MockLoginCubit extends MockCubit<LoginState> implements LoginCubit {}

void main() {
  group('LoginScreen', () {
    late LoginCubit loginCubit;

    setUpAll(() {
      registerFallbackValue(
        const LoginRequest(
          email: 'fallback@cuadrala.app',
          password: '12345678',
        ),
      );
    });

    setUp(() {
      loginCubit = _MockLoginCubit();
      whenListen(
        loginCubit,
        Stream<LoginState>.value(const LoginState.idle()),
        initialState: const LoginState.idle(),
      );
    });

    Widget wrap({ThemeMode themeMode = ThemeMode.light}) {
      return MaterialApp(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: themeMode,
        home: BlocProvider<LoginCubit>.value(
          value: loginCubit,
          child: const LoginScreen(),
        ),
      );
    }

    testWidgets('renderiza campos y botón', (tester) async {
      await tester.pumpWidget(wrap());

      expect(find.byKey(const Key('login.screen')), findsOneWidget);
      expect(find.byKey(const Key('login.email')), findsOneWidget);
      expect(find.byKey(const Key('login.password')), findsOneWidget);
      expect(find.byKey(const Key('login.submit')), findsOneWidget);
    });

    testWidgets('al tocar entrar llama submit', (tester) async {
      when(() => loginCubit.submit(any())).thenAnswer((_) async {});

      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('login.email')), 'a@b.com');
      await tester.enterText(
        find.byKey(const Key('login.password')),
        '12345678',
      );
      await tester.ensureVisible(find.byKey(const Key('login.submit')));
      await tester.tap(find.byKey(const Key('login.submit')));
      await tester.pump();

      verify(
        () => loginCubit.submit(
          const LoginRequest(email: 'a@b.com', password: '12345678'),
        ),
      ).called(1);
    });

    testWidgets('muestra error cuando state es failure', (tester) async {
      whenListen(
        loginCubit,
        Stream<LoginState>.fromIterable(const [
          LoginState.idle(),
          LoginState.failure(message: 'Credenciales inválidas'),
        ]),
        initialState: const LoginState.idle(),
      );
      when(
        () => loginCubit.state,
      ).thenReturn(const LoginState.failure(message: 'Credenciales inválidas'));

      await tester.pumpWidget(wrap());
      await tester.pump();

      expect(find.text('Credenciales inválidas'), findsOneWidget);
    });

    testWidgets('muestra el botón de continuar con Google', (tester) async {
      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('login.social_google')), findsOneWidget);
      expect(find.text('Continuar con Google'), findsOneWidget);
      expect(find.text('o continuar con email'), findsOneWidget);

      final google = tester.getTopLeft(
        find.byKey(const Key('login.social_google')),
      );
      final fields = tester.getTopLeft(find.byKey(const Key('login.email')));
      final submit = tester.getTopLeft(find.byKey(const Key('login.submit')));
      expect(google.dy, lessThan(fields.dy));
      expect(fields.dy, lessThan(submit.dy));
    });

    testWidgets('no muestra botón de Apple (feature aún no habilitada)', (
      tester,
    ) async {
      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();

      expect(find.text('Continuar con Apple'), findsNothing);
    });

    testWidgets(
      'el botón de mostrar/ocultar contraseña tiene tooltip accesible',
      (tester) async {
        await tester.pumpWidget(wrap());
        await tester.pumpAndSettle();

        final toggleFinder = find.descendant(
          of: find.byKey(const Key('login.password')),
          matching: find.byType(IconButton),
        );
        expect(toggleFinder, findsOneWidget);

        final toggle = tester.widget<IconButton>(toggleFinder);
        expect(toggle.tooltip, 'Mostrar contraseña');

        await tester.tap(toggleFinder);
        await tester.pump();

        final toggledWidget = tester.widget<IconButton>(toggleFinder);
        expect(toggledWidget.tooltip, 'Ocultar contraseña');
      },
    );

    testWidgets(
      'tocar "¿Olvidaste tu contraseña?" muestra SnackBar con "Próximamente"',
      (tester) async {
        await tester.pumpWidget(wrap());
        await tester.pumpAndSettle();

        final forgotButton = find.ancestor(
          of: find.text('¿Olvidaste tu contraseña?'),
          matching: find.byType(TextButton),
        );
        await tester.ensureVisible(forgotButton);
        await tester.tap(forgotButton);
        await tester.pump();

        expect(find.text('Próximamente'), findsOneWidget);
      },
    );

    testWidgets(
      'valida email y contraseña localmente antes de invocar submit',
      (tester) async {
        when(() => loginCubit.submit(any())).thenAnswer((_) async {});

        await tester.pumpWidget(wrap());
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.byKey(const Key('login.submit')));
        await tester.tap(find.byKey(const Key('login.submit')));
        await tester.pump();

        expect(find.text('Ingresa tu correo electrónico'), findsOneWidget);
        expect(find.text('Ingresa tu contraseña'), findsOneWidget);
        verifyNever(() => loginCubit.submit(any()));

        await tester.enterText(
          find.byKey(const Key('login.email')),
          'correo-invalido',
        );
        await tester.pump();
        expect(find.text('Ingresa un correo electrónico válido'), findsOneWidget);
        verifyNever(() => loginCubit.submit(any()));
      },
    );
  });
}
