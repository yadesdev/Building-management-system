import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../bloc/auth/auth_bloc.dart';
import '../../bloc/auth/auth_event.dart';
import '../../bloc/auth/auth_state.dart';
import '../../localization/app_localizations.dart';
import '../../utils/constants.dart';
import '../../services/building_profile_service.dart';
import '../../services/remembered_login_service.dart';

class AuthPage extends StatefulWidget {
  final bool firstRun;
  final VoidCallback onSuccess;

  const AuthPage({super.key, required this.firstRun, required this.onSuccess});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final user = TextEditingController();
  final pass = TextEditingController();
  final confirm = TextEditingController();
  final buildingName = TextEditingController();
  final buildingAddress = TextEditingController();
  final buildingPhone = TextEditingController();
  final buildingManager = TextEditingController();
  bool obscure = true;
  bool rememberLogin = true;
  String? setupError;

  @override
  void dispose() {
    user.dispose();
    pass.dispose();
    confirm.dispose();
    buildingName.dispose();
    buildingAddress.dispose();
    buildingPhone.dispose();
    buildingManager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 760;
          final leftPanel = Container(
            decoration: const BoxDecoration(color: Color(0xff173e35)),
            padding: EdgeInsets.fromLTRB(
              wide ? 56 : 28,
              wide ? 44 : 28,
              wide ? 56 : 28,
              wide ? 40 : 28,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.apartment_rounded,
                      color: Color(0xffb8dfd2),
                      size: 30,
                    ),
                    SizedBox(width: 10),
                    Text(
                      'HAVEN',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        letterSpacing: 3,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                const Text(
                  'A clearer view\nof every space.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 44,
                    height: 1.08,
                    letterSpacing: 0,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 18),
                const SizedBox(
                  width: 420,
                  child: Text(
                    'Offices, tenants, agreements, and payments in one local workspace.',
                    style: TextStyle(
                      color: Color(0xffd2e3de),
                      fontSize: 16,
                      height: 1.5,
                    ),
                  ),
                ),
                const SizedBox(height: 30),
                Container(width: 1, height: 48, color: const Color(0xffb8dfd2)),
                const SizedBox(height: 14),
                const Text(
                  'LOCAL WORKSPACE',
                  style: TextStyle(
                    color: Color(0xffb8dfd2),
                    fontSize: 10,
                    letterSpacing: 1.6,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          );
          final form = SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: Padding(
                  padding: const EdgeInsets.all(36),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.firstRun
                            ? 'Set up your workspace'
                            : context.tr('welcomeBack'),
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          color: Color(0xff153c35),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        widget.firstRun
                            ? 'Create the local administrator account.'
                            : 'Sign in to manage your building.',
                        style: const TextStyle(color: Colors.black54),
                      ),
                      const SizedBox(height: 30),
                      _field(
                        user,
                        context.tr('username'),
                        Icons.person_outline,
                      ),
                      const SizedBox(height: 15),
                      BlocBuilder<AuthBloc, AuthState>(
                        builder: (context, state) {
                          final isLoading = state is AuthLoading;
                          return TextField(
                            controller: pass,
                            obscureText: obscure,
                            decoration: InputDecoration(
                              labelText: context.tr('password'),
                              prefixIcon: const Icon(Icons.lock_outline),
                              suffixIcon: IconButton(
                                onPressed: isLoading
                                    ? null
                                    : () => setState(() => obscure = !obscure),
                                icon: Icon(
                                  obscure
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: rememberLogin,
                        onChanged: (value) =>
                            setState(() => rememberLogin = value ?? false),
                        title: Text(context.tr('rememberLogin')),
                        subtitle: Text(context.tr('autoSignInNextTime')),
                        dense: true,
                      ),
                      if (widget.firstRun) ...[
                        const SizedBox(height: 15),
                        _field(confirm, 'Confirm password', Icons.lock_reset),
                        const SizedBox(height: 15),
                        _field(
                          buildingName,
                          'Building name',
                          Icons.apartment_rounded,
                        ),
                        const SizedBox(height: 15),
                        _field(
                          buildingAddress,
                          'Building address',
                          Icons.location_on_outlined,
                        ),
                        const SizedBox(height: 15),
                        _field(
                          buildingPhone,
                          'Building phone',
                          Icons.phone_outlined,
                        ),
                        const SizedBox(height: 15),
                        _field(
                          buildingManager,
                          'Property manager name',
                          Icons.badge_outlined,
                        ),
                      ],
                      if (setupError != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          setupError!,
                          style: const TextStyle(color: AppColors.errorColor),
                        ),
                      ],
                      BlocBuilder<AuthBloc, AuthState>(
                        builder: (context, state) {
                          if (state is AuthError) {
                            return Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Text(
                                state.message,
                                style: const TextStyle(
                                  color: AppColors.errorColor,
                                ),
                              ),
                            );
                          }

                          return const SizedBox.shrink();
                        },
                      ),
                      const SizedBox(height: 25),
                      BlocBuilder<AuthBloc, AuthState>(
                        builder: (context, state) {
                          final isLoading = state is AuthLoading;
                          return SizedBox(
                            width: double.infinity,
                            height: 50,
                            child: FilledButton(
                              onPressed: isLoading
                                  ? null
                                  : () => _submit(context),
                              child: Text(
                                isLoading
                                    ? 'Please wait…'
                                    : widget.firstRun
                                    ? 'Create workspace'
                                    : context.tr('signIn'),
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Authentication works without an internet connection.',
                        style: TextStyle(color: Colors.black45, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );

          if (!wide) {
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(height: 220, child: leftPanel),
                      form,
                    ],
                  ),
                ),
              ),
            );
          }

          return Row(
            children: [
              Expanded(flex: 11, child: leftPanel),
              Expanded(flex: 9, child: form),
            ],
          );
        },
      ),
    );
  }

  Future<void> _updateRememberedLogin() async {
    try {
      if (rememberLogin) {
        await RememberedLoginService.save(user.text.trim(), pass.text);
      } else {
        await RememberedLoginService.clear();
      }
    } catch (error) {
      if (!mounted || !context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Could not update saved sign-in on this device: $error',
          ),
        ),
      );
    }
  }

  Widget _field(TextEditingController c, String label, IconData icon) =>
      TextField(
        controller: c,
        decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon)),
      );

  Future<void> _submit(BuildContext context) async {
    final username = user.text.trim();
    final password = pass.text;

    if (username.isEmpty || password.length < AppConstants.minPasswordLength) {
      setState(
        () => setupError = widget.firstRun
            ? 'Enter a username and password of at least ${AppConstants.minPasswordLength} characters.'
            : 'Enter your username and password.',
      );
      return;
    }

    if (widget.firstRun) {
      if (confirm.text != password) {
        setState(() => setupError = 'Passwords do not match.');
        return;
      }
      if (buildingName.text.trim().isEmpty) {
        setState(() => setupError = 'Building name is required.');
        return;
      }
      setState(() => setupError = null);
      try {
        await BuildingProfileService.save(
          BuildingProfile(
            name: buildingName.text.trim(),
            address: buildingAddress.text.trim(),
            phone: buildingPhone.text.trim(),
            managerName: buildingManager.text.trim(),
          ),
        );
      } catch (error) {
        if (mounted) {
          setState(
            () => setupError = 'Could not save building profile: $error',
          );
        }
        return;
      }
    } else {
      setState(() => setupError = null);
    }

    if (!mounted) return;
    final authBloc = context.read<AuthBloc>();
    final resultFuture = authBloc.stream.firstWhere(
      (state) =>
          state is AuthCreated ||
          state is AuthAuthenticated ||
          state is AuthError,
    );
    authBloc.add(
      widget.firstRun
          ? AuthCreateAccount(username: username, password: password)
          : AuthSignIn(username: username, password: password),
    );
    final result = await resultFuture;
    if (!mounted) return;
    if (result is AuthCreated || result is AuthAuthenticated) {
      await _updateRememberedLogin();
      if (mounted) widget.onSuccess();
    }
  }
}
