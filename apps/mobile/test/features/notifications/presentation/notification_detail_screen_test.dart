import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cuadrala_mobile/src/core/theme/app_theme.dart';
import 'package:cuadrala_mobile/src/features/notifications/presentation/notification_detail_screen.dart';

void main() {
  testWidgets(
    'muestra vista legible sin texto de depuración y CTA para volver',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: const NotificationDetailScreen(notificationId: 'notif-123'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AppBar), findsOneWidget);
      expect(find.text('Notif: notif-123'), findsNothing);
      expect(find.text('Aviso informativo'), findsOneWidget);
      expect(find.text('Volver a notificaciones'), findsOneWidget);
    },
  );
}
