import 'dart:async';

import 'package:flutter/foundation.dart';

import 'api_client.dart';
import 'formatting.dart';

/// Unread notifications and messages for the bell (polls like the web Layout).
class UnreadCounter extends ChangeNotifier {
  int notifications = 0;
  int messages = 0;
  Timer? _timer;

  void start() {
    _timer?.cancel();
    refresh();
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => refresh());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    notifications = 0;
    messages = 0;
    notifyListeners();
  }

  Future<void> refresh() async {
    if (Api.token == null) return;
    try {
      final res = await Api.get('/notifications/unread-count');
      notifications = toInt(res.map['unread']);
      messages = toInt(res.map['unread_messages']);
      notifyListeners();
    } catch (_) {
      // Ignore: the bell simply keeps its last value.
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
