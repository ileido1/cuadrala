import 'package:go_router/go_router.dart';

import '../features/auth/presentation/cubit/session_state.dart';
import 'routes.dart';

/// Destino pendiente (ej. link de invitación a cola de Partida Rápida) que se
/// conserva mientras un jugador nuevo se registra y completa el onboarding.
String? _pendingPostAuthRoute;

String? _consumePendingPostAuthRoute() {
  final route = _pendingPostAuthRoute;
  _pendingPostAuthRoute = null;
  return route;
}

String? authRedirect(SessionState session, GoRouterState state) {
  return authRedirectForLocation(session, state.uri.toString());
}

String? authRedirectForLocation(SessionState session, String location) {
  final isLoginOrRegister =
      location == Routes.login || location == Routes.register;
  final isWelcome = location == Routes.welcome;
  final isAuthRoute = isLoginOrRegister || isWelcome || location == '/';
  final isOnboardingRoute = location.startsWith(Routes.onboarding);
  final isOnboardingEdit =
      isOnboardingRoute &&
      Uri.tryParse(location)?.queryParameters['edit'] == '1';

  final isProtected = location.startsWith(Routes.home) ||
      location.startsWith(Routes.partidas) ||
      location.startsWith(Routes.avisos) ||
      location.startsWith(Routes.perfil) ||
      location.startsWith(Routes.torneos) ||
      location.startsWith(Routes.matches) ||
      location.startsWith(Routes.tournaments) ||
      location.startsWith(Routes.notifications) ||
      location.startsWith(Routes.quickMatch);

  return switch (session) {
    SessionLoading() => null,
    SessionAuthenticated(onboardingComplete: final complete) => () {
        // Aún no se sabe si el onboarding está completo: no forzamos redirect.
        if (complete == null) {
          return isAuthRoute ? Routes.home : null;
        }
        if (complete == false) {
          // Pendiente: bloquear cualquier ruta protegida y empujar al onboarding.
          if (isOnboardingRoute) return null;
          if (isProtected || isAuthRoute) return Routes.onboarding;
          return null;
        }
        // Onboarding completo: si había un link pendiente de invitación, volver a él
        // incluso cuando Login/Register/Onboarding navegaron explícitamente a `/home`.
        if ((isOnboardingRoute && !isOnboardingEdit) || isAuthRoute) {
          return _consumePendingPostAuthRoute() ?? Routes.home;
        }
        if (location == Routes.home && _pendingPostAuthRoute != null) {
          return _consumePendingPostAuthRoute();
        }
        return null;
      }(),
    SessionUnauthenticated() => () {
        if (location.startsWith('${Routes.quickMatch}?join=1')) {
          _pendingPostAuthRoute = location;
        }
        if (isOnboardingRoute) return Routes.welcome;
        // Si toca una ruta protegida sin sesión, lo mandamos al gateway de bienvenida.
        if (isProtected) return Routes.welcome;
        return null;
      }(),
  };
}
