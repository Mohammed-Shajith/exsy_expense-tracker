import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

import '../../core/config/google_config.dart';

/// The Google account the user signed in to exsy with.
class SignedInUser {
  const SignedInUser({required this.email, this.name});

  final String email;
  final String? name;
}

/// The user backed out of Google's sign-in.
class SignInCancelled implements Exception {
  const SignInCancelled();
}

/// Drive access needs the user's say-so again (it was withdrawn, or Google
/// asks again while exsy is in testing) - only while exsy is open.
class DriveAccessNeeded implements Exception {
  const DriveAccessNeeded();
}

/// Signing in with Google, and the access token exsy's Drive backup uses.
/// exsy never sees the user's password - Google's own sheet handles it and
/// answers with who signed in.
abstract class AccountGateway {
  /// The account exsy is signed in with, from before - whose Drive tokens
  /// are asked for. Shows nothing: Google's sign-in isn't woken up for it.
  void useAccount(String email);

  /// Google's sign-in, then the Drive app-folder permission. Throws
  /// [SignInCancelled] if the user backs out.
  Future<SignedInUser> signIn();

  /// A token for the Drive app folder. [interactive] may ask the user (only
  /// while exsy is on screen); [refresh] drops the last token first.
  /// Throws [DriveAccessNeeded] when only the user can grant it.
  Future<String> accessToken({bool interactive = false, bool refresh = false});

  Future<void> signOut();
}

class GoogleAccountGateway implements AccountGateway {
  GoogleAccountGateway({GoogleSignIn? signIn})
    : _google = signIn ?? GoogleSignIn.instance;

  final GoogleSignIn _google;
  Future<void>? _initialized;
  String? _email;
  String? _lastToken;

  static const _scopes = [googleDriveAppDataScope];

  Future<void> _init() =>
      _initialized ??= _google.initialize(serverClientId: googleServerClientId);

  @override
  void useAccount(String email) => _email = email;

  @override
  Future<SignedInUser> signIn() async {
    await _init();
    final GoogleSignInAccount account;
    try {
      account = await _google.authenticate(scopeHint: _scopes);
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted) {
        throw const SignInCancelled();
      }
      rethrow;
    }
    _email = account.email;
    await accessToken(interactive: true);
    return SignedInUser(email: account.email, name: account.displayName);
  }

  /// Asks Google for a Drive token for the signed-in account by its
  /// address - the same request the plugin makes for a freshly signed-in
  /// account, without waking Google's sign-in (which would show "Signing
  /// you in" every time exsy opens).
  @override
  Future<String> accessToken({
    bool interactive = false,
    bool refresh = false,
  }) async {
    await _init();
    // A token already in hand (from the user's OK a moment ago) is used
    // as it is - Google's quiet re-request can come back empty.
    final held = _lastToken;
    if (!refresh && held != null) return held;
    final stale = _lastToken;
    if (refresh && stale != null) {
      await _google.authorizationClient.clearAuthorizationToken(
        accessToken: stale,
      );
      _lastToken = null;
    }
    Future<ClientAuthorizationTokenData?> ask({required bool prompt}) =>
        GoogleSignInPlatform.instance.clientAuthorizationTokensForScopes(
          ClientAuthorizationTokensForScopesParameters(
            request: AuthorizationRequestDetails(
              scopes: _scopes,
              userId: null,
              email: _email,
              promptIfUnauthorized: prompt,
            ),
          ),
        );
    var tokens = await ask(prompt: false);
    if (tokens == null && interactive) {
      try {
        tokens = await ask(prompt: true);
      } on GoogleSignInException catch (e) {
        debugPrint('DRIVE-AUTH prompt failed: ${e.code} ${e.description}');
        if (e.code == GoogleSignInExceptionCode.canceled) throw const SignInCancelled();
        // The quiet permission window failed (it can close at once with a
        // "network error"): go through Google's account chooser instead,
        // which asks for the Drive permission along with it.
        try {
          final account = await _google.authenticate(scopeHint: _scopes);
          _email = account.email;
        } on GoogleSignInException catch (e) {
          debugPrint('DRIVE-AUTH chooser failed: ${e.code} ${e.description}');
          if (e.code == GoogleSignInExceptionCode.canceled || e.code == GoogleSignInExceptionCode.interrupted) {
            throw const SignInCancelled();
          }
          rethrow;
        }
        debugPrint('DRIVE-AUTH chooser ok: ${_email}');
        tokens = await ask(prompt: false) ?? await ask(prompt: true);
        debugPrint('DRIVE-AUTH tokens after chooser: ${tokens != null}');
      }
    }
    if (tokens == null) throw const DriveAccessNeeded();
    return _lastToken = tokens.accessToken;
  }

  @override
  Future<void> signOut() async {
    await _init();
    _email = null;
    _lastToken = null;
    await _google.signOut();
  }
}
