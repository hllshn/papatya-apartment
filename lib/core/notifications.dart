/// Otomatik borç bildirimleri — sunucusuz (Firebase ücretsiz plan) çözüm.
///
/// Uygulama her açıldığında, cihazdaki bekleyen hatırlatmalar silinip
/// güncel cari hesaba göre yeniden planlanır:
/// * Sakin: vadesi yaklaşan borç için 3 gün önce, vade günü; gecikmiş borç için
///   ertesi gün ve sonra haftada bir (4 hafta) bildirim.
/// * Yönetici: 30 günü dolduran (gecikmiş) daire sayısı için günlük özet.
/// Web'de yerel bildirim planlanamaz; bunun yerine uygulama içi uyarı bandı gösterilir.
library;

import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'ledger.dart';
import 'money.dart';

class ReminderService {
  ReminderService._();
  static final instance = ReminderService._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  String _lastSignature = '';

  bool get supported => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> init() async {
    if (!supported || _ready) return;
    try {
      tzdata.initializeTimeZones();
      tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_papatya'),
          iOS: DarwinInitializationSettings(),
        ),
      );
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      _ready = true;
    } catch (e) {
      debugPrint('Bildirim başlatılamadı: $e');
    }
  }

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'borc_hatirlatma',
      'Borç Hatırlatmaları',
      channelDescription: 'Aidat son ödeme ve gecikme hatırlatmaları',
      importance: Importance.high,
      priority: Priority.high,
      icon: 'ic_stat_papatya',
      largeIcon: DrawableResourceAndroidBitmap('notif_logo'),
      color: Color(0xFF3F7FD0),
    ),
    iOS: DarwinNotificationDetails(),
  );

  tz.TZDateTime _at10(DateTime day) => tz.TZDateTime(tz.local, day.year, day.month, day.day, 10);

  Future<void> _schedule(int id, DateTime when, String title, String body) async {
    final t = _at10(when);
    if (t.isBefore(tz.TZDateTime.now(tz.local))) return;
    await _plugin.zonedSchedule(
      id: id,
      scheduledDate: t,
      notificationDetails: _details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      title: title,
      body: body,
    );
  }

  /// Sakin için kendi dairesinin hatırlatmalarını planla.
  Future<void> syncResident(UnitLedger ledger) async {
    if (!_ready) return;
    final sig = 'r${ledger.unitId}-${ledger.totalDue}-${ledger.openCharges.length}-${DateTime.now().day}';
    if (sig == _lastSignature) return;
    _lastSignature = sig;
    await _plugin.cancelAllPendingNotifications();

    final now = DateTime.now();
    var id = 100;
    if (ledger.overdueCharges.isNotEmpty) {
      final body = '${formatTL(ledger.totalDue)} gecikmiş aidat borcunuz bulunuyor. '
          'Gecikme tazminatı işlemeye devam ediyor.';
      for (var w = 0; w < 5; w++) {
        await _schedule(id++, now.add(Duration(days: 1 + w * 7)), 'Gecikmiş aidat borcu', body);
      }
    }
    for (final c in ledger.openCharges.where((c) => !c.isOverdue(now))) {
      final due = c.charge.dueDate;
      await _schedule(id++, due.subtract(const Duration(days: 3)), 'Aidat son ödeme yaklaşıyor',
          '${c.charge.title}: ${formatTL(c.remaining)} — son gün ${due.day}.${due.month}.${due.year}');
      await _schedule(id++, due, 'Aidat son ödeme günü',
          '${c.charge.title} için bugün son gün. Gecikmede aylık faiz uygulanır.');
      await _schedule(id++, due.add(const Duration(days: 1)), 'Aidat ödemesi gecikti',
          '${c.charge.title} (${formatTL(c.remaining)}) ödenmedi. Lütfen en kısa sürede ödeyiniz.');
    }
  }

  /// Yönetici için gecikmiş daire özeti.
  Future<void> syncManager(Iterable<UnitLedger> ledgers) async {
    if (!_ready) return;
    final overdue = ledgers.where((l) => l.overdueCharges.isNotEmpty).toList();
    final total = overdue.fold<int>(0, (s, l) => s + l.totalDue);
    final sig = 'm${overdue.length}-$total-${DateTime.now().day}';
    if (sig == _lastSignature) return;
    _lastSignature = sig;
    await _plugin.cancelAllPendingNotifications();
    if (overdue.isEmpty) return;
    final now = DateTime.now();
    for (var d = 1; d <= 7; d++) {
      await _schedule(900 + d, now.add(Duration(days: d)), '30 günü dolan aidatlar',
          '${overdue.length} dairenin toplam ${formatTL(total)} gecikmiş borcu var. Hatırlatma göndermek için dokunun.');
    }
  }
}
