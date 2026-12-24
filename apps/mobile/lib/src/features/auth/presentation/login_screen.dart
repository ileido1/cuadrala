import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
// Apple login sigue comentado a pedido: se lanza después de Google.
// import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../data/models/login_request.dart';
import '../data/models/social_login_request.dart';
import '../data/auth_repository.dart';
import 'cubit/login_cubit.dart';
import 'cubit/login_state.dart';
import 'cubit/session_cubit.dart';
import 'cubit/session_state.dart';
import 'google_sign_in_init.dart';
import 'widgets/auth_header.dart';
import 'widgets/auth_tabs.dart';
import 'widgets/google_g_logo.dart';
import 'widgets/google_web_signin_button.dart';
import 'widgets/social_button.dart';
import '../../../core/di/service_locator.dart';
import '../../../core/failures/app_failure.dart';
import '../../../core/env/app_env.dart';
import '../../../core/theme/app_icons.dart';
import '../../../router/routes.dart';
import '../../../shared/widgets/primary_button.dart';

final class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _socialLoading = false;
  bool _showLocalErrors = false;
  String? _emailError;
  String? _passwordError;
  StreamSubscription<GoogleSignInAuthenticationEvent>? _googleAuthSub;

  @override
  void initState() {
    super.initState();
    _emailController.addListener(_validateEmail);
    _passwordController.addListener(_validatePassword);
    // Web can't use .authenticate() (see _socialLoginGoogle) — it must
    // listen for sign-in events fired by the rendered GIS button instead.
    if (kIsWeb) {
      _ensureGoogleInitialized().then((_) {
        if (!mounted) return;
        // Rastro en Sentry del login web con Google: en iOS el popup
        // termina pero la app no reacciona, y sin esto no se sabe en qué
        // paso se pierde. Sin email ni tokens.
        Sentry.logger.info('Google web: listener registrado');
        _googleAuthSub = GoogleSignIn.instance.authenticationEvents.listen(
          (event) {
            if (event is GoogleSignInAuthenticationEventSignIn) {
              debugPrint('[Google Auth] Web button sign-in event received');
              Sentry.logger.info('Google web: evento de sign-in recibido');
              _completeGoogleSignIn(event.user);
            }
          },
          onError: (Object e) {
            debugPrint('[Google Auth] ❌ Web auth stream error: $e');
            _showGoogleError(e);
          },
        );
      });
    }
  }

  Future<void> _ensureGoogleInitialized() {
    final env = getIt<AppEnv>();
    return ensureGoogleSignInInitialized(
      () => GoogleSignIn.instance.initialize(
        // En iOS `clientId` debe ser el OAuth Client ID de iOS (o GIDClientID en Info.plist), no el Web Client ID.
        clientId: kIsWeb ? env.googleWebClientId : env.googleIosClientId,
        serverClientId: env.googleWebClientId,
      ),
    );
  }

  @override
  void dispose() {
    _googleAuthSub?.cancel();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  /// Mobile-only flow: web's `.authenticate()` throws `UnimplementedError`
  /// (Google requires the rendered GIS button there — see initState/build).
  Future<void> _socialLoginGoogle() async {
    debugPrint('[Google Auth] 1. Starting Google login flow...');
    setState(() => _socialLoading = true);
    try {
      debugPrint('[Google Auth] 2. Initializing GoogleSignIn...');
      await _ensureGoogleInitialized();

      debugPrint('[Google Auth] 3. Showing Google auth dialog...');
      final account = await GoogleSignIn.instance.authenticate(
        scopeHint: const ['email', 'profile'],
      );

      await _completeGoogleSignIn(account);
    } catch (e) {
      _showGoogleError(e);
      if (mounted) setState(() => _socialLoading = false);
    }
  }

  /// Shared by both flows: mobile's `.authenticate()` result and web's
  /// `authenticationEvents` sign-in event carry the same account type.
  Future<void> _completeGoogleSignIn(GoogleSignInAccount account) async {
    if (mounted) setState(() => _socialLoading = true);
    try {
      debugPrint('[Google Auth] 4. Got Google account: ${account.email}');
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw Exception('No se pudo obtener idToken de Google.');
      }
      debugPrint('[Google Auth] 5. Got idToken (${idToken.length} chars)');

      debugPrint('[Google Auth] 6. Sending to backend /auth/social...');
      await getIt<AuthRepository>().socialLogin(
        SocialLoginRequest(
          provider: 'google',
          idToken: idToken,
          name: account.displayName,
        ),
      );
      debugPrint('[Google Auth] 7. Backend response OK');
      Sentry.logger.info('Google: backend /auth/social OK');

      //? Sin `if (!mounted) return`: si la pantalla se desmontó, el backend
      //? ya aceptó el login y los tokens están guardados; cortar acá dejaba
      //? al usuario logueado a medias hasta recargar.
      debugPrint('[Google Auth] 8. Marking session as authenticated...');
      // No manual navigation here: GoRouter's redirect already reacts to
      // SessionCubit's stream (refreshListenable in app_router.dart) and
      // routes to onboarding or home on its own. Navigating manually too
      // raced with the router's own redirects for new users (two GoRouter
      // navigations firing almost simultaneously) and crashed.
      await getIt<SessionCubit>().markAuthenticated();
      debugPrint(
        '[Google Auth] 9. Session authenticated — router will redirect',
      );
    } catch (e) {
      _showGoogleError(e);
    } finally {
      if (mounted) setState(() => _socialLoading = false);
    }
  }

  /// Extracts a readable message from [e].
  ///
  /// `GoogleSignInException.details` can hold a raw JS interop object whose
  /// default `toString()` is meaningless once minified in a release build
  /// (e.g. "minified:bt") -- `code`/`description` stay readable, so those
  /// are used instead of interpolating the exception as a whole.
  String _describeGoogleError(Object e) {
    //? El mapper convierte todo 401 en "Sesión expirada", que acá no aplica:
    //? en /auth/social un 401 significa que el backend no aceptó la cuenta.
    if (e is AppFailure) {
      return e.code == 'AUTH_UNAUTHORIZED'
          ? 'No pudimos validar tu cuenta de Google. Inténtalo de nuevo.'
          : e.message;
    }
    if (e is GoogleSignInException) {
      final desc = e.description;
      return 'GoogleSignInException: ${e.code}'
          '${desc != null && desc.isNotEmpty ? ' — $desc' : ''}';
    }
    return e.toString();
  }

  void _showGoogleError(Object e) {
    final message = _describeGoogleError(e);
    debugPrint('[Google Auth] ❌ ERROR: $message (raw: $e)');
    Sentry.logger.warn(
      'Google: login falló',
      attributes: {
        'cuadrala.auth.google_error': SentryAttribute.string(
          e is GoogleSignInException ? e.code.name : e.runtimeType.toString(),
        ),
      },
    );
    debugPrintStack(label: '[Google Auth] Stack trace:');
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '❌ Error en Google Login',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(message, style: const TextStyle(fontSize: 12)),
          ],
        ),
        duration: const Duration(seconds: 10),
        backgroundColor: Colors.red.shade700,
      ),
    );
  }
  //
  // Future<void> _socialLoginApple() async {
  //   setState(() => _socialLoading = true);
  //   try {
  //     final credential = await SignInWithApple.getAppleIDCredential(
  //       scopes: const [
  //         AppleIDAuthorizationScopes.email,
  //         AppleIDAuthorizationScopes.fullName,
  //       ],
  //     );
  //     final idToken = credential.identityToken;
  //     if (idToken == null || idToken.isEmpty) {
  //       throw Exception('No se pudo obtener identityToken de Apple.');
  //     }
  //     final fullName = [credential.givenName, credential.familyName]
  //         .whereType<String>()
  //         .where((p) => p.trim().isNotEmpty)
  //         .join(' ');
  //     await getIt<AuthRepository>().socialLogin(
  //       SocialLoginRequest(
  //         provider: 'apple',
  //         idToken: idToken,
  //         name: fullName.isEmpty ? null : fullName,
  //       ),
  //     );
  //     if (!mounted) return;
  //     await context.read<SessionCubit>().markAuthenticated();
  //     if (!mounted) return;
  //     final session = context.read<SessionCubit>().state;
  //     if (session is SessionAuthenticated && session.onboardingComplete == false) {
  //       context.go(Routes.onboarding);
  //     } else {
  //       context.go(Routes.home);
  //     }
  //   } catch (_) {
  //     if (!mounted) return;
  //     ScaffoldMessenger.of(context).showSnackBar(
  //       const SnackBar(content: Text('No se pudo iniciar con Apple.')),
  //     );
  //   } finally {
  //     if (mounted) setState(() => _socialLoading = false);
  //   }
  // }

  void _validateEmail() {
    if (!_showLocalErrors) return;
    setState(
      () => _emailError = _emailValidationError(_emailController.text.trim()),
    );
  }

  void _validatePassword() {
    if (!_showLocalErrors) return;
    setState(
      () => _passwordError = _passwordValidationError(_passwordController.text),
    );
  }

  static String? _emailValidationError(String email) {
    if (email.isEmpty) return 'Ingresa tu correo electrónico';
    final valid = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email);
    return valid ? null : 'Ingresa un correo electrónico válido';
  }

  static String? _passwordValidationError(String password) {
    if (password.isEmpty) return 'Ingresa tu contraseña';
    return null;
  }

  void _submit() {
    // Evitar doble envío mientras una solicitud ya está en curso.
    if (_socialLoading || context.read<LoginCubit>().state is LoginLoading) {
      return;
    }
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final emailError = _emailValidationError(email);
    final passwordError = _passwordValidationError(password);
    setState(() {
      _showLocalErrors = true;
      _emailError = emailError;
      _passwordError = passwordError;
    });
    if (emailError != null || passwordError != null) return;
    context.read<LoginCubit>().submit(
      LoginRequest(email: email, password: password),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('login.screen'),
      body: BlocConsumer<LoginCubit, LoginState>(
        listener: (context, state) async {
          if (state is LoginSuccess) {
            await context.read<SessionCubit>().markAuthenticated();
            if (!context.mounted) return;
            final session = context.read<SessionCubit>().state;
            if (session is SessionAuthenticated &&
                session.onboardingComplete == false) {
              context.go(Routes.onboarding);
            } else {
              context.go(Routes.home);
            }
          }
        },
        builder: (context, state) {
          final isLoading = state is LoginLoading;
          final isBusy = isLoading || _socialLoading;
          final errorMessage = state is LoginFailure ? state.message : null;
          final scheme = Theme.of(context).colorScheme;

          Widget content() => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AuthHeader(
                title: 'Bienvenido de vuelta',
                subtitle: 'Inicia sesión para seguir cuadrando partidas.',
              ),
              const SizedBox(height: 22),
              AuthTabs(
                selectedIndex: 0,
                isDisabled: isBusy,
                onTabChanged: (i) {
                  if (i == 1) context.go(Routes.register);
                },
              ),
              const SizedBox(height: 18),
              // Apple sigue comentado a pedido: se lanza después de Google.
              // Web: GoogleSignIn.authenticate() no está soportado, Google
              // exige su botón GIS renderizado (el sign-in llega por
              // authenticationEvents, suscrito en initState).
              if (kIsWeb)
                Center(
                  key: const Key('login.social_google_web'),
                  child: googleWebSignInButton(),
                )
              else
                SocialButton(
                  key: const Key('login.social_google'),
                  icon: const GoogleGLogo(size: 19),
                  label: 'Continuar con Google',
                  background: scheme.surface,
                  foreground: scheme.onSurface,
                  border: scheme.outlineVariant,
                  onPressed: isBusy ? null : _socialLoginGoogle,
                ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Divider(color: scheme.outlineVariant, thickness: 1),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      'o continuar con email',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Divider(color: scheme.outlineVariant, thickness: 1),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              TextField(
                key: const Key('login.email'),
                controller: _emailController,
                enabled: !isBusy,
                // En Flutter Web, type="email" lanza InvalidStateError en setSelectionRange (CUADRALA-MOBILE-Q).
                keyboardType: kIsWeb
                    ? TextInputType.text
                    : TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autocorrect: false,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
                decoration: InputDecoration(
                  labelText: 'Correo electrónico',
                  hintText: 'tu@email.com',
                  prefixIcon: const Icon(AppIcons.mail),
                  errorText: _emailError,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                key: const Key('login.password'),
                controller: _passwordController,
                enabled: !isBusy,
                obscureText: _obscurePassword,
                textInputAction: TextInputAction.done,
                onSubmitted: isBusy ? null : (_) => _submit(),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
                decoration: InputDecoration(
                  labelText: 'Contraseña',
                  prefixIcon: const Icon(AppIcons.lock),
                  errorText: _passwordError,
                  suffixIcon: IconButton(
                    tooltip: _obscurePassword
                        ? 'Mostrar contraseña'
                        : 'Ocultar contraseña',
                    onPressed: isBusy
                        ? null
                        : () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                    icon: Icon(
                      _obscurePassword ? AppIcons.eyeOn : AppIcons.eyeOff,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: Size.zero,
                    padding: EdgeInsets.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: isBusy
                      ? null
                      : () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Próximamente'),
                              duration: Duration(seconds: 3),
                            ),
                          );
                        },
                  child: Text(
                    '¿Olvidaste tu contraseña?',
                    style: TextStyle(
                      color: scheme.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              if (errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: scheme.error.withValues(alpha: 0.10),
                    border: Border.all(
                      color: scheme.error.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(AppIcons.warning, color: scheme.error, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          errorMessage,
                          style: TextStyle(
                            color: scheme.onErrorContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ] else
                const SizedBox(height: 20),
              PrimaryButton(
                key: const Key('login.submit'),
                label: 'Iniciar sesión',
                height: 52,
                isLoading: isLoading,
                onPressed: isBusy ? null : _submit,
              ),
              const SizedBox(height: 18),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '¿No tienes cuenta? ',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                  InkWell(
                    key: const Key('login.go_register'),
                    onTap: isBusy ? null : () => context.go(Routes.register),
                    child: Text(
                      'Crear cuenta',
                      style: TextStyle(
                        color: scheme.primary,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          );

          return SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 64, 24, 40),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: content(),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
