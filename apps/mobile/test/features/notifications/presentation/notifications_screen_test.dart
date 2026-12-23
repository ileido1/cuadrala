import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:cuadrala_mobile/src/core/theme/app_theme.dart';
import 'package:cuadrala_mobile/src/features/notifications/data/models/notification_delivery_dto.dart';
import 'package:cuadrala_mobile/src/features/notifications/presentation/cubit/notifications_cubit.dart';
import 'package:cuadrala_mobile/src/features/notifications/presentation/cubit/notifications_state.dart';
import 'package:cuadrala_mobile/src/features/notifications/presentation/notifications_screen.dart';

class _MockNotificationsCubit extends MockCubit<NotificationsState>
    implements NotificationsCubit {}

final _kItem = NotificationDeliveryDto(
  id: 'delivery-1',
  type: NotificationType.matchSlotOpened,
  title: 'Cupo abierto',
  body: 'Se liberó un lugar en la partida.',
  createdAt: DateTime(2026, 1, 1),
  readAt: null,
  deepLink: null,
);

void main() {
  late _MockNotificationsCubit cubit;

  setUp(() {
    cubit = _MockNotificationsCubit();
    when(() => cubit.load(onlyUnread: any(named: 'onlyUnread')))
        .thenAnswer((_) async {});
    when(() => cubit.loadMore()).thenAnswer((_) async {});
  });

  Widget wrap() => MaterialApp(
    theme: AppTheme.light(),
    home: BlocProvider<NotificationsCubit>.value(
      value: cubit,
      child: const NotificationsScreen(),
    ),
  );

  testWidgets('muestra SnackBar cuando falla una mutación', (tester) async {
    final loaded = NotificationsState.initial().copyWith(
      status: NotificationsStatus.loaded,
      items: [_kItem],
    );
    final failedMutation = loaded.copyWith(
      errorMessage: 'No pudimos marcar como leídas. Reintentar.',
    );

    when(() => cubit.state).thenReturn(loaded);
    whenListen(
      cubit,
      Stream<NotificationsState>.fromIterable([loaded, failedMutation]),
      initialState: loaded,
    );

    await tester.pumpWidget(wrap());
    await tester.pump();

    expect(
      find.text('No pudimos marcar como leídas. Reintentar.'),
      findsOneWidget,
    );
  });

  testWidgets('incluye RefreshIndicator y permite cargar más cuando hasMore es true', (
    tester,
  ) async {
    final loadedWithMore = NotificationsState.initial().copyWith(
      status: NotificationsStatus.loaded,
      items: [_kItem],
      hasMore: true,
    );

    when(() => cubit.state).thenReturn(loadedWithMore);
    whenListen(
      cubit,
      Stream<NotificationsState>.value(loadedWithMore),
      initialState: loadedWithMore,
    );

    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    expect(find.byType(RefreshIndicator), findsOneWidget);
    expect(find.text('Cargar más'), findsOneWidget);

    await tester.tap(find.text('Cargar más'));
    await tester.pump();

    verify(() => cubit.loadMore()).called(1);
  });
}
