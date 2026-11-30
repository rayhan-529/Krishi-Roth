import 'package:flutter/foundation.dart';

/// Which backend the app talks to.
///
/// * Debug builds use the backend running on your PC. `10.0.2.2` is how the
///   Android emulator reaches the PC's `localhost`.
/// * Release builds use the production API on Render.
///
/// Either can be overridden at build time, e.g. for a real phone on Wi-Fi:
///   flutter run --dart-define=API_URL=http://192.168.0.10:5000
class AppConfig {
  static const String _override = String.fromEnvironment('API_URL');

  static const String localUrl = 'http://10.0.2.2:5000';
  static const String productionUrl = 'https://krishi-roth-api.onrender.com';

  static String get apiUrl {
    final url = _override.isNotEmpty ? _override : (kReleaseMode ? productionUrl : localUrl);
    return url.endsWith('/') ? url.substring(0, url.length - 1) : url;
  }

  /// Google sign-in: the WEB OAuth client id of the Firebase project
  /// (krishi-roth-app-bd-c7d28). The Android OAuth client (package name + SHA-1)
  /// lives in the same project. The server's GOOGLE_CLIENT_ID must list this id
  /// too (next to the website's), so it accepts the app's id_token.
  static const String googleWebClientId = String.fromEnvironment(
    'GOOGLE_CLIENT_ID',
    defaultValue: '384907750897-hlr200b539msl9mtsaselfj4fetgjsao.apps.googleusercontent.com',
  );
}
