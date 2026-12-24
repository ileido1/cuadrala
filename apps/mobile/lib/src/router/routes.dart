import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

final class Routes {
  static const welcome = '/welcome';
  static const login = '/login';
  static const register = '/register';
  static const onboarding = '/onboarding';
  static const onboardingEdit = '/onboarding?edit=1';
  static const settings = '/perfil/ajustes';
  static const publicProfile = '/perfil/publico';
  static const home = '/home';

  // Shell branch roots (StatefulShellRoute tabs)
  static const partidas = '/partidas';
  static const avisos = '/avisos';
  static const perfil = '/perfil';
  static const torneos = '/torneos';
  static const descubrir = '/descubrir';

  static const quickMatch = '/quick-match';
  static const matches = '/matches';
  static const createMatch = '/matches/create';
  static const discoverMatches = '/matches/discover';
  static String matchResult(String matchId) => '/matches/$matchId/result';
  static String matchChat(String matchId) => '/matches/$matchId/chat';
  static String matchChatReadOnly(String matchId) =>
      '/matches/$matchId/chat/readonly';
  static String matchSuggestions(String matchId) =>
      '/matches/$matchId/suggestions';
  static const tournaments = '/tournaments';

  /// Home del tab de torneos (branch del shell). Usado como fallback del back.
  static const torneosHome = '/torneos';
  static const createTournament = '/tournaments/create';
  static String tournamentChat(String tournamentId) =>
      '/tournaments/$tournamentId/chat';
  static String tournamentChatReadOnly(String tournamentId) =>
      '/tournaments/$tournamentId/chat/readonly';

  /// Pantalla del organizador para generar/listar/revocar links de invitación
  /// (issue #47, REQ-TIL-001/005/006).
  static String tournamentInviteLinks(String tournamentId) =>
      '/tournaments/$tournamentId/invite-links';

  /// Destino del deep link universal `https://<dominio>/invite/:token`
  /// (issue #47, REQ-TIL-011). Fuera del shell a propósito: se abre sin
  /// sesión y sin stack previo, igual que `/availability`.
  static String tournamentInviteLinkRegister(String token) => '/invite/$token';
  static const notifications = '/notifications';
  static const notificationPrefs = '/notifications/prefs';
  static const availability = '/availability';

  /// Fuera del branch `/perfil` a propósito: es un overlay de nivel superior,
  /// como `/availability`, y así no compite con las rutas del shell.
  static const mySports = '/mis-deportes';
  static String venueCreateMatch(String venueId) =>
      '/venues/$venueId/create-match';

  static String venueDetail(String venueId) => '/descubrir/$venueId';

  static String matchDetail(String matchId) => '/matches/$matchId';
  static String tournamentDetail(
    String tournamentId, {
    bool invitation = false,
  }) => '/tournaments/$tournamentId${invitation ? '?invitation=pending' : ''}';
  static String notificationDetail(String notificationId) =>
      '/notifications/$notificationId';

  /// Rutas de partida fuera del shell: tras `go` desde pago no hay stack previo.
  static void popOrGoPartidas(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(partidas);
    }
  }

  /// Fallback seguro cuando se abre una pantalla sin stack previo en GoRouter.
  static void popOrGoHome(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(home);
    }
  }
}
