// Otomatik borç hatırlatma görevi — her sabah GitHub Actions ile çalışır.
//
// Kullanım:
//   FIREBASE_SERVICE_ACCOUNT='<servis hesabı JSON>' dart run tool/send_reminders.dart
//   dart run tool/send_reminders.dart --dry-run            # hiçbir şey yazmaz/göndermez, planı yazdırır
//   dart run tool/send_reminders.dart --skip-fcm           # günlüğe yazar, push göndermez (test)
//   dart run tool/send_reminders.dart --now=2026-11-01     # tarih simülasyonu (test)
//   dart run tool/send_reminders.dart --test               # sadece yöneticilere test bildirimi
//   FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 dart run tool/send_reminders.dart --skip-fcm   # emülatör
//
// Borç hesabı uygulamanın kendi motoruyla (lib/core/ledger.dart) yapılır.
// Servis hesabı Firestore güvenlik kurallarını atlar; bu yüzden anahtar YALNIZCA
// GitHub "Secrets" içinde tutulmalı, depoya asla eklenmemelidir.
// ignore_for_file: avoid_print

import 'dart:convert';
import 'dart:io';

import 'package:googleapis_auth/auth_io.dart';
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:papatya_apt/core/reminders.dart';
import 'package:papatya_apt/data/models.dart';

const projectId = 'papatya-apt';
const appUrl = 'https://papatya-apt.web.app';

/// Türkiye saati (UTC+3, yaz saati yok). Sunucu UTC'de çalışsa da tarih hesapları aynı kalır.
DateTime trTime(DateTime t) {
  final u = t.toUtc().add(const Duration(hours: 3));
  return DateTime(u.year, u.month, u.day, u.hour, u.minute, u.second);
}

Future<void> main(List<String> args) async {
  final testMode = args.contains('--test');
  final dryRun = args.contains('--dry-run');
  final skipFcm = dryRun || args.contains('--skip-fcm');
  final nowArg = args.where((a) => a.startsWith('--now=')).map((a) => a.substring(6)).firstOrNull;
  final now = nowArg != null ? DateTime.parse(nowArg).add(const Duration(hours: 10)) : trTime(DateTime.now());

  await initializeDateFormatting('tr_TR');
  final emulator = Platform.environment['FIRESTORE_EMULATOR_HOST'];
  final store = await _Firestore.connect(emulator: emulator);

  try {
    final settingsDoc = await store.get('settings/app');
    final settings = AppSettings.fromMap(settingsDoc ?? const {});
    final enabled = settingsDoc?['autoReminders'] ?? true;

    final units = (await store.list('units')).map((d) => Unit.fromMap(d.id, d.data)).toList()
      ..sort((a, b) => a.no.compareTo(b.no));
    final charges = (await store.list('charges')).map((d) => Charge.fromMap(d.id, d.data)).toList();
    final payments = (await store.list('payments')).map((d) => Payment.fromMap(d.id, d.data)).toList();
    final users = [
      for (final d in await store.list('users'))
        PushUser(AppUser.fromMap(d.id, d.data), readStrings(d.data['fcmTokens'])),
    ];
    final sent = (await store.list('reminderLog')).map((d) => d.id).toSet();

    final plans = testMode
        ? [
            ReminderPlan(
              key: 'test',
              kind: ReminderKind.managerSummary,
              unitId: null,
              title: 'Papatya Apartmanı — test bildirimi',
              body:
                  'Otomatik borç hatırlatma sistemi çalışıyor ✅ (${now.day}.${now.month}.${now.year} '
                  '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')})',
              recipients: [
                for (final u in users)
                  if (u.user.isManager) ReminderRecipient(u.user.uid, u.tokens),
              ],
            ),
          ]
        : planReminders(
            settings: settings,
            enabled: enabled == true,
            units: units,
            users: users,
            charges: charges,
            payments: payments,
            now: now,
            alreadySent: sent,
          );

    print(
      'Tarih: $now | daire: ${units.length} | kullanıcı: ${users.length} | '
      'otomatik hatırlatma: ${enabled == true ? 'açık' : 'kapalı'} | plan: ${plans.length}',
    );

    var delivered = 0, failed = 0;
    final deadTokens = <String, Set<String>>{}; // uid → geçersiz token'lar

    for (final p in plans) {
      print('• ${p.kind.name} ${p.unitId ?? ''} → ${p.recipients.length} kişi / ${p.tokenCount} cihaz: ${p.title}');
      if (dryRun) continue;
      var ok = 0;
      if (!skipFcm) {
        for (final r in p.recipients) {
          for (final t in r.tokens) {
            final res = await store.sendPush(t, p);
            if (res == _PushResult.ok) {
              ok++;
            } else {
              failed++;
              if (res == _PushResult.deadToken) (deadTokens[r.uid] ??= {}).add(t);
            }
          }
        }
      }
      delivered += ok;
      if (testMode) continue; // test bildirimi günlüğe yazılmaz
      await store.set('reminderLog/${p.key}', {
        'kind': p.kind.name,
        'unitId': p.unitId,
        'title': p.title,
        'body': p.body,
        'recipients': p.recipients.map((r) => r.uid).toList(),
        'devices': ok,
        'skippedFcm': skipFcm,
        'createdAt': DateTime.now().toUtc(),
      });
    }

    for (final e in deadTokens.entries) {
      final user = users.firstWhere((u) => u.user.uid == e.key);
      final keep = user.tokens.where((t) => !e.value.contains(t)).toList();
      await store.patchField('users/${e.key}', 'fcmTokens', keep);
      print('  ${e.key}: ${e.value.length} geçersiz cihaz adresi temizlendi');
    }

    print(
      jsonEncode({
        'plans': plans.map((p) => p.toJson()).toList(),
        'delivered': delivered,
        'failed': failed,
        'dryRun': dryRun,
        'skipFcm': skipFcm,
      }),
    );
  } finally {
    store.close();
  }
}

// ======================================================================== Firestore REST

class _Doc {
  final String id;
  final Map<String, dynamic> data;
  _Doc(this.id, this.data);
}

enum _PushResult { ok, deadToken, error }

class _Firestore {
  _Firestore(this._client, this._base);
  final http.Client _client;
  final String _base;

  static Future<_Firestore> connect({String? emulator}) async {
    if (emulator != null && emulator.isNotEmpty) {
      return _Firestore(_EmulatorClient(), 'http://$emulator/v1/projects/$projectId/databases/(default)/documents');
    }
    final json = Platform.environment['FIREBASE_SERVICE_ACCOUNT'];
    if (json == null || json.trim().isEmpty) {
      stderr.writeln('HATA: FIREBASE_SERVICE_ACCOUNT ortam değişkeni (servis hesabı JSON) tanımlı değil.');
      exit(2);
    }
    final client = await clientViaServiceAccount(ServiceAccountCredentials.fromJson(json), const [
      'https://www.googleapis.com/auth/datastore',
      'https://www.googleapis.com/auth/firebase.messaging',
    ]);
    return _Firestore(client, 'https://firestore.googleapis.com/v1/projects/$projectId/databases/(default)/documents');
  }

  void close() => _client.close();

  Future<Map<String, dynamic>?> get(String path) async {
    final r = await _client.get(Uri.parse('$_base/$path'));
    if (r.statusCode == 404) return null;
    _check(r, 'okuma $path');
    return _decodeFields(jsonDecode(r.body)['fields']);
  }

  Future<List<_Doc>> list(String collection) async {
    final out = <_Doc>[];
    String? token;
    do {
      final uri = Uri.parse('$_base/$collection').replace(queryParameters: {'pageSize': '300', 'pageToken': ?token});
      final r = await _client.get(uri);
      _check(r, 'liste $collection');
      final body = jsonDecode(r.body) as Map<String, dynamic>;
      for (final d in (body['documents'] as List? ?? const [])) {
        final name = d['name'] as String;
        out.add(_Doc(name.substring(name.lastIndexOf('/') + 1), _decodeFields(d['fields'])));
      }
      token = body['nextPageToken'] as String?;
    } while (token != null && token.isNotEmpty);
    return out;
  }

  Future<void> set(String path, Map<String, dynamic> data) async {
    final r = await _client.patch(
      Uri.parse('$_base/$path'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({'fields': _encodeFields(data)}),
    );
    _check(r, 'yazma $path');
  }

  Future<void> patchField(String path, String field, Object? value) async {
    final uri = Uri.parse('$_base/$path').replace(queryParameters: {'updateMask.fieldPaths': field});
    final r = await _client.patch(
      uri,
      headers: {'content-type': 'application/json'},
      body: jsonEncode({
        'fields': _encodeFields({field: value}),
      }),
    );
    _check(r, 'güncelleme $path');
  }

  Future<_PushResult> sendPush(String token, ReminderPlan p) async {
    final r = await _client.post(
      Uri.parse('https://fcm.googleapis.com/v1/projects/$projectId/messages:send'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({
        'message': {
          'token': token,
          'notification': {'title': p.title, 'body': p.body},
          'data': {'kind': p.kind.name, 'unitId': p.unitId ?? ''},
          'android': {
            'priority': 'high',
            'notification': {'channel_id': 'borc_hatirlatma', 'icon': 'ic_stat_papatya', 'color': '#3F7FD0'},
          },
          'webpush': {
            'notification': {'icon': '$appUrl/icons/Icon-192.png', 'badge': '$appUrl/icons/Icon-192.png'},
            'fcm_options': {'link': appUrl},
          },
        },
      }),
    );
    if (r.statusCode == 200) return _PushResult.ok;
    final dead =
        r.statusCode == 404 || r.body.contains('UNREGISTERED') || r.body.contains('registration-token-not-registered');
    stderr.writeln('  push hatası (${r.statusCode}): ${r.body.length > 200 ? r.body.substring(0, 200) : r.body}');
    return dead ? _PushResult.deadToken : _PushResult.error;
  }

  void _check(http.Response r, String what) {
    if (r.statusCode >= 300) {
      throw HttpException('Firestore $what başarısız (${r.statusCode}): ${r.body}');
    }
  }
}

/// Emülatörde "owner" yetkisi: güvenlik kuralları atlanır (yönetici SDK davranışı).
class _EmulatorClient extends http.BaseClient {
  final _inner = http.Client();
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers['Authorization'] = 'Bearer owner';
    return _inner.send(request);
  }

  @override
  void close() => _inner.close();
}

// ---------------------------------------------------------------- değer dönüşümü

Map<String, dynamic> _decodeFields(dynamic fields) => {
  for (final e in ((fields as Map?) ?? const {}).entries) e.key as String: _decodeValue(e.value),
};

dynamic _decodeValue(dynamic v) {
  final m = v as Map<String, dynamic>;
  if (m.containsKey('nullValue')) return null;
  if (m.containsKey('stringValue')) return m['stringValue'];
  if (m.containsKey('integerValue')) return int.parse(m['integerValue'].toString());
  if (m.containsKey('doubleValue')) return (m['doubleValue'] as num).toDouble();
  if (m.containsKey('booleanValue')) return m['booleanValue'];
  if (m.containsKey('timestampValue')) return trTime(DateTime.parse(m['timestampValue']));
  if (m.containsKey('mapValue')) return _decodeFields(m['mapValue']['fields']);
  if (m.containsKey('arrayValue')) {
    return [for (final x in (m['arrayValue']['values'] as List? ?? const [])) _decodeValue(x)];
  }
  if (m.containsKey('referenceValue')) return m['referenceValue'];
  return null; // bytesValue (dekont parçaları) burada kullanılmaz
}

Map<String, dynamic> _encodeFields(Map<String, dynamic> data) => {
  for (final e in data.entries) e.key: _encodeValue(e.value),
};

Map<String, dynamic> _encodeValue(Object? v) => switch (v) {
  null => {'nullValue': null},
  bool b => {'booleanValue': b},
  int i => {'integerValue': '$i'},
  double d => {'doubleValue': d},
  String s => {'stringValue': s},
  DateTime t => {'timestampValue': t.toUtc().toIso8601String()},
  List l => {
    'arrayValue': {
      'values': [for (final x in l) _encodeValue(x)],
    },
  },
  Map<String, dynamic> m => {
    'mapValue': {'fields': _encodeFields(m)},
  },
  _ => {'stringValue': v.toString()},
};
