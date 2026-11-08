/// Sunucudan gelen push bildirimleri (FCM).
///
/// Onaylı kullanıcının cihaz adresi (token) `users/{uid}.fcmTokens` alanına yazılır.
/// Her sabah çalışan hatırlatma görevi (tool/send_reminders.dart, GitHub Actions)
/// bu adreslere borç hatırlatması gönderir — uygulama kapalı olsa bile.
library;

import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../data/repository.dart';

/// Firebase Console → Cloud Messaging → Web Push certificates (açık anahtar, gizli değil)
const webPushVapidKey =
    'BH2RlnrRpmErRq0dKqzAhZDZAWFXEVMYAYfGInxSBSjIH0cmkdLra8Ciik6YgeZRYFTjujzEbcS5bjx9-LpZTHQ';

class PushService {
  PushService._();
  static final instance = PushService._();

  String? _registeredUid;
  StreamSubscription<String>? _refreshSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;

  /// Uygulama açıkken gelen bildirimleri göstermek için (ScaffoldMessenger)
  final messengerKey = GlobalKey<ScaffoldMessengerState>();

  bool get _supported =>
      kIsWeb || defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;

  Future<void> register(Repository repo, String uid) async {
    if (repo.isDemo || !_supported || _registeredUid == uid) return;
    _registeredUid = uid;
    try {
      final fm = FirebaseMessaging.instance;
      final perm = await fm.requestPermission();
      if (perm.authorizationStatus == AuthorizationStatus.denied) return;
      // Not: firebase_messaging 17'de getToken/onTokenRefresh "deprecated" (yerine FID tabanlı
      // register/onRegistered geldi). Sunucu tarafı FCM HTTP v1 'token' hedefini kullandığı için
      // belgelenmiş ve çalışan token API'si bilinçli olarak korunuyor.
      // ignore: deprecated_member_use
      final token = await fm.getToken(vapidKey: kIsWeb ? webPushVapidKey : null);
      if (token != null) await repo.addFcmToken(uid, token);
      await _refreshSub?.cancel();
      // ignore: deprecated_member_use
      _refreshSub = fm.onTokenRefresh.listen((t) => repo.addFcmToken(uid, t));
      await _foregroundSub?.cancel();
      _foregroundSub = FirebaseMessaging.onMessage.listen((m) {
        final n = m.notification;
        if (n == null) return;
        messengerKey.currentState?.showSnackBar(SnackBar(
          duration: const Duration(seconds: 6),
          content: Text('${n.title ?? ''}\n${n.body ?? ''}'.trim()),
        ));
      });
    } catch (e) {
      debugPrint('Push kaydı yapılamadı: $e');
      _registeredUid = null;
    }
  }

  void reset() => _registeredUid = null;
}
