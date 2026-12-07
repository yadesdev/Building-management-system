import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../bloc/auth/auth_bloc.dart';
import '../../bloc/auth/auth_event.dart';
import '../../bloc/auth/auth_state.dart';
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

  @override
  Widget build(BuildContext context) {
    return BlocListener<AuthBloc, AuthState>(
      listener: (context, state) {
        if (state is AuthAuthenticated || state is AuthCreated) {
          setState(() => signedIn = true);
        } else if (state is AuthUnauthenticated) {
          setState(() => signedIn = false);
        }
      },
      child: BlocBuilder<AuthBloc, AuthState>(
        builder: (context, state) {
          // Loading state
          if (state is AuthLoading) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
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

          // Authenticated - show home
          if (signedIn) {
            return const HomeScreen();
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
}
