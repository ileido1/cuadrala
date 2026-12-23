import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:cuadrala_mobile/src/core/theme/app_theme.dart';
import 'package:cuadrala_mobile/src/features/auth/data/models/register_request.dart';
import 'package:cuadrala_mobile/src/features/auth/presentation/cubit/register_cubit.dart';
import 'package:cuadrala_mobile/src/features/auth/presentation/cubit/register_state.dart';
import 'package:cuadrala_mobile/src/features/auth/presentation/register_screen.dart';

class _MockRegisterCubit extends MockCubit<RegisterState>
    implements RegisterCubit {}

void main() {
  late RegisterCubit registerCubit;

  setUpAll(() {
    registerFallbackValue(
      const RegisterRequest(
        email: 'fallback@cuadrala.app',
        password: '12345678',
        name: 'Fallback',
      ),
    );
  });

  setUp(() {
    registerCubit = _MockRegisterCubit();
    whenListen(
      registerCubit,
      Stream<RegisterState>.value(const RegisterState.idle()),
      initialState: const RegisterState.idle(),
    );
  });

  Widget wrap() {
    return MaterialApp(
      theme: AppTheme.light(),
      home: BlocProvider<RegisterCubit>.value(
        value: registerCubit,
        child: const RegisterScreen(),
      ),
    );
  }

  testWidgets('blocks invalid email, short password and empty confirmation', (
    tester,
  ) async {
    when(() => registerCubit.submit(any())).thenAnswer((_) async {});

    await tester.pumpWidget(wrap());
    await tester.tap(find.text('Continuar'));
    await tester.pump();

    expect(find.text('Ingresá tu correo electrónico'), findsOneWidget);
    expect(find.text('Ingresá una contraseña'), findsOneWidget);
    expect(find.text('Confirmá tu contraseña'), findsOneWidget);
    verifyNever(() => registerCubit.submit(any()));
  });

  testWidgets('submits only when the registration fields are valid', (
    tester,
  ) async {
    when(() => registerCubit.submit(any())).thenAnswer((_) async {});

    await tester.pumpWidget(wrap());
    await tester.enterText(
      find.byKey(const Key('register.email')),
      'jugador@cuadrala.app',
    );
    await tester.enterText(
      find.byKey(const Key('register.password')),
      '12345678',
    );
    await tester.enterText(
      find.byKey(const Key('register.confirm_password')),
      '12345678',
    );
    await tester.tap(find.text('Continuar'));
    await tester.pump();

    verify(
      () => registerCubit.submit(
        const RegisterRequest(
          email: 'jugador@cuadrala.app',
          password: '12345678',
          name: 'Jugador',
        ),
      ),
    ).called(1);
  });

  testWidgets(
    'muestra el error de confirmación en vivo mientras se escribe, sin tocar submit',
    (tester) async {
      await tester.pumpWidget(wrap());

      await tester.enterText(
        find.byKey(const Key('register.password')),
        '12345678',
      );
      await tester.enterText(
        find.byKey(const Key('register.confirm_password')),
        '1234',
      );
      await tester.pump();

      expect(find.text('Las contraseñas no coinciden'), findsOneWidget);
      verifyNever(() => registerCubit.submit(any()));
    },
  );

  testWidgets(
    'los botones de mostrar/ocultar contraseña tienen tooltip accesible',
    (tester) async {
      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();

      final passwordToggleFinder = find.descendant(
        of: find.byKey(const Key('register.password')),
        matching: find.byType(IconButton),
      );
      final confirmToggleFinder = find.descendant(
        of: find.byKey(const Key('register.confirm_password')),
        matching: find.byType(IconButton),
      );
      expect(passwordToggleFinder, findsOneWidget);
      expect(confirmToggleFinder, findsOneWidget);

      expect(
        tester.widget<IconButton>(passwordToggleFinder).tooltip,
        'Mostrar contraseña',
      );
      expect(
        tester.widget<IconButton>(confirmToggleFinder).tooltip,
        'Mostrar contraseña',
      );

      await tester.tap(passwordToggleFinder);
      await tester.pump();

      expect(
        tester.widget<IconButton>(passwordToggleFinder).tooltip,
        'Ocultar contraseña',
      );
    },
  );

  testWidgets(
    'deshabilita los campos durante RegisterLoading y bloquea doble envío desde teclado',
    (tester) async {
      when(() => registerCubit.submit(any())).thenAnswer((_) async {});
      whenListen(
        registerCubit,
        Stream<RegisterState>.value(const RegisterState.loading()),
        initialState: const RegisterState.loading(),
      );

      await tester.pumpWidget(wrap());
      await tester.pump();

      final emailField = tester.widget<TextField>(
        find.byKey(const Key('register.email')),
      );
      final passwordField = tester.widget<TextField>(
        find.byKey(const Key('register.password')),
      );
      final confirmField = tester.widget<TextField>(
        find.byKey(const Key('register.confirm_password')),
      );

      expect(emailField.enabled, isFalse);
      expect(passwordField.enabled, isFalse);
      expect(confirmField.enabled, isFalse);
      expect(confirmField.onSubmitted, isNull);
      verifyNever(() => registerCubit.submit(any()));
    },
  );
}
