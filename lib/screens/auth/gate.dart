import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../bloc/auth/auth_bloc.dart';
import '../../bloc/auth/auth_event.dart';
import '../../bloc/auth/auth_state.dart';
import '../../services/remembered_login_service.dart';
import '../home.dart';
import 'auth_page.dart';

/// Gate widget that handles authentication flow using AuthBloc.
class Gate extends StatelessWidget {
  const Gate({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => AuthBloc()..add(AuthCheckConfigured()),
      child: const _GateView(),
    );
  }
}

class _GateView extends StatefulWidget {
  const _GateView();

  @override
  State<_GateView> createState() => _GateViewState();
}

class _GateViewState extends State<_GateView> {
  bool signedIn = false;
  bool checkingRememberedLogin = false;
  bool rememberedLoginChecked = false;
  bool? accountConfigured;

  @override
  Widget build(BuildContext context) {
    return BlocListener<AuthBloc, AuthState>(
      listener: (context, state) {
        if (state is AuthConfigStatus) {
          accountConfigured = state.isConfigured;
        }
        if (state is AuthConfigStatus && !rememberedLoginChecked) {
          rememberedLoginChecked = true;
          if (state.isConfigured) {
            setState(() => checkingRememberedLogin = true);
            unawaited(_restoreRememberedSession(context));
          }
          return;
        }
        if (state is AuthUnauthenticated) {
          setState(() => signedIn = false);
          unawaited(_clearRememberedLogin(context));
        }
      },
      child: BlocBuilder<AuthBloc, AuthState>(
        builder: (context, state) {
          if (checkingRememberedLogin) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }

          // Keep the login form mounted while a manual sign-in is in progress.
          if (state is AuthLoading) {
            if (accountConfigured != null && !checkingRememberedLogin) {
              return AuthPage(
                firstRun: !accountConfigured!,
                onSuccess: () => setState(() => signedIn = true),
              );
            }
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }

          if (signedIn) {
            return const HomeScreen();
          }

          // Check configuration result
          if (state is AuthConfigStatus) {
            if (state.isConfigured) {
              // Already have an account, show sign-in
              return AuthPage(
                firstRun: false,
                onSuccess: () => setState(() => signedIn = true),
              );
            } else {
              // First run, show setup
              return AuthPage(
                firstRun: true,
                onSuccess: () => setState(() => signedIn = true),
              );
            }
          }

          // Error state - show sign-in page with error
          if (state is AuthError) {
            return AuthPage(
              firstRun: false,
              onSuccess: () => setState(() => signedIn = true),
            );
          }

          // Default: show sign-in
          return AuthPage(
            firstRun: false,
            onSuccess: () => setState(() => signedIn = true),
          );
        },
      ),
    );
  }

  Future<void> _restoreRememberedSession(BuildContext context) async {
    try {
      final remembered = await RememberedLoginService.isRemembered();
      if (!mounted || !context.mounted) return;
      setState(() {
        checkingRememberedLogin = false;
        signedIn = remembered;
      });
    } catch (error) {
      if (!mounted || !context.mounted) return;
      setState(() => checkingRememberedLogin = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Could not access saved sign-in. Please sign in manually. $error',
          ),
        ),
      );
    }
  }

  Future<void> _clearRememberedLogin(BuildContext context) async {
    try {
      await RememberedLoginService.clear();
    } catch (error) {
      if (!mounted || !context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not clear saved sign-in: $error')),
      );
    }
  }
}
