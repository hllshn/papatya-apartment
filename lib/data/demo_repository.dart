import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import '../core/dates.dart';
import '../core/ledger.dart';
import 'models.dart';
import 'repository.dart';

/// Bellek içi gerçekleme. Firebase yapılandırılmadan uygulamayı denemek,
/// ekran görüntüsü almak ve widget testleri için kullanılır. Veriler kalıcı değildir.
class DemoRepository implements Repository {
  DemoRepository({DateTime? now}) : _now = now ?? DateTime.now() {
    _seed();
    _cash.value = CashSummary.from(
      payments: _payments.items.values.toList(),
      incomes: _incomes.items.values.toList(),
      expenses: _expenses.items.values.toList(),
    );
  }

  final DateTime _now;
  final _rnd = Random(7);
  int _seq = 0;

  @override
  bool get isDemo => true;

  final _user = _Value<AppUser?>(null);
  final _settings = _Value<AppSettings>(const AppSettings(managerName: 'Site Yöneticisi', managerPhone: '05551112233'));
  final _users = _Store<AppUser>((e) => e.uid);
  final _units = _Store<Unit>((e) => e.id);
  final _residents = _Store<Resident>((e) => e.id);
  final _charges = _Store<Charge>((e) => e.id);
  final _payments = _Store<Payment>((e) => e.id);
  final _notices = _Store<PaymentNotice>((e) => e.id);
  final _expenses = _Store<Expense>((e) => e.id);
  final _incomes = _Store<Income>((e) => e.id);
  final _cash = _Value<CashSummary?>(null);
  final _announcements = _Store<Announcement>((e) => e.id);
  final _polls = _Store<Poll>((e) => e.id);
  final _votes = <String, _Store<Vote>>{};
  final _tasks = _Store<TodoTask>((e) => e.id);
  final _attachments = <String, (Attachment, Uint8List)>{};

  /// Demo girişinde seçilecek hesaplar
  static const managerUid = 'demo-manager';
  static const residentUid = 'demo-resident';
  static const pendingUid = 'demo-pending';

  void signInAs(String uid) => _user.set(_users.items[uid]);

  // ------------------------------------------------------------- tohum veri

  void _seed() {
    const names = [
      'Ayşe Demir', 'Mehmet Kaya', 'Fatma Şahin', 'Ali Yıldız', 'Zeynep Arslan', 'Mustafa Çelik',
      'Elif Koç', 'Hasan Aydın', 'Emine Öztürk', 'Hüseyin Kurt', 'Hatice Polat', 'İbrahim Doğan',
      'Merve Kılıç', 'Osman Aslan', 'Selin Erdem', 'Burak Güneş',
    ];
    for (var no = 1; no <= 16; no++) {
      final id = Unit.idFor(no);
      _units.put(Unit(id: id, no: no, floor: Unit.floorFor(no), monthlyDues: no % 4 == 0 ? 400000 : null));
      _residents.put(Resident(
        id: 'r$no',
        name: names[no - 1],
        phone: '0532${(no * 1379117 % 10000000).toString().padLeft(7, '0')}',
        unitId: id,
        uid: no == 3 ? residentUid : null,
      ));
    }
    _residents.put(const Resident(id: 'r2t', name: 'Can Yılmaz', phone: '05050631660', unitId: 'd02', type: ResidentType.tenant));

    _users.put(AppUser(uid: managerUid, name: 'Site Yöneticisi', email: 'yonetici@papatya.app',
        phone: '05551112233', role: UserRole.manager, status: UserStatus.approved, unitId: 'd01', residentId: 'r1'));
    _users.put(AppUser(uid: residentUid, name: 'Fatma Şahin', email: 'fatma@example.com', phone: _residents.items['r3']!.phone,
        status: UserStatus.approved, unitId: 'd03', residentId: 'r3', residentType: ResidentType.owner));
    _users.put(AppUser(uid: pendingUid, name: 'Deniz Acar', email: 'deniz@example.com', phone: '05321234567',
        requestedUnitNo: 9, requestedType: ResidentType.tenant, createdAt: _now.subtract(const Duration(hours: 5))));

    // Son 4 ayın aidatları; çoğu daire ödemiş, bazıları gecikmiş
    final s = _settings.value;
    for (var back = 3; back >= 0; back--) {
      final period = periodKey(addMonths(_now, -back));
      for (final c in buildDuesCharges(
          period: period,
          units: _units.items.values.toList(),
          settings: s,
          existingChargeIds: {},
          payerByUnit: duesPayers(_residents.items.values.toList()))) {
        _charges.put(c);
        final unitNo = int.parse(c.unitId.substring(1));
        final debtor = (unitNo == 3 && back <= 1) || (unitNo == 11 && back <= 2) || (unitNo == 7 && back == 0);
        if (!debtor) {
          final payDay = c.issueDate.add(Duration(days: 3 + _rnd.nextInt(20)));
          if (payDay.isBefore(_now)) {
            _payments.put(Payment(
              id: 'p${_seq++}',
              unitId: c.unitId,
              amount: c.amount,
              date: payDay,
              payerName: c.party == ResidentType.tenant ? 'Can Yılmaz' : _residents.items['r$unitNo']!.name,
              party: c.party,
            ));
          }
        }
      }
    }

    final m = DateTime(_now.year, _now.month);
    final pm = addMonths(m, -1);
    for (final e in [
      Expense(id: 'e1', title: 'Ortak alan elektrik faturası', category: 'Elektrik', amount: 185000, date: pm.add(const Duration(days: 12))),
      Expense(id: 'e2', title: 'Merdiven temizliği', category: 'Temizlik', amount: 600000, date: pm.add(const Duration(days: 27))),
      Expense(id: 'e3', title: 'Asansör aylık bakım', category: 'Asansör', amount: 250000, date: m.add(const Duration(days: 4))),
      Expense(id: 'e4', title: 'Ortak alan elektrik faturası', category: 'Elektrik', amount: 172000, date: m.add(const Duration(days: 6))),
      Expense(id: 'e5', title: 'Bina sigortası (DASK + konut)', category: 'Sigorta', amount: 1450000, date: DateTime(_now.year, 2, 15), frequency: ExpenseFrequency.yearly),
      Expense(id: 'e6', title: 'Bina giriş sundurma işi', category: 'Boya & Tadilat', amount: 6500000, date: pm.add(const Duration(days: 25)), frequency: ExpenseFrequency.yearly),
      Expense(id: 'e7', title: 'Asansör yıllık muayene', category: 'Asansör', amount: 320000, date: DateTime(_now.year, 5, 9), frequency: ExpenseFrequency.yearly),
    ]) {
      _expenses.put(e);
    }
    _incomes.put(Income(id: 'i1', title: 'Önceki yönetimden devir', amount: 3516700, date: DateTime(_now.year, 1, 2)));

    _announcements.put(Announcement(id: 'a1', title: 'Asansör Bakımı',
        body: '🛗 Bugün asansörümüzün periyodik aylık bakımı yapılacağı için kısa süreliğine kapalı olacaktır.',
        createdAt: _now.subtract(const Duration(days: 2))));
    _announcements.put(Announcement(id: 'a2', title: 'Temizlik Günü',
        body: '🧹 Cumartesi apartmanımızda genel temizlik yapılacaktır. Lütfen kapı önlerine eşya ve çöp bırakmayınız.',
        createdAt: _now.subtract(const Duration(days: 9))));
    _polls.put(Poll(id: 'po1', question: 'Bina dış cephe boyası bu yıl yapılsın mı?',
        options: const ['Evet, bu yıl yapılsın', 'Hayır, gelecek yıla kalsın'], createdAt: _now.subtract(const Duration(days: 1))));
    _votesFor('po1').put(const Vote(unitId: 'd05', option: 0, uid: 'x'));
    _votesFor('po1').put(const Vote(unitId: 'd08', option: 0, uid: 'y'));
    _votesFor('po1').put(const Vote(unitId: 'd12', option: 1, uid: 'z'));
    _tasks.put(TodoTask(id: 't1', title: 'Bina içi boyanacak', createdAt: _now));
    _tasks.put(TodoTask(id: 't2', title: 'Bina sundurma yapılacak', done: true, createdAt: _now));
    _notices.put(PaymentNotice(id: 'n1', unitId: 'd11', uid: 'x', senderName: 'Hatice Polat', amount: 350000,
        date: _now.subtract(const Duration(days: 1)), note: 'Ekim aidatı', createdAt: _now));
    _seedReceipts();
  }

  static final _samplePng = Uint8List.fromList(const [
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01,
    0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x44, 0x41,
    0x54, 0x78, 0x9C, 0x63, 0xF8, 0xCF, 0xC0, 0xF0, 0x1F, 0x00, 0x05, 0x00, 0x01, 0xFF, 0x89, 0x99, 0x3D, 0x1D, 0x00, 0x00,
    0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
  ]);

  String _demoAttachment(String name, {String? unitId, String mime = 'image/png', DateTime? at}) {
    final id = 'att_${_attachments.length + 1}';
    _attachments[id] = (
      Attachment(id: id, name: name, mime: mime, size: _samplePng.length, chunkCount: 1, unitId: unitId, createdAt: at ?? _now),
      _samplePng,
    );
    return id;
  }

  void _seedReceipts() {
    final e3 = _expenses.items['e3']!;
    _expenses.put(Expense.fromMap(e3.id, {...e3.toMap(), 'attachmentIds': [_demoAttachment('asansor-bakim-faturasi.png', at: e3.date)]}));
    final e6 = _expenses.items['e6']!;
    _expenses.put(Expense.fromMap(e6.id, {
      ...e6.toMap(),
      'attachmentIds': [_demoAttachment('sundurma-fatura.pdf', mime: 'application/pdf', at: e6.date), _demoAttachment('sundurma-foto.png', at: e6.date)],
    }));
    final pay = _payments.items.values.where((p) => p.unitId == 'd05').first;
    _payments.put(Payment.fromMap(pay.id, {...pay.toMap(), 'note': 'Havale dekontu', 'attachmentIds': [_demoAttachment('dekont-d5.png', unitId: 'd05', at: pay.date)]}));
    final n1 = _notices.items['n1']!;
    _notices.put(PaymentNotice.fromMap(n1.id, {...n1.toMap(), 'attachmentIds': [_demoAttachment('ekim-aidat-dekont.png', unitId: 'd11')]}));
  }

  _Store<Vote> _votesFor(String pollId) => _votes.putIfAbsent(pollId, () => _Store<Vote>((e) => e.unitId));

  // ------------------------------------------------------------- Kimlik

  @override
  Stream<AppUser?> currentUser() => _user.stream;

  @override
  Future<void> signInWithGoogle() async => signInAs(managerUid);

  @override
  Future<void> signInWithApple() async => signInAs(managerUid);

  @override
  Future<void> signOut() async => _user.set(null);

  @override
  Future<void> addFcmToken(String uid, String token) async {}

  @override
  Future<void> updateOwnProfile(AppUser user) async {
    _users.put(user);
    if (_user.value?.uid == user.uid) _user.set(user);
  }

  @override
  Stream<List<AppUser>> users() => _users.stream;

  @override
  Future<void> approveUser({required AppUser user, required String unitId, required ResidentType type, String? existingResidentId}) async {
    final rid = existingResidentId ?? newId('residents');
    if (existingResidentId != null) {
      _residents.put(_residents.items[rid]!.copyWith(uid: user.uid));
    } else {
      _residents.put(Resident(id: rid, name: user.name, phone: user.phone, unitId: unitId, type: type, uid: user.uid));
    }
    final updated = user.copyWith(status: UserStatus.approved, unitId: unitId, residentId: rid, residentType: type);
    _users.put(updated);
    if (_user.value?.uid == user.uid) _user.set(updated);
  }

  @override
  Future<void> setUserStatus(String uid, UserStatus status) async => _users.put(_users.items[uid]!.copyWith(status: status));

  @override
  Future<void> setUserRole(String uid, UserRole role) async => _users.put(_users.items[uid]!.copyWith(role: role));

  @override
  Future<void> updateUserContact(String uid, {required String name, required String phone, ResidentType? residentType}) async {
    final u = _users.items[uid];
    if (u == null) return;
    final updated = u.copyWith(name: name, phone: phone, residentType: residentType);
    _users.put(updated);
    if (_user.value?.uid == uid) _user.set(updated);
  }

  @override
  Future<void> assignUserUnit(String uid, String? unitId) async {
    final u = _users.items[uid];
    if (u == null) return;
    final updated = AppUser.fromMap(uid, {...u.toMap(), 'unitId': unitId});
    _users.put(updated);
    if (_user.value?.uid == uid) _user.set(updated);
  }

  // ------------------------------------------------------------- Ayarlar & daireler

  @override
  Stream<AppSettings> settings() => _settings.stream;
  @override
  Future<void> saveSettings(AppSettings s) async => _settings.set(s);
  @override
  Stream<List<Unit>> units() => _units.stream.map((l) => l..sort((a, b) => a.no.compareTo(b.no)));
  @override
  Future<void> saveUnit(Unit u) async => _units.put(u);
  @override
  Future<void> ensureUnits(int count) async {}

  @override
  Stream<List<Resident>> residents() => _residents.stream;
  @override
  Future<void> saveResident(Resident r) async => _residents.put(r);
  @override
  Future<void> deleteResident(String id) async => _residents.remove(id);

  // ------------------------------------------------------------- Borç / ödeme

  @override
  Stream<List<Charge>> charges({String? unitId}) => _charges.where(unitId == null ? null : (c) => c.unitId == unitId);
  @override
  Future<void> addCharges(List<Charge> list) async => list.forEach(_charges.put);
  @override
  Future<void> updateCharge(Charge c) async => _charges.put(c);
  @override
  Future<void> deleteCharge(String id) async => _charges.remove(id);
  @override
  Stream<List<Payment>> payments({String? unitId}) => _payments.where(unitId == null ? null : (p) => p.unitId == unitId);
  @override
  Future<void> addPayment(Payment p) async => _payments.put(p);
  @override
  Future<void> deletePayment(String id) async => _payments.remove(id);

  @override
  Stream<List<PaymentNotice>> notices({String? unitId}) => _notices.where(unitId == null ? null : (n) => n.unitId == unitId);
  @override
  Future<void> createNotice(PaymentNotice n) async => _notices.put(n);
  @override
  Future<void> approveNotice(PaymentNotice n, Payment payment) async {
    _payments.put(payment);
    _notices.put(PaymentNotice.fromMap(n.id, {...n.toMap(), 'status': NoticeStatus.approved.name}));
  }

  @override
  Future<void> reopenNotice(String id) async {
    final n = _notices.items[id];
    if (n == null) return;
    _notices.put(PaymentNotice.fromMap(id, {...n.toMap(), 'status': NoticeStatus.pending.name}));
  }

  @override
  Future<void> rejectNotice(String id, String reason) async {
    final n = _notices.items[id]!;
    _notices.put(PaymentNotice.fromMap(id, {...n.toMap(), 'status': NoticeStatus.rejected.name, 'reason': reason}));
  }

  // ------------------------------------------------------------- Kasa

  @override
  Stream<List<Expense>> expenses() => _expenses.stream;
  @override
  Future<void> saveExpense(Expense e) async => _expenses.put(e);
  @override
  Future<void> deleteExpense(String id) async => _expenses.remove(id);
  @override
  Stream<List<Income>> incomes() => _incomes.stream;
  @override
  Future<void> saveIncome(Income i) async => _incomes.put(i);
  @override
  Future<void> deleteIncome(String id) async => _incomes.remove(id);
  @override
  Stream<CashSummary?> cashSummary() => _cash.stream;
  @override
  Future<void> saveCashSummary(CashSummary s) async => _cash.set(s);

  // ------------------------------------------------------------- İletişim

  @override
  Stream<List<Announcement>> announcements() => _announcements.stream;
  @override
  Future<void> saveAnnouncement(Announcement a) async => _announcements.put(a);
  @override
  Future<void> deleteAnnouncement(String id) async => _announcements.remove(id);
  @override
  Stream<List<Poll>> polls() => _polls.stream;
  @override
  Future<void> savePoll(Poll p) async => _polls.put(p);
  @override
  Future<void> deletePoll(String id) async => _polls.remove(id);
  @override
  Stream<List<Vote>> votes(String pollId) => _votesFor(pollId).stream;
  @override
  Future<void> vote(String pollId, Vote v) async => _votesFor(pollId).put(v);

  @override
  Stream<List<TodoTask>> tasks() => _tasks.stream;
  @override
  Future<void> saveTask(TodoTask t) async => _tasks.put(t);
  @override
  Future<void> deleteTask(String id) async => _tasks.remove(id);

  // ------------------------------------------------------------- Ekler

  @override
  Future<String> uploadAttachment({required Uint8List bytes, required String name, required String mime, String? unitId}) async {
    if (bytes.length > maxAttachmentBytes) throw Exception('Dosya çok büyük');
    final id = newId('attachments');
    _attachments[id] = (
      Attachment(id: id, name: name, mime: mime, size: bytes.length, chunkCount: 1, unitId: unitId, createdAt: DateTime.now()),
      bytes,
    );
    return id;
  }

  @override
  Future<Attachment?> attachmentInfo(String id) async => _attachments[id]?.$1;
  @override
  Future<Uint8List> downloadAttachment(String id) async => _attachments[id]?.$2 ?? Uint8List(0);
  @override
  Future<void> deleteAttachment(String id) async => _attachments.remove(id);

  @override
  String newId(String collection) => '${collection}_${DateTime.now().microsecondsSinceEpoch}_${_seq++}';
}

class _Value<T> {
  _Value(this.value);
  T value;
  final _ctrl = StreamController<T>.broadcast();
  void set(T v) {
    value = v;
    _ctrl.add(v);
  }

  Stream<T> get stream async* {
    yield value;
    yield* _ctrl.stream;
  }
}

class _Store<T> {
  _Store(this.key);
  final String Function(T) key;
  final items = <String, T>{};
  final _ctrl = StreamController<void>.broadcast();

  void put(T e) {
    items[key(e)] = e;
    _ctrl.add(null);
  }

  void remove(String id) {
    items.remove(id);
    _ctrl.add(null);
  }

  Stream<List<T>> where(bool Function(T)? test) async* {
    List<T> snap() => items.values.where((e) => test == null || test(e)).toList();
    yield snap();
    await for (final _ in _ctrl.stream) {
      yield snap();
    }
  }

  Stream<List<T>> get stream => where(null);
}
