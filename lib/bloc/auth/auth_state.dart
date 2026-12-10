import 'package:equatable/equatable.dart';

abstract class AuthState extends Equatable {
  const AuthState();

  @override
  List<Object?> get props => [];
}

/// Initial state before any authentication action.
class AuthInitial extends AuthState {}

/// Authentication operation is in progress.
class AuthLoading extends AuthState {}

/// User account was created successfully (first run).
class AuthCreated extends AuthState {}

/// User signed in successfully.
class AuthAuthenticated extends AuthState {}

/// Authentication failed with an error message.
class AuthError extends AuthState {
  final String message;
  final String? localizationKey;
  const AuthError(this.message, {this.localizationKey});

  @override
  List<Object?> get props => [message, localizationKey];
}

/// Indicates whether the app is configured (has a user account).
class AuthConfigStatus extends AuthState {
  final bool isConfigured;
  const AuthConfigStatus(this.isConfigured);

  @override
  List<Object?> get props => [isConfigured];
}

/// User is unauthenticated / signed out.
class AuthUnauthenticated extends AuthState {}
