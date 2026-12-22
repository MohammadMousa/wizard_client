import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/app_notice.dart';
import '../services/api_client.dart';
import 'auth_service.dart';

/// The signed-in customer's notices. There is no push: the list is asked for
/// when the app opens, when the notices screen opens, and every few minutes
/// while signed in.
class NoticeService extends ChangeNotifier {
  List<AppNotice> items = const [];
  int unread = 0;
  bool loaded = false;
  bool failed = false;
  String? _token;
  Timer? _timer;

  /// Starts watching sign-in: asks at once when signed in, forgets everything
  /// when signed out. Call once at startup.
  void watch(ApiClient api) {
    void changed() {
      final token = authService.token;
      if (token == _token) return;
      _token = token;
      _timer?.cancel();
      if (token == null) {
        items = const [];
        unread = 0;
        loaded = false;
        failed = false;
        notifyListeners();
        return;
      }
      refresh(api);
      _timer = Timer.periodic(const Duration(minutes: 3), (_) => refresh(api));
    }

    authService.addListener(changed);
    changed();
  }

  Future<void> refresh(ApiClient api) async {
    final token = authService.token;
    if (token == null) return;
    try {
      final page = await api.notices(token);
      if (authService.token != token) return;
      items = page.items;
      unread = page.unread;
      loaded = true;
      failed = false;
    } catch (_) {
      // A staff or ended session has none; the bell just shows no count.
      failed = true;
    }
    notifyListeners();
  }

  Future<void> markRead(ApiClient api, AppNotice notice) async {
    final token = authService.token;
    if (token == null || !notice.unread) return;
    items = [for (final n in items) n.id == notice.id ? n.asRead() : n];
    if (unread > 0) unread--;
    notifyListeners();
    try {
      await api.markNoticeRead(token, notice.id);
    } catch (_) {
      await refresh(api);
    }
  }

  Future<void> markAllRead(ApiClient api) async {
    final token = authService.token;
    if (token == null) return;
    items = [for (final n in items) n.asRead()];
    unread = 0;
    notifyListeners();
    try {
      await api.markAllNoticesRead(token);
    } catch (_) {
      await refresh(api);
    }
  }
}

final noticeService = NoticeService();
