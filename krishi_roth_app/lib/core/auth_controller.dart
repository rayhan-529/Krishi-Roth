import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_config.dart';

import 'api_client.dart';
import 'formatting.dart';
import 'language.dart';
import 'value_labels.dart';

/// Logged-in user state. One login for every role, including admin (mirrors AuthContext.jsx).
class AuthController extends ChangeNotifier {
  AuthController(this._lang) {
    Api.onUnauthorized = () {
      Api.setToken(null);
      user = null;
      notifyListeners();
    };
  }

  final LangController _lang;

  Map<String, dynamic>? user;
  bool restoring = false;

  bool get loggedIn => user != null;
  String? get role => user?['role']?.toString();
  int? get userId => user == null ? null : toInt(user!['id']);
  bool get isFarmer => role == 'farmer';
  bool get isBuyer => role == 'buyer';
  bool get isAdmin => role == 'admin';
  bool get isProvider => providerRoles.contains(role);

  /// Restores the session saved on this phone.
  Future<void> restore() async {
    await Api.loadToken();
    if (Api.token == null) return;
    restoring = true;
    notifyListeners();
    try {
      final res = await Api.get('/auth/me');
      user = asMap(res.map['user']);
    } on ApiException catch (e) {
      // Only forget the token when the server rejects it, not when offline.
      if (e.status == 401 || e.status == 403) await Api.setToken(null);
    } finally {
      restoring = false;
      notifyListeners();
    }
  }

  Future<Map<String, dynamic>> startSession(Map<String, dynamic> data) async {
    await Api.setToken(data['token']?.toString());
    user = asMap(data['user']);
    final preferred = user!['preferred_language']?.toString();
    if (preferred == 'bn' || preferred == 'en') await _lang.setLang(preferred!);
    notifyListeners();
    return user!;
  }

  static const _deviceKey = 'kr_device_token';

  /// "Remember this phone" token from an earlier two-step login (skips the code).
  Future<String?> _deviceToken() async => (await SharedPreferences.getInstance()).getString(_deviceKey);

  /// Logs in. Returns the user, or `null` plus [twoFactor] filled when a code is needed first
  /// (two-step verification on a new phone); then call [verifyTwoFactor].
  Map<String, dynamic>? twoFactor;

  Future<Map<String, dynamic>?> login(String identifier, String password) async {
    final device = await _deviceToken();
    final res = await Api.post('/auth/login', {
      'identifier': identifier,
      'password': password,
      'device_token': ?device,
    });
    if (toBool(res.map['two_factor_required'])) {
      twoFactor = res.map;
      return null;
    }
    twoFactor = null;
    return startSession(res.map);
  }

  bool _googleReady = false;

  /// "Continue with Google". Returns one of:
  ///  * `{'user': ...}`    logged in
  ///  * `{'two_factor': true}` a code is needed first (see [twoFactor])
  ///  * `{'signup': {...}}`  no account yet: finish on the register screen
  ///    (name, email, provider and id_token are included)
  ///  * `null`             the user closed the Google window
  Future<Map<String, dynamic>?> loginWithGoogle() async {
    final google = GoogleSignIn.instance;
    if (!_googleReady) {
      await google.initialize(serverClientId: AppConfig.googleWebClientId);
      _googleReady = true;
    }
    final String idToken;
    try {
      final account = await google.authenticate();
      final token = account.authentication.idToken;
      if (token == null) throw ApiException(_lang.tr('Google থেকে লগইন তথ্য পাওয়া যায়নি।', 'Google did not return sign-in details.'));
      idToken = token;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      throw ApiException(_lang.tr('Google লগইন হয়নি: ${e.description ?? e.code.name}', 'Google sign-in failed: ${e.description ?? e.code.name}'));
    }

    final device = await _deviceToken();
    final res = await Api.post('/auth/social', {'provider': 'google', 'id_token': idToken, 'device_token': ?device});
    final data = res.map;
    if (toBool(data['needs_registration'])) {
      // Sign out of Google locally so the next try can pick another account.
      await google.signOut();
      return {
        'signup': {...asMap(data['profile']), 'provider': 'google', 'id_token': idToken},
      };
    }
    if (toBool(data['two_factor_required'])) {
      twoFactor = data;
      return {'two_factor': true};
    }
    twoFactor = null;
    return {'user': await startSession(data)};
  }

  /// Finishes a two-step login with the 6-digit code.
  Future<Map<String, dynamic>> verifyTwoFactor(String challenge, String code, {bool rememberDevice = false}) async {
    final res = await Api.post('/auth/login/verify', {'challenge': challenge, 'code': code, 'remember_device': rememberDevice});
    final device = res.map['device_token']?.toString();
    if (device != null && device.isNotEmpty) {
      await (await SharedPreferences.getInstance()).setString(_deviceKey, device);
    }
    twoFactor = null;
    return startSession(res.map);
  }

  Future<Map<String, dynamic>> register(Map<String, dynamic> values) async {
    final res = await Api.post('/auth/register', values);
    return startSession(res.map);
  }

  /// Runs before logout while the token is still valid (e.g. removing the push token).
  Future<void> Function()? onBeforeLogout;

  Future<void> logout({bool everywhere = false}) async {
    await onBeforeLogout?.call();
    try {
      await Api.post(everywhere ? '/auth/logout-all' : '/auth/logout');
    } catch (_) {
      // The session is cleared locally even if the server cannot be reached.
    }
    await Api.setToken(null);
    user = null;
    if (_googleReady) await GoogleSignIn.instance.signOut().catchError((_) {});
    notifyListeners();
  }

  /// Forgets the session on this phone only (e.g. after the account was deleted on the server).
  Future<void> forgetSession() async {
    await Api.setToken(null);
    user = null;
    notifyListeners();
  }

  void updateUser(Map<String, dynamic> changes) {
    if (user == null) return;
    user = {...user!, ...changes};
    notifyListeners();
  }
}

/// Password rule — must match backend/utils/password.js:
/// at least 6 characters with a letter, a number and a symbol.
class PasswordRule {
  const PasswordRule(this.bn, this.en, this.test);
  final String bn;
  final String en;
  final bool Function(String) test;
}

final passwordRules = <PasswordRule>[
  PasswordRule('কমপক্ষে ৬ অক্ষর', 'At least 6 characters', (p) => p.length >= 6),
  PasswordRule('একটি অক্ষর (a-z)', 'A letter (a-z)', (p) => RegExp(r'\p{L}', unicode: true).hasMatch(p)),
  PasswordRule('একটি সংখ্যা (0-9)', 'A number (0-9)', (p) => RegExp(r'\d').hasMatch(p)),
  PasswordRule('একটি চিহ্ন (@ # \$ !)', 'A symbol (@ # \$ !)', (p) => RegExp(r'[^\p{L}\p{N}\s]', unicode: true).hasMatch(p)),
];

bool isStrongPassword(String p) => passwordRules.every((r) => r.test(p));
