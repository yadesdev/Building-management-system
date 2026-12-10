import 'package:bloc/bloc.dart';

import '../../database/store.dart';
import 'auth_event.dart';
import 'auth_state.dart';

/// BLoC for handling authentication (sign in, sign up, sign out).
class AuthBloc extends Bloc<AuthEvent, AuthState> {
  AuthBloc() : super(AuthInitial()) {
    on<AuthCheckConfigured>(_onCheckConfigured);
    on<AuthCreateAccount>(_onCreateAccount);
    on<AuthSignIn>(_onSignIn);
    on<AuthSignOut>(_onSignOut);
  }

  Future<void> _onCheckConfigured(
    AuthCheckConfigured event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());
    try {
      final configured = await Store.hasUser();
      emit(AuthConfigStatus(configured));
    } catch (e) {
      emit(
        AuthError(
          'Failed to check configuration: $e',
          localizationKey: 'authConfigError',
        ),
      );
    }
  }

  Future<void> _onCreateAccount(
    AuthCreateAccount event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());
    try {
      await Store.createUser(event.username, event.password);
      emit(AuthCreated());
    } catch (e) {
      emit(
        AuthError(
          'Could not save account. Try a different username.',
          localizationKey: 'authAccountSaveError',
        ),
      );
    }
  }

  Future<void> _onSignIn(AuthSignIn event, Emitter<AuthState> emit) async {
    emit(AuthLoading());
    try {
      final ok = await Store.login(event.username, event.password);
      if (ok) {
        emit(AuthAuthenticated());
      } else {
        emit(
          AuthError(
            'That username or password is incorrect.',
            localizationKey: 'authInvalidCredentials',
          ),
        );
      }
    } catch (e) {
      emit(AuthError('Sign in failed: $e', localizationKey: 'signInError'));
    }
  }

  Future<void> _onSignOut(AuthSignOut event, Emitter<AuthState> emit) async {
    emit(AuthUnauthenticated());
  }
}
