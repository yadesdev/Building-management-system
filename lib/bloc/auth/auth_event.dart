import 'package:equatable/equatable.dart';

abstract class AuthEvent extends Equatable {
  const AuthEvent();

  @override
  List<Object?> get props => [];
}

/// First-run setup: create the administrator account.
class AuthCreateAccount extends AuthEvent {
  final String username;
  final String password;
  const AuthCreateAccount({required this.username, required this.password});

  @override
  List<Object?> get props => [username, password];
}

/// Sign in with existing credentials.
class AuthSignIn extends AuthEvent {
  final String username;
  final String password;
  const AuthSignIn({required this.username, required this.password});

  @override
  List<Object?> get props => [username, password];
}

/// Sign out the current user.
class AuthSignOut extends AuthEvent {}

/// Check if a user already exists (first-run detection).
class AuthCheckConfigured extends AuthEvent {}
