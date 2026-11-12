import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../core/cache/attachment_cache.dart';
import 'models.dart';
import 'repository.dart';

/// Firestore gerçeklemesi (Firebase ücretsiz Spark planı ile uyumlu:
/// Cloud Functions ve Storage kullanılmaz).
///
/// Koleksiyonlar: settings/app, settings/cash (kasa özeti), units, users, residents, charges, payments,
/// notices, expenses, incomes, announcements, polls/{id}/votes, tasks,
/// attachments/{id}/chunks
class FirestoreRepository implements Repository {
  FirestoreRepository({FirebaseFirestore? db, FirebaseAuth? auth})
      : _db = db ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  @override
  bool get isDemo => false;

  CollectionReference<Map<String, dynamic>> _c(String name) => _db.collection(name);

  Stream<List<T>> _list<T>(Query<Map<String, dynamic>> q, T Function(String, Map<String, dynamic>) f) =>
      q.snapshots().map((s) => s.docs.map((d) => f(d.id, d.data())).toList());

  Map<String, dynamic> _withCreated(Map<String, dynamic> m) =>
      {...m, 'createdAt': m['createdAt'] ?? FieldValue.serverTimestamp()};

  // ------------------------------------------------------------- Kimlik

  @override
  Stream<AppUser?> currentUser() => _auth.authStateChanges().asyncExpand((u) {
        if (u == null) return Stream<AppUser?>.value(null);
        return _userDocStream(u);
      });

  Stream<AppUser?> _userDocStream(User u) async* {
    final ref = _c('users').doc(u.uid);
    await for (final snap in ref.snapshots()) {
      if (!snap.exists) {
        // İlk giriş: "onay bekliyor" profili oluştur.
        await ref.set(AppUser(
          uid: u.uid,
          name: u.displayName ?? '',
          email: u.email ?? '',
          photoUrl: u.photoURL,
          phone: u.phoneNumber ?? '',
        ).toMap()
          ..['createdAt'] = FieldValue.serverTimestamp());
        continue;
      }
      yield AppUser.fromMap(snap.id, snap.data()!);
    }
  }

  /// Google Cloud → OAuth "Web client" kimliği (gizli değil). Android'de yerel hesap
  /// seçicinin Firebase için geçerli kimlik jetonu (ID token) üretmesi için gerekir.
  static const _googleServerClientId =
      '476536794721-93hq2q85orv5fgbfmgi1bkvjpli7frj3.apps.googleusercontent.com';
  static Future<void>? _gsiInit;

  bool get _useNativeGoogle => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<void> signInWithGoogle() async {
    final provider = GoogleAuthProvider()..setCustomParameters({'prompt': 'select_account'});
    if (kIsWeb) {
      await _auth.signInWithPopup(provider);
      return;
    }
    if (_useNativeGoogle) {
      // Telefonda kayıtlı Google hesaplarından seçim (Credential Manager) — tarayıcı açılmaz
      try {
        await (_gsiInit ??= GoogleSignIn.instance.initialize(serverClientId: _googleServerClientId));
        final account = await GoogleSignIn.instance.authenticate();
        final idToken = account.authentication.idToken;
        if (idToken == null) throw Exception('Google kimlik jetonu alınamadı');
        await _auth.signInWithCredential(GoogleAuthProvider.credential(idToken: idToken));
        return;
      } on GoogleSignInException catch (e) {
        if (e.code == GoogleSignInExceptionCode.canceled || e.code == GoogleSignInExceptionCode.interrupted) {
          return; // kullanıcı hesap seçiciyi kapattı
        }
        debugPrint('Yerel Google girişi başarısız (${e.code}), tarayıcı ile deneniyor: ${e.description}');
      }
    }
    // Yedek: tarayıcı tabanlı giriş (ör. Google Play hizmetleri olmayan cihazlar, iOS)
    await _auth.signInWithProvider(provider);
  }

  @override
  Future<void> signInWithApple() async {
    final provider = AppleAuthProvider()
      ..addScope('email')
      ..addScope('name');
    if (kIsWeb) {
      await _auth.signInWithPopup(provider);
    } else {
      await _auth.signInWithProvider(provider);
    }
  }

  @override
  Future<void> signOut() async {
    if (_useNativeGoogle && _gsiInit != null) {
      try {
        await GoogleSignIn.instance.signOut(); // bir sonraki girişte hesap seçici yine açılsın
      } catch (_) {}
    }
    await _auth.signOut();
  }

  @override
  Future<void> addFcmToken(String uid, String token) =>
      _c('users').doc(uid).update({'fcmTokens': FieldValue.arrayUnion([token])});

  @override
  Future<void> updateOwnProfile(AppUser user) => _c('users').doc(user.uid).update({
        'name': user.name,
        'phone': user.phone,
        'requestedUnitNo': user.requestedUnitNo,
        'requestedType': user.requestedType.name,
      });

  @override
  Stream<List<AppUser>> users() => _list(_c('users'), AppUser.fromMap);

  @override
  Future<void> approveUser({
    required AppUser user,
    required String unitId,
    required ResidentType type,
    String? existingResidentId,
  }) async {
    final batch = _db.batch();
    final residentRef =
        existingResidentId != null ? _c('residents').doc(existingResidentId) : _c('residents').doc();
    if (existingResidentId != null) {
      batch.update(residentRef, {'uid': user.uid});
    } else {
      batch.set(
        residentRef,
        _withCreated(Resident(
          id: residentRef.id,
          name: user.name,
          phone: user.phone,
          unitId: unitId,
          type: type,
          uid: user.uid,
        ).toMap()),
      );
    }
    batch.update(_c('users').doc(user.uid), {
      'status': UserStatus.approved.name,
      'unitId': unitId,
      'residentId': residentRef.id,
      'residentType': type.name,
    });
    await batch.commit();
  }

  @override
  Future<void> setUserStatus(String uid, UserStatus status) =>
      _c('users').doc(uid).update({'status': status.name});

  @override
  Future<void> setUserRole(String uid, UserRole role) => _c('users').doc(uid).update({'role': role.name});

  @override
  Future<void> updateUserContact(String uid, {required String name, required String phone, ResidentType? residentType}) =>
      _c('users').doc(uid).update({'name': name, 'phone': phone, 'residentType': ?residentType?.name});

  @override
  Future<void> assignUserUnit(String uid, String? unitId) => _c('users').doc(uid).update({'unitId': unitId});

  // ------------------------------------------------------------- Ayarlar & daireler

  @override
  Stream<AppSettings> settings() => _c('settings')
      .doc('app')
      .snapshots()
      .map((s) => s.exists ? AppSettings.fromMap(s.data()!) : const AppSettings());

  @override
  Future<void> saveSettings(AppSettings s) => _c('settings').doc('app').set(s.toMap(), SetOptions(merge: true));

  @override
  Stream<List<Unit>> units() =>
      _list(_c('units'), Unit.fromMap).map((l) => l..sort((a, b) => a.no.compareTo(b.no)));

  @override
  Future<void> saveUnit(Unit u) => _c('units').doc(u.id).set(u.toMap());

  @override
  Future<void> ensureUnits(int count) async {
    final existing = await _c('units').get();
    final ids = existing.docs.map((d) => d.id).toSet();
    final batch = _db.batch();
    var any = false;
    for (var no = 1; no <= count; no++) {
      final id = Unit.idFor(no);
      if (!ids.contains(id)) {
        batch.set(_c('units').doc(id), Unit(id: id, no: no, floor: Unit.floorFor(no)).toMap());
        any = true;
      }
    }
    if (any) await batch.commit();
  }

  // ------------------------------------------------------------- Sakinler

  @override
  Stream<List<Resident>> residents() => _list(_c('residents'), Resident.fromMap);

  @override
  Future<void> saveResident(Resident r) =>
      _c('residents').doc(r.id).set(_withCreated(r.toMap()), SetOptions(merge: true));

  @override
  Future<void> deleteResident(String id) => _c('residents').doc(id).delete();

  // ------------------------------------------------------------- Borç / ödeme

  Query<Map<String, dynamic>> _byUnit(String col, String? unitId) =>
      unitId == null ? _c(col) : _c(col).where('unitId', isEqualTo: unitId);

  @override
  Stream<List<Charge>> charges({String? unitId}) => _list(_byUnit('charges', unitId), Charge.fromMap);

  @override
  Future<void> addCharges(List<Charge> list) async {
    // Firestore batch limiti 500 işlem
    for (var i = 0; i < list.length; i += 400) {
      final batch = _db.batch();
      for (final c in list.skip(i).take(400)) {
        batch.set(_c('charges').doc(c.id), _withCreated(c.toMap()));
      }
      await batch.commit();
    }
  }

  @override
  Future<void> updateCharge(Charge c) => _c('charges').doc(c.id).set(c.toMap(), SetOptions(merge: true));

  @override
  Future<void> deleteCharge(String id) => _c('charges').doc(id).delete();

  @override
  Stream<List<Payment>> payments({String? unitId}) => _list(_byUnit('payments', unitId), Payment.fromMap);

  @override
  Future<void> addPayment(Payment p) => _c('payments').doc(p.id).set(_withCreated(p.toMap()));

  @override
  Future<void> deletePayment(String id) => _c('payments').doc(id).delete();

  // ------------------------------------------------------------- Bildirimler

  @override
  Stream<List<PaymentNotice>> notices({String? unitId}) => _list(_byUnit('notices', unitId), PaymentNotice.fromMap);

  @override
  Future<void> createNotice(PaymentNotice n) => _c('notices').doc(n.id).set(_withCreated(n.toMap()));

  @override
  Future<void> approveNotice(PaymentNotice n, Payment payment) async {
    final batch = _db.batch();
    batch.set(_c('payments').doc(payment.id), _withCreated(payment.toMap()));
    batch.update(_c('notices').doc(n.id), {'status': NoticeStatus.approved.name});
    await batch.commit();
  }

  @override
  Future<void> reopenNotice(String id) => _c('notices').doc(id).update({'status': NoticeStatus.pending.name});

  @override
  Future<void> rejectNotice(String id, String reason) =>
      _c('notices').doc(id).update({'status': NoticeStatus.rejected.name, 'reason': reason});

  // ------------------------------------------------------------- Kasa

  @override
  Stream<List<Expense>> expenses() => _list(_c('expenses'), Expense.fromMap);

  @override
  Future<void> saveExpense(Expense e) => _c('expenses').doc(e.id).set(_withCreated(e.toMap()));

  @override
  Future<void> deleteExpense(String id) => _c('expenses').doc(id).delete();

  @override
  Stream<List<Income>> incomes() => _list(_c('incomes'), Income.fromMap);

  @override
  Future<void> saveIncome(Income i) => _c('incomes').doc(i.id).set(_withCreated(i.toMap()));

  @override
  Future<void> deleteIncome(String id) => _c('incomes').doc(id).delete();

  @override
  Stream<CashSummary?> cashSummary() =>
      _c('settings').doc('cash').snapshots().map((s) => s.exists ? CashSummary.fromMap(s.data()!) : null);

  @override
  Future<void> saveCashSummary(CashSummary s) =>
      _c('settings').doc('cash').set({...s.toMap(), 'updatedAt': FieldValue.serverTimestamp()});

  // ------------------------------------------------------------- İletişim

  @override
  Stream<List<Announcement>> announcements() => _list(_c('announcements'), Announcement.fromMap);

  @override
  Future<void> saveAnnouncement(Announcement a) => _c('announcements').doc(a.id).set(a.toMap());

  @override
  Future<void> deleteAnnouncement(String id) => _c('announcements').doc(id).delete();

  @override
  Stream<List<Poll>> polls() => _list(_c('polls'), Poll.fromMap);

  @override
  Future<void> savePoll(Poll p) => _c('polls').doc(p.id).set(p.toMap());

  @override
  Future<void> deletePoll(String id) async {
    final votes = await _c('polls').doc(id).collection('votes').get();
    final batch = _db.batch();
    for (final v in votes.docs) {
      batch.delete(v.reference);
    }
    batch.delete(_c('polls').doc(id));
    await batch.commit();
  }

  @override
  Stream<List<Vote>> votes(String pollId) => _list(_c('polls').doc(pollId).collection('votes'), Vote.fromMap);

  @override
  Future<void> vote(String pollId, Vote v) => _c('polls').doc(pollId).collection('votes').doc(v.unitId).set(v.toMap());

  // ------------------------------------------------------------- Ajanda

  @override
  Stream<List<TodoTask>> tasks() => _list(_c('tasks'), TodoTask.fromMap);

  @override
  Future<void> saveTask(TodoTask t) => _c('tasks').doc(t.id).set(t.toMap());

  @override
  Future<void> deleteTask(String id) => _c('tasks').doc(id).delete();

  // ------------------------------------------------------------- Ekler

  /// İndirilen dekontlar cihazda tutulur (Firestore okuma trafiğini azaltır)
  final _cache = AttachmentCache.instance;

  @override
  Future<String> uploadAttachment({
    required Uint8List bytes,
    required String name,
    required String mime,
    String? unitId,
  }) async {
    if (bytes.length > maxAttachmentBytes) {
      throw Exception('Dosya çok büyük (en fazla ${maxAttachmentBytes ~/ (1024 * 1024)} MB).');
    }
    final ref = _c('attachments').doc();
    final chunkCount = (bytes.length / attachmentChunkBytes).ceil().clamp(1, 1000);
    // Önce parçalar, en son meta doküman yazılır: meta varsa dosya eksiksizdir.
    for (var i = 0; i < chunkCount; i++) {
      final start = i * attachmentChunkBytes;
      final end = (start + attachmentChunkBytes).clamp(0, bytes.length);
      await ref.collection('chunks').doc('$i').set({
        'data': Blob(Uint8List.sublistView(bytes, start, end)),
        'unitId': unitId,
      });
    }
    await ref.set({
      ...Attachment(id: ref.id, name: name, mime: mime, size: bytes.length, chunkCount: chunkCount, unitId: unitId)
          .toMap(),
      'createdAt': FieldValue.serverTimestamp(),
      'createdBy': _auth.currentUser?.uid,
    });
    // Yükleyen cihaz dosyayı zaten biliyor: tekrar indirmesin
    await _cache.putInfo(Attachment(id: ref.id, name: name, mime: mime, size: bytes.length, chunkCount: chunkCount, unitId: unitId));
    await _cache.putBytes(ref.id, bytes);
    return ref.id;
  }

  @override
  Future<Attachment?> attachmentInfo(String id) async {
    final cached = await _cache.info(id);
    if (cached != null) return cached;
    final s = await _c('attachments').doc(id).get();
    if (!s.exists) return null;
    final a = Attachment.fromMap(s.id, s.data()!);
    await _cache.putInfo(a);
    return a;
  }

  @override
  Future<Uint8List> downloadAttachment(String id) async {
    final cached = await _cache.bytes(id);
    if (cached != null) return cached; // cihazda var → Firestore'a gitme
    final info = await attachmentInfo(id);
    if (info == null) throw Exception('Dosya bulunamadı');
    final b = BytesBuilder(copy: false);
    for (var i = 0; i < info.chunkCount; i++) {
      final s = await _c('attachments').doc(id).collection('chunks').doc('$i').get();
      final blob = s.data()?['data'];
      if (blob is Blob) b.add(blob.bytes);
    }
    final bytes = b.takeBytes();
    if (bytes.length == info.size) await _cache.putBytes(id, bytes); // eksiksizse cihaza kaydet
    return bytes;
  }

  @override
  Future<void> deleteAttachment(String id) async {
    final info = await attachmentInfo(id);
    final batch = _db.batch();
    for (var i = 0; i < (info?.chunkCount ?? 0); i++) {
      batch.delete(_c('attachments').doc(id).collection('chunks').doc('$i'));
    }
    batch.delete(_c('attachments').doc(id));
    await batch.commit();
    await _cache.remove(id);
  }

  @override
  String newId(String collection) => _c(collection).doc().id;
}
