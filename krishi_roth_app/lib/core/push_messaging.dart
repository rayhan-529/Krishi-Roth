import 'dart:async';

import 'package:firebase_app_installations/firebase_app_installations.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:material_ui/material_ui.dart';

import '../screens/routes.dart';
import 'api_client.dart';
import 'auth_controller.dart';
import 'language.dart';
import 'unread_counter.dart';

/// Phone push notifications (Firebase Cloud Messaging).
///
/// * Asks for the notification permission (Android 13+).
/// * Registers with FCM and sends this phone's Firebase Installation ID (FID)
///   to the server while someone is logged in (POST /notifications/devices),
///   and removes it on logout.
/// * App closed / in background: Android shows the notification itself;
///   tapping it opens the matching page (data.link, e.g. "/trades/12").
/// * App open: refreshes the bell and shows a short banner with "Open".
///
/// If Firebase is not set up (no google-services.json), everything else in
/// the app keeps working; only phone notifications are off.
class PushMessaging {
  PushMessaging._();

  static final navigatorKey = GlobalKey<NavigatorState>();
  static final messengerKey = GlobalKey<ScaffoldMessengerState>();

  static bool _ready = false;
  static String? _token;
  static String? _lastError; // shown on the "Check notifications" screen
  static bool? _serverPushEnabled;
  static String? _registeredFor; // "<userId>:<token>" last sent to the server
  static late AuthController _auth;
  static late LangController _lang;
  static late UnreadCounter _unread;

  static Future<void> init({required AuthController auth, required LangController lang, required UnreadCounter unread}) async {
    _auth = auth;
    _lang = lang;
    _unread = unread;
    try {
      await Firebase.initializeApp();
    } catch (e) {
      _lastError = 'Firebase: $e';
      debugPrint('[push] Firebase is not configured: $e');
      return;
    }
    _ready = true;
    auth.onBeforeLogout = unregister;
    auth.addListener(_syncRegistration);

    final fcm = FirebaseMessaging.instance;
    FirebaseMessaging.onMessage.listen(_onForeground);
    FirebaseMessaging.onMessageOpenedApp.listen((m) => _open(m.data['link']?.toString()));
    // Fires when FCM registers this install for the first time (or the FID changes).
    fcm.onRegistered.listen((fid) {
      _token = fid;
      _syncRegistration();
    });

    // Opened by tapping a notification while the app was closed.
    final initial = await fcm.getInitialMessage();
    if (initial != null) {
      // Wait until the first screen exists.
      WidgetsBinding.instance.addPostFrameCallback((_) => _open(initial.data['link']?.toString()));
    }

    try {
      await fcm.requestPermission();
      await fcm.register();
    } catch (e) {
      _lastError = 'register: $e';
      debugPrint('[push] registration failed: $e');
    }
    // onRegistered only fires on the FIRST registration, so on every later start
    // read the FID directly; otherwise a failed first upload would never be retried.
    try {
      _token = await FirebaseInstallations.instance.getId();
      _syncRegistration();
    } catch (e) {
      _lastError = 'installation id: $e';
      debugPrint('[push] no installation id: $e');
    }
  }

  /// Runs every step again and reports what happened (for the "Check notifications" screen).
  static Future<Map<String, Object?>> diagnose() async {
    String? permission;
    String? serverResult;
    if (_ready) {
      try {
        permission = (await FirebaseMessaging.instance.getNotificationSettings()).authorizationStatus.name;
      } catch (e) {
        permission = '$e';
      }
      try {
        _token = await FirebaseInstallations.instance.getId();
      } catch (e) {
        _lastError = 'installation id: $e';
      }
      if (_token != null && _auth.loggedIn) {
        try {
          final res = await Api.post('/notifications/devices', {'token': _token, 'platform': 'android'});
          _serverPushEnabled = res.map['push_enabled'] == true;
          _registeredFor = '${_auth.userId}:$_token';
          serverResult = 'OK';
        } on ApiException catch (e) {
          serverResult = 'HTTP ${e.status}: ${e.message}';
        }
      }
    }
    return {
      'firebase': _ready,
      'permission': permission,
      'fid': _token,
      'logged_in': _auth.loggedIn,
      'server': serverResult,
      'server_push_enabled': _serverPushEnabled,
      'error': _lastError,
    };
  }

  /// Sends the token to the server once per logged-in user.
  static Future<void> _syncRegistration() async {
    if (!_ready) return;
    final token = _token;
    final userId = _auth.userId;
    if (token == null || userId == null || !_auth.loggedIn) {
      if (!_auth.loggedIn) _registeredFor = null;
      return;
    }
    final key = '$userId:$token';
    if (_registeredFor == key) return;
    _registeredFor = key;
    try {
      final res = await Api.post('/notifications/devices', {'token': token, 'platform': 'android'});
      _serverPushEnabled = res.map['push_enabled'] == true;
    } catch (e) {
      _lastError = 'server: $e';
      _registeredFor = null; // try again on the next change
    }
  }

  /// Called just before logout so this phone stops getting that user's notifications.
  static Future<void> unregister() async {
    final token = _token;
    if (!_ready || token == null || Api.token == null) return;
    try {
      await Api.post('/notifications/devices/remove', {'token': token});
    } catch (_) {
      // Logging out anyway; the server drops dead tokens by itself later.
    }
    _registeredFor = null;
  }

  static void _onForeground(RemoteMessage m) {
    _unread.refresh();
    final title = m.notification?.title;
    if (title == null) return;
    final link = m.data['link']?.toString();
    messengerKey.currentState?.showSnackBar(SnackBar(
      content: Text(m.notification?.body == null ? title : '$title\n${m.notification!.body}', maxLines: 3, overflow: TextOverflow.ellipsis),
      duration: const Duration(seconds: 6),
      action: (link == null || link.isEmpty) ? null : SnackBarAction(label: _lang.tr('দেখুন', 'Open'), onPressed: () => _open(link)),
    ));
  }

  static void _open(String? link) {
    _unread.refresh();
    final context = navigatorKey.currentContext;
    if (context == null || link == null || link.isEmpty) return;
    openLink(context, link);
  }
}
