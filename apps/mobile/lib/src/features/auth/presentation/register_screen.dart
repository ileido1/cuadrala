import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_icons.dart';
import '../../../router/routes.dart';
import '../../../shared/widgets/primary_button.dart';
import '../data/models/register_request.dart';
import 'cubit/register_cubit.dart';
import 'cubit/register_state.dart';
import 'cubit/session_cubit.dart';
import 'cubit/session_state.dart';
import 'widgets/auth_header.dart';
import 'widgets/auth_tabs.dart';
import 'widgets/password_strength_indicator.dart';

final class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _showLocalErrors = false;
  String? _emailError;
  String? _passwordError;
  String? _confirmError;

  @override
  void initState() {
    super.initState();
    _emailController.addListener(_validateEmail);
    _passwordController.addListener(_onPasswordChanged);
    _confirmController.addListener(_validateConfirm);
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _onPasswordChanged() {
    setState(() {});
    _validatePassword();
    if (_confirmController.text.isNotEmpty) _validateConfirm();
  }

  void _validateEmail() {
    if (!_showLocalErrors) return;
    final email = _emailController.text.trim();
    setState(() => _emailError = _emailValidationError(email));
  }

  void _validatePassword() {
    if (!_showLocalErrors) return;
    setState(
      () => _passwordError = _passwordValidationError(_passwordController.text),
    );
  }

  void _validateConfirm() {
    final pw = _passwordController.text;
    final cf = _confirmController.text;
    // La confirmación de contraseña se valida en vivo (sin esperar a
    // _showLocalErrors): el usuario necesita saber de inmediato si
    // escribió mal la repetición, no solo tras un primer submit fallido.
    setState(() {
      _confirmError = cf.isEmpty
          ? 'Confirmá tu contraseña'
          : cf == pw
          ? null
          : 'Las contraseñas no coinciden';
    });
  }

  static String? _emailValidationError(String email) {
    if (email.isEmpty) return 'Ingresá tu correo electrónico';
    final valid = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email);
    return valid ? null : 'Ingresá un correo electrónico válido';
  }

  static String? _passwordValidationError(String password) {
    if (password.isEmpty) return 'Ingresá una contraseña';
    if (password.length < 8) return 'Usá al menos 8 caracteres';
    return null;
  }

  String _nameFromEmail(String email) {
    final user = email.split('@').first.replaceAll(RegExp(r'[._]'), ' ').trim();
    if (user.isEmpty) return 'Jugador';
    return user
        .split(' ')
        .where((p) => p.isNotEmpty)
        .map((p) => p[0].toUpperCase() + p.substring(1))
        .join(' ');
  }

  void _submit() {
    // Evitar doble envío si ya hay un registro en curso (por ejemplo desde el teclado).
    if (context.read<RegisterCubit>().state is RegisterLoading) return;
    final email = _emailController.text.trim();
    final pw = _passwordController.text;
    final cf = _confirmController.text;
    final emailError = _emailValidationError(email);
    final passwordError = _passwordValidationError(pw);
    final confirmError = cf.isEmpty
        ? 'Confirmá tu contraseña'
        : cf == pw
        ? null
        : 'Las contraseñas no coinciden';
    setState(() {
      _showLocalErrors = true;
      _emailError = emailError;
      _passwordError = passwordError;
      _confirmError = confirmError;
    });
    if (emailError != null || passwordError != null || confirmError != null) {
      return;
    }
    context.read<RegisterCubit>().submit(
      RegisterRequest(email: email, password: pw, name: _nameFromEmail(email)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('register.screen'),
      body: BlocConsumer<RegisterCubit, RegisterState>(
        listener: (context, state) async {
          if (state is RegisterSuccess) {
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
          if (state is RegisterFailure) {
            final messenger = ScaffoldMessenger.of(context);
            messenger.hideCurrentSnackBar();
            messenger.showSnackBar(
              SnackBar(
                content: Text(state.message),
                backgroundColor: Theme.of(context).colorScheme.error,
              ),
            );
          }
        },
        builder: (context, state) {
          final isLoading = state is RegisterLoading;
          final fieldErrors = state is RegisterFailure
              ? state.fieldErrors
              : null;
          final scheme = Theme.of(context).colorScheme;

          Widget content() => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AuthHeader(
                title: 'Crea tu cuenta',
                subtitle: 'Usarás este correo para ingresar.',
              ),
              const SizedBox(height: 18),
              AuthTabs(
                selectedIndex: 1,
                isDisabled: isLoading,
                onTabChanged: (i) {
                  if (i == 0) context.go(Routes.login);
                },
              ),
              const SizedBox(height: 18),
              TextField(
                key: const Key('register.email'),
                controller: _emailController,
                enabled: !isLoading,
                // En Flutter Web, type="email" lanza InvalidStateError en setSelectionRange (CUADRALA-MOBILE-Q).
                keyboardType: kIsWeb
                    ? TextInputType.text
                    : TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autocorrect: false,
                inputFormatters: [LengthLimitingTextInputFormatter(254)],
                decoration: InputDecoration(
                  labelText: 'Correo electrónico',
                  hintText: 'tu@email.com',
                  prefixIcon: const Icon(AppIcons.mail),
                  errorText: _emailError ?? fieldErrors?.email,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                key: const Key('register.password'),
                controller: _passwordController,
                enabled: !isLoading,
                obscureText: _obscurePassword,
                textInputAction: TextInputAction.next,
                inputFormatters: [LengthLimitingTextInputFormatter(128)],
                decoration: InputDecoration(
                  labelText: 'Contraseña',
                  prefixIcon: const Icon(AppIcons.lock),
                  suffixIcon: IconButton(
                    tooltip: _obscurePassword
                        ? 'Mostrar contraseña'
                        : 'Ocultar contraseña',
                    onPressed: isLoading
                        ? null
                        : () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                    icon: Icon(
                      _obscurePassword ? AppIcons.eyeOn : AppIcons.eyeOff,
                    ),
                  ),
                  errorText: _passwordError ?? fieldErrors?.password,
                ),
              ),
              PasswordStrengthIndicator(password: _passwordController.text),
              const SizedBox(height: 14),
              TextField(
                key: const Key('register.confirm_password'),
                controller: _confirmController,
                enabled: !isLoading,
                obscureText: _obscureConfirm,
                textInputAction: TextInputAction.done,
                inputFormatters: [LengthLimitingTextInputFormatter(128)],
                decoration: InputDecoration(
                  labelText: 'Confirmar contraseña',
                  prefixIcon: const Icon(AppIcons.lock),
                  suffixIcon: IconButton(
                    tooltip: _obscureConfirm
                        ? 'Mostrar contraseña'
                        : 'Ocultar contraseña',
                    onPressed: isLoading
                        ? null
                        : () => setState(
                            () => _obscureConfirm = !_obscureConfirm,
                          ),
                    icon: Icon(
                      _obscureConfirm ? AppIcons.eyeOn : AppIcons.eyeOff,
                    ),
                  ),
                  errorText: _confirmError,
                ),
                onSubmitted: isLoading ? null : (_) => _submit(),
              ),
              const SizedBox(height: 24),
              PrimaryButton(
                label: 'Continuar',
                icon: AppIcons.arrowForward,
                height: 52,
                isLoading: isLoading,
                onPressed: isLoading ? null : _submit,
              ),
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '¿Ya tienes cuenta? ',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                  InkWell(
                    onTap: isLoading ? null : () => context.go(Routes.login),
                    child: Text(
                      'Inicia sesión',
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
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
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
