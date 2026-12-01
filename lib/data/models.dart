/// Uygulamanın alan modelleri. Firestore'a bağımlı değildir;
/// `toMap`/`fromMap` içinde tarih alanları [DateTime] olarak tutulur,
/// Firestore katmanı Timestamp dönüşümünü kendisi yapar.
library;

DateTime? readDate(dynamic v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  if (v is int) return DateTime.fromMillisecondsSinceEpoch(v);
  if (v is String) return DateTime.tryParse(v);
  try {
    return (v as dynamic).toDate() as DateTime; // Firestore Timestamp
  } catch (_) {
    return null;
  }
}

int readInt(dynamic v, [int fallback = 0]) => v is num ? v.round() : fallback;
List<String> readStrings(dynamic v) => v is List ? v.map((e) => e.toString()).toList() : const [];

// ---------------------------------------------------------------- Kullanıcı

enum UserRole { resident, manager }

enum UserStatus { pending, approved, rejected }

enum ResidentType { owner, tenant }

extension ResidentTypeLabel on ResidentType {
  String get label => this == ResidentType.owner ? 'Malik' : 'Kiracı';
}

T _enum<T extends Enum>(List<T> values, dynamic name, T fallback) =>
    values.firstWhere((e) => e.name == name, orElse: () => fallback);

T? _enumOrNull<T extends Enum>(List<T> values, dynamic name) {
  for (final e in values) {
    if (e.name == name) return e;
  }
  return null;
}

/// Borcun / ödemenin tarafı için etiket: null → "Ortak" (daire geneli)
String partyLabel(ResidentType? p) => p == null ? 'Ortak' : p.label;

/// Uygulamaya Google/Apple ile giriş yapan hesap.
class AppUser {
  final String uid;
  final String name;
  final String email;
  final String? photoUrl;
  final String phone;
  final UserRole role;
  final UserStatus status;
  final String? unitId;
  final String? residentId;

  /// Kayıt sırasında kullanıcının beyan ettiği daire / tip (yöneticiye yardımcı olur)
  final int? requestedUnitNo;
  final ResidentType requestedType;

  /// Dairedeki rolü (onayda yönetici belirler). null → eski kayıt, tüm daire borcunu görür.
  final ResidentType? residentType;
  final DateTime? createdAt;

  const AppUser({
    required this.uid,
    required this.name,
    required this.email,
    this.photoUrl,
    this.phone = '',
    this.role = UserRole.resident,
    this.status = UserStatus.pending,
    this.unitId,
    this.residentId,
    this.requestedUnitNo,
    this.requestedType = ResidentType.owner,
    this.residentType,
    this.createdAt,
  });

  bool get isManager => role == UserRole.manager && status == UserStatus.approved;
  bool get isApproved => status == UserStatus.approved;
  bool get canSeeOwnUnit => isApproved && unitId != null;

  factory AppUser.fromMap(String id, Map<String, dynamic> m) => AppUser(
        uid: id,
        name: m['name'] ?? '',
        email: m['email'] ?? '',
        photoUrl: m['photoUrl'],
        phone: m['phone'] ?? '',
        role: _enum(UserRole.values, m['role'], UserRole.resident),
        status: _enum(UserStatus.values, m['status'], UserStatus.pending),
        unitId: m['unitId'],
        residentId: m['residentId'],
        requestedUnitNo: m['requestedUnitNo'] is num ? (m['requestedUnitNo'] as num).toInt() : null,
        requestedType: _enum(ResidentType.values, m['requestedType'], ResidentType.owner),
        residentType: _enumOrNull(ResidentType.values, m['residentType']),
        createdAt: readDate(m['createdAt']),
      );

  Map<String, dynamic> toMap() => {
        'name': name,
        'email': email,
        'photoUrl': photoUrl,
        'phone': phone,
        'role': role.name,
        'status': status.name,
        'unitId': unitId,
        'residentId': residentId,
        'requestedUnitNo': requestedUnitNo,
        'requestedType': requestedType.name,
        'residentType': residentType?.name,
        'createdAt': createdAt,
      };

  AppUser copyWith({
    String? name,
    String? phone,
    UserRole? role,
    UserStatus? status,
    String? unitId,
    String? residentId,
    int? requestedUnitNo,
    ResidentType? requestedType,
    ResidentType? residentType,
  }) =>
      AppUser(
        uid: uid,
        name: name ?? this.name,
        email: email,
        photoUrl: photoUrl,
        phone: phone ?? this.phone,
        role: role ?? this.role,
        status: status ?? this.status,
        unitId: unitId ?? this.unitId,
        residentId: residentId ?? this.residentId,
        requestedUnitNo: requestedUnitNo ?? this.requestedUnitNo,
        requestedType: requestedType ?? this.requestedType,
        residentType: residentType ?? this.residentType,
        createdAt: createdAt,
      );
}

// ---------------------------------------------------------------- Daire

class Unit {
  final String id; // d01..d16
  final int no;
  final int floor;

  /// Daireye özel aidat (kuruş). null ise ayarlardaki varsayılan kullanılır.
  final int? monthlyDues;
  final bool duesEnabled;
  final String note;

  const Unit({
    required this.id,
    required this.no,
    required this.floor,
    this.monthlyDues,
    this.duesEnabled = true,
    this.note = '',
  });

  static String idFor(int no) => 'd${no.toString().padLeft(2, '0')}';

  /// 8 kat × 2 daire: 1-2 → 1. kat, 3-4 → 2. kat ...
  static int floorFor(int no) => (no - 1) ~/ 2 + 1;

  int duesAmount(AppSettings s) => monthlyDues ?? s.defaultDues;

  factory Unit.fromMap(String id, Map<String, dynamic> m) => Unit(
        id: id,
        no: readInt(m['no']),
        floor: readInt(m['floor']),
        monthlyDues: m['monthlyDues'] is num ? (m['monthlyDues'] as num).round() : null,
        duesEnabled: m['duesEnabled'] ?? true,
        note: m['note'] ?? '',
      );

  Map<String, dynamic> toMap() => {
        'no': no,
        'floor': floor,
        'monthlyDues': monthlyDues,
        'duesEnabled': duesEnabled,
        'note': note,
      };

  Unit copyWith({int? monthlyDues, bool clearDues = false, bool? duesEnabled, String? note}) => Unit(
        id: id,
        no: no,
        floor: floor,
        monthlyDues: clearDues ? null : (monthlyDues ?? this.monthlyDues),
        duesEnabled: duesEnabled ?? this.duesEnabled,
        note: note ?? this.note,
      );
}

// ---------------------------------------------------------------- Sakin (kişi kaydı)

/// Yöneticinin eklediği kat maliki / kiracı kaydı. Uygulama hesabı olmasa da tutulur.
class Resident {
  final String id;
  final String name;
  final String phone;
  final String unitId;
  final ResidentType type;
  final bool active;
  final String? uid; // bağlı uygulama hesabı
  final String note;
  final DateTime? moveInDate;
  final DateTime? moveOutDate; // ayrıldıysa ayrılış tarihi

  const Resident({
    required this.id,
    required this.name,
    required this.phone,
    required this.unitId,
    this.type = ResidentType.owner,
    this.active = true,
    this.uid,
    this.note = '',
    this.moveInDate,
    this.moveOutDate,
  });

  bool get hasLeft => !active;

  factory Resident.fromMap(String id, Map<String, dynamic> m) => Resident(
        id: id,
        name: m['name'] ?? '',
        phone: m['phone'] ?? '',
        unitId: m['unitId'] ?? '',
        type: _enum(ResidentType.values, m['type'], ResidentType.owner),
        active: m['active'] ?? true,
        uid: m['uid'],
        note: m['note'] ?? '',
        moveInDate: readDate(m['moveInDate']),
        moveOutDate: readDate(m['moveOutDate']),
      );

  Map<String, dynamic> toMap() => {
        'name': name,
        'phone': phone,
        'unitId': unitId,
        'type': type.name,
        'active': active,
        'uid': uid,
        'note': note,
        'moveInDate': moveInDate,
        'moveOutDate': moveOutDate,
      };

  Resident copyWith({String? uid, bool? active, DateTime? moveOutDate, bool clearMoveOut = false}) => Resident(
        id: id,
        name: name,
        phone: phone,
        unitId: unitId,
        type: type,
        active: active ?? this.active,
        uid: uid ?? this.uid,
        note: note,
        moveInDate: moveInDate,
        moveOutDate: clearMoveOut ? null : (moveOutDate ?? this.moveOutDate),
      );
}

// ---------------------------------------------------------------- Borç (tahakkuk)

enum ChargeKind { dues, extra, other }

extension ChargeKindLabel on ChargeKind {
  String get label => switch (this) {
        ChargeKind.dues => 'Aidat',
        ChargeKind.extra => 'Ek Ödeme',
        ChargeKind.other => 'Diğer Borç',
      };

  /// Bu borç hangi ödeme kalemine girer (aidat / demirbaş & diğer)
  PaymentTarget get target => this == ChargeKind.dues ? PaymentTarget.dues : PaymentTarget.other;
}

/// Ödemenin hangi borç kalemine sayılacağı. Aidat ile demirbaş/ek ödemeler ayrı hesaplardır:
/// aidat ödemesi demirbaş borcunu düşmez, tersi de geçerli.
enum PaymentTarget { dues, other }

extension PaymentTargetLabel on PaymentTarget {
  String get label => this == PaymentTarget.dues ? 'Aidat' : 'Demirbaş / Ek Ödeme';
}

class Charge {
  final String id;
  final String unitId;
  final ChargeKind kind;
  final String? period; // aidat ise "2026-10"
  final String title;
  final int amount; // kuruş
  final DateTime issueDate;
  final DateTime dueDate;
  final bool interestFree;

  /// Borcun sorumlusu: malik / kiracı. null → ortak (daire geneli, eski kayıtlar)
  final ResidentType? party;
  final DateTime? createdAt;

  const Charge({
    required this.id,
    required this.unitId,
    required this.kind,
    this.period,
    required this.title,
    required this.amount,
    required this.issueDate,
    required this.dueDate,
    this.interestFree = false,
    this.party,
    this.createdAt,
  });

  /// Aidat tahakkukları için deterministik kimlik: aynı ay iki kez oluşturulamaz.
  static String duesId(String unitId, String period) => 'dues_${unitId}_$period';

  factory Charge.fromMap(String id, Map<String, dynamic> m) => Charge(
        id: id,
        unitId: m['unitId'] ?? '',
        kind: _enum(ChargeKind.values, m['kind'], ChargeKind.other),
        period: m['period'],
        title: m['title'] ?? '',
        amount: readInt(m['amount']),
        issueDate: readDate(m['issueDate']) ?? DateTime.now(),
        dueDate: readDate(m['dueDate']) ?? DateTime.now(),
        interestFree: m['interestFree'] ?? false,
        party: _enumOrNull(ResidentType.values, m['party']),
        createdAt: readDate(m['createdAt']),
      );

  Map<String, dynamic> toMap() => {
        'unitId': unitId,
        'kind': kind.name,
        'period': period,
        'title': title,
        'amount': amount,
        'issueDate': issueDate,
        'dueDate': dueDate,
        'interestFree': interestFree,
        'party': party?.name,
        'createdAt': createdAt,
      };

  Charge copyWith({bool? interestFree, ResidentType? party, bool clearParty = false}) => Charge(
        id: id,
        unitId: unitId,
        kind: kind,
        period: period,
        title: title,
        amount: amount,
        issueDate: issueDate,
        dueDate: dueDate,
        interestFree: interestFree ?? this.interestFree,
        party: clearParty ? null : (party ?? this.party),
        createdAt: createdAt,
      );
}

// ---------------------------------------------------------------- Ödeme (tahsilat)

enum PaymentMethod { bank, cash, waiver }

extension PaymentMethodLabel on PaymentMethod {
  String get label => switch (this) {
        PaymentMethod.bank => 'Havale/EFT',
        PaymentMethod.cash => 'Nakit',
        PaymentMethod.waiver => 'Borç Silme / İndirim',
      };

  /// Borç silme kasaya giriş sayılmaz.
  bool get countsAsIncome => this != PaymentMethod.waiver;
}

class Payment {
  final String id;
  final String unitId;
  final int amount;
  final DateTime date;
  final PaymentMethod method;
  final String payerName;
  final String note;
  final List<String> attachmentIds;
  final String? noticeId;

  /// Hangi kaleme sayılır. null → eski kayıt: önce aidat, sonra diğer borçlar
  final PaymentTarget? target;

  /// Ödeyen taraf: malik / kiracı. null → ortak (daire geneli, eski kayıtlar)
  final ResidentType? party;
  final DateTime? createdAt;

  const Payment({
    required this.id,
    required this.unitId,
    required this.amount,
    required this.date,
    this.method = PaymentMethod.bank,
    this.payerName = '',
    this.note = '',
    this.attachmentIds = const [],
    this.noticeId,
    this.target,
    this.party,
    this.createdAt,
  });

  factory Payment.fromMap(String id, Map<String, dynamic> m) => Payment(
        id: id,
        unitId: m['unitId'] ?? '',
        amount: readInt(m['amount']),
        date: readDate(m['date']) ?? DateTime.now(),
        method: _enum(PaymentMethod.values, m['method'], PaymentMethod.bank),
        payerName: m['payerName'] ?? '',
        note: m['note'] ?? '',
        attachmentIds: readStrings(m['attachmentIds']),
        noticeId: m['noticeId'],
        target: _enumOrNull(PaymentTarget.values, m['target']),
        party: _enumOrNull(ResidentType.values, m['party']),
        createdAt: readDate(m['createdAt']),
      );

  Map<String, dynamic> toMap() => {
        'unitId': unitId,
        'amount': amount,
        'date': date,
        'method': method.name,
        'payerName': payerName,
        'note': note,
        'attachmentIds': attachmentIds,
        'noticeId': noticeId,
        'target': target?.name,
        'party': party?.name,
        'createdAt': createdAt,
      };
}

// ---------------------------------------------------------------- Gider / Gelir

enum ExpenseFrequency { monthly, yearly }

extension ExpenseFrequencyLabel on ExpenseFrequency {
  String get label => this == ExpenseFrequency.monthly ? 'Aylık' : 'Yıllık';
}

const expenseCategories = [
  'Elektrik', 'Su', 'Doğalgaz', 'Temizlik', 'Asansör', 'Bakım & Onarım',
  'Sigorta', 'Kapıcı / Personel', 'Bahçe', 'Boya & Tadilat', 'Vergi & Harç', 'Diğer',
];

class Expense {
  final String id;
  final String title;
  final String category;
  final int amount;
  final DateTime date;
  final ExpenseFrequency frequency;
  final String note;
  final List<String> attachmentIds;
  final DateTime? createdAt;

  const Expense({
    required this.id,
    required this.title,
    required this.category,
    required this.amount,
    required this.date,
    this.frequency = ExpenseFrequency.monthly,
    this.note = '',
    this.attachmentIds = const [],
    this.createdAt,
  });

  factory Expense.fromMap(String id, Map<String, dynamic> m) => Expense(
        id: id,
        title: m['title'] ?? '',
        category: m['category'] ?? 'Diğer',
        amount: readInt(m['amount']),
        date: readDate(m['date']) ?? DateTime.now(),
        frequency: _enum(ExpenseFrequency.values, m['frequency'], ExpenseFrequency.monthly),
        note: m['note'] ?? '',
        attachmentIds: readStrings(m['attachmentIds']),
        createdAt: readDate(m['createdAt']),
      );

  Map<String, dynamic> toMap() => {
        'title': title,
        'category': category,
        'amount': amount,
        'date': date,
        'frequency': frequency.name,
        'note': note,
        'attachmentIds': attachmentIds,
        'createdAt': createdAt,
      };
}

/// Aidat dışı kasa geliri (faiz geliri, kira, devir vb.)
class Income {
  final String id;
  final String title;
  final int amount;
  final DateTime date;
  final String note;
  final List<String> attachmentIds;
  final DateTime? createdAt;

  const Income({
    required this.id,
    required this.title,
    required this.amount,
    required this.date,
    this.note = '',
    this.attachmentIds = const [],
    this.createdAt,
  });

  factory Income.fromMap(String id, Map<String, dynamic> m) => Income(
        id: id,
        title: m['title'] ?? '',
        amount: readInt(m['amount']),
        date: readDate(m['date']) ?? DateTime.now(),
        note: m['note'] ?? '',
        attachmentIds: readStrings(m['attachmentIds']),
        createdAt: readDate(m['createdAt']),
      );

  Map<String, dynamic> toMap() => {
        'title': title,
        'amount': amount,
        'date': date,
        'note': note,
        'attachmentIds': attachmentIds,
        'createdAt': createdAt,
      };
}

/// Sakinlere açık kasa özeti: bakiye + aylık gelir/gider toplamları.
/// Daire bazında ödeme içermez (gizlilik). Yönetici uygulaması günceller.
class CashSummary {
  final int balance;
  final Map<String, int> income; // dönem ('2026-11') → toplam gelir (kuruş)
  final Map<String, int> expense; // dönem → toplam gider (kuruş)

  const CashSummary({required this.balance, this.income = const {}, this.expense = const {}});

  factory CashSummary.from({required List<Payment> payments, required List<Income> incomes, required List<Expense> expenses}) {
    String key(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';
    final inc = <String, int>{}, exp = <String, int>{};
    var balance = 0;
    for (final p in payments.where((p) => p.method.countsAsIncome)) {
      inc[key(p.date)] = (inc[key(p.date)] ?? 0) + p.amount;
      balance += p.amount;
    }
    for (final i in incomes) {
      inc[key(i.date)] = (inc[key(i.date)] ?? 0) + i.amount;
      balance += i.amount;
    }
    for (final e in expenses) {
      exp[key(e.date)] = (exp[key(e.date)] ?? 0) + e.amount;
      balance -= e.amount;
    }
    return CashSummary(balance: balance, income: inc, expense: exp);
  }

  static Map<String, int> _ints(dynamic m) => {for (final e in ((m as Map?) ?? const {}).entries) '${e.key}': readInt(e.value)};

  factory CashSummary.fromMap(Map<String, dynamic> m) =>
      CashSummary(balance: readInt(m['balance']), income: _ints(m['income']), expense: _ints(m['expense']));

  Map<String, dynamic> toMap() => {'balance': balance, 'income': income, 'expense': expense};

  static bool _same(Map<String, int> a, Map<String, int> b) => a.length == b.length && a.entries.every((e) => b[e.key] == e.value);

  @override
  bool operator ==(Object other) =>
      other is CashSummary && other.balance == balance && _same(other.income, income) && _same(other.expense, expense);

  @override
  int get hashCode => Object.hash(balance, income.length, expense.length);
}

// ---------------------------------------------------------------- Ödeme bildirimi

enum NoticeStatus { pending, approved, rejected }

/// Sakinin "ödedim" bildirimi (dekontlu). Yönetici onaylayınca ödemeye dönüşür.
class PaymentNotice {
  final String id;
  final String unitId;
  final String uid;
  final String senderName;
  final int amount;
  final DateTime date;
  final String note;
  final List<String> attachmentIds;
  final NoticeStatus status;
  final String reason;
  final PaymentTarget? target;
  final DateTime? createdAt;

  const PaymentNotice({
    required this.id,
    required this.unitId,
    required this.uid,
    required this.senderName,
    required this.amount,
    required this.date,
    this.note = '',
    this.attachmentIds = const [],
    this.status = NoticeStatus.pending,
    this.reason = '',
    this.target,
    this.createdAt,
  });

  factory PaymentNotice.fromMap(String id, Map<String, dynamic> m) => PaymentNotice(
        id: id,
        unitId: m['unitId'] ?? '',
        uid: m['uid'] ?? '',
        senderName: m['senderName'] ?? '',
        amount: readInt(m['amount']),
        date: readDate(m['date']) ?? DateTime.now(),
        note: m['note'] ?? '',
        attachmentIds: readStrings(m['attachmentIds']),
        status: _enum(NoticeStatus.values, m['status'], NoticeStatus.pending),
        reason: m['reason'] ?? '',
        target: _enumOrNull(PaymentTarget.values, m['target']),
        createdAt: readDate(m['createdAt']),
      );

  Map<String, dynamic> toMap() => {
        'unitId': unitId,
        'uid': uid,
        'senderName': senderName,
        'amount': amount,
        'date': date,
        'note': note,
        'attachmentIds': attachmentIds,
        'status': status.name,
        'reason': reason,
        'target': target?.name,
        'createdAt': createdAt,
      };
}

// ---------------------------------------------------------------- Duyuru / Oylama / Görev

class Announcement {
  final String id;
  final String title;
  final String body;
  final DateTime createdAt;
  final List<String> attachmentIds;

  const Announcement({
    required this.id,
    required this.title,
    required this.body,
    required this.createdAt,
    this.attachmentIds = const [],
  });

  factory Announcement.fromMap(String id, Map<String, dynamic> m) => Announcement(
        id: id,
        title: m['title'] ?? '',
        body: m['body'] ?? '',
        createdAt: readDate(m['createdAt']) ?? DateTime.now(),
        attachmentIds: readStrings(m['attachmentIds']),
      );

  Map<String, dynamic> toMap() => {
        'title': title,
        'body': body,
        'createdAt': createdAt,
        'attachmentIds': attachmentIds,
      };
}

class Poll {
  final String id;
  final String question;
  final List<String> options;
  final DateTime createdAt;
  final bool closed;

  const Poll({
    required this.id,
    required this.question,
    required this.options,
    required this.createdAt,
    this.closed = false,
  });

  factory Poll.fromMap(String id, Map<String, dynamic> m) => Poll(
        id: id,
        question: m['question'] ?? '',
        options: readStrings(m['options']),
        createdAt: readDate(m['createdAt']) ?? DateTime.now(),
        closed: m['closed'] ?? false,
      );

  Map<String, dynamic> toMap() => {
        'question': question,
        'options': options,
        'createdAt': createdAt,
        'closed': closed,
      };
}

/// Her daire bir oy kullanır (doküman kimliği = unitId).
class Vote {
  final String unitId;
  final int option;
  final String uid;

  const Vote({required this.unitId, required this.option, required this.uid});

  factory Vote.fromMap(String id, Map<String, dynamic> m) =>
      Vote(unitId: id, option: readInt(m['option']), uid: m['uid'] ?? '');

  Map<String, dynamic> toMap() => {'option': option, 'uid': uid};
}

class TodoTask {
  final String id;
  final String title;
  final bool done;
  final DateTime createdAt;

  const TodoTask({required this.id, required this.title, this.done = false, required this.createdAt});

  factory TodoTask.fromMap(String id, Map<String, dynamic> m) => TodoTask(
        id: id,
        title: m['title'] ?? '',
        done: m['done'] ?? false,
        createdAt: readDate(m['createdAt']) ?? DateTime.now(),
      );

  Map<String, dynamic> toMap() => {'title': title, 'done': done, 'createdAt': createdAt};
}

// ---------------------------------------------------------------- Ek (dekont/belge)

class Attachment {
  final String id;
  final String name;
  final String mime;
  final int size;
  final int chunkCount;

  /// null → herkese açık (gider dekontu). Dolu → sadece o daire + yönetici.
  final String? unitId;
  final DateTime? createdAt;

  const Attachment({
    required this.id,
    required this.name,
    required this.mime,
    required this.size,
    required this.chunkCount,
    this.unitId,
    this.createdAt,
  });

  bool get isImage => mime.startsWith('image/');
  bool get isPdf => mime == 'application/pdf';

  factory Attachment.fromMap(String id, Map<String, dynamic> m) => Attachment(
        id: id,
        name: m['name'] ?? 'dosya',
        mime: m['mime'] ?? 'application/octet-stream',
        size: readInt(m['size']),
        chunkCount: readInt(m['chunkCount'], 1),
        unitId: m['unitId'],
        createdAt: readDate(m['createdAt']),
      );

  Map<String, dynamic> toMap() => {
        'name': name,
        'mime': mime,
        'size': size,
        'chunkCount': chunkCount,
        'unitId': unitId,
        'createdAt': createdAt,
      };
}

// ---------------------------------------------------------------- Ayarlar

class AppSettings {
  final String buildingName;
  final int unitCount;
  final String bankName;
  final String accountName;
  final String iban;
  final int defaultDues; // kuruş
  final int paymentTermDays; // aidat kesiminden sonra kaç gün içinde ödenmeli
  final bool interestEnabled;
  final double monthlyInterestRate; // 0.05 = aylık %5 (KMK md.20)
  final bool autoDues; // her ay aidatları otomatik oluştur
  final bool autoReminders; // sunucudan otomatik borç hatırlatma bildirimi
  final bool managerDuesExempt; // yöneticinin oturduğu daireye aylık aidat yazılmaz
  final String welcomeTemplate; // boş → varsayılan metin
  final String farewellTemplate; // boş → varsayılan metin
  final String managerName;
  final String managerPhone;
  final String? lastAutoDuesPeriod; // otomatik aidatın en son üretildiği dönem (silinen aidat tekrar üretilmesin)

  const AppSettings({
    this.buildingName = 'Papatya Apartmanı',
    this.unitCount = 16,
    this.bankName = 'Türkiye İş Bankası',
    this.accountName = 'Papatya Apartmanı Kat Malikleri Yönetim Kurulu Başkanlığı',
    this.iban = 'TR890006400000153005538361',
    this.defaultDues = 50000, // 500 ₺
    this.paymentTermDays = 30,
    this.interestEnabled = true,
    this.monthlyInterestRate = 0.05,
    this.autoDues = true,
    this.autoReminders = true,
    this.managerDuesExempt = true,
    this.welcomeTemplate = '',
    this.farewellTemplate = '',
    this.managerName = 'Yönetici',
    this.managerPhone = '',
    this.lastAutoDuesPeriod,
  });

  /// "TR89 0006 4000 0015 3005 5383 61"
  String get ibanGrouped {
    final s = iban.replaceAll(' ', '');
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && i % 4 == 0) b.write(' ');
      b.write(s[i]);
    }
    return b.toString();
  }

  factory AppSettings.fromMap(Map<String, dynamic> m) {
    const d = AppSettings();
    return AppSettings(
      buildingName: m['buildingName'] ?? d.buildingName,
      unitCount: readInt(m['unitCount'], d.unitCount),
      bankName: m['bankName'] ?? d.bankName,
      accountName: m['accountName'] ?? d.accountName,
      iban: m['iban'] ?? d.iban,
      defaultDues: readInt(m['defaultDues'], d.defaultDues),
      paymentTermDays: readInt(m['paymentTermDays'], d.paymentTermDays),
      interestEnabled: m['interestEnabled'] ?? d.interestEnabled,
      monthlyInterestRate: (m['monthlyInterestRate'] as num?)?.toDouble() ?? d.monthlyInterestRate,
      autoDues: m['autoDues'] ?? d.autoDues,
      autoReminders: m['autoReminders'] ?? d.autoReminders,
      managerDuesExempt: m['managerDuesExempt'] ?? d.managerDuesExempt,
      welcomeTemplate: m['welcomeTemplate'] ?? '',
      farewellTemplate: m['farewellTemplate'] ?? '',
      managerName: m['managerName'] ?? d.managerName,
      managerPhone: m['managerPhone'] ?? d.managerPhone,
      lastAutoDuesPeriod: m['lastAutoDuesPeriod'],
    );
  }

  Map<String, dynamic> toMap() => {
        'buildingName': buildingName,
        'unitCount': unitCount,
        'bankName': bankName,
        'accountName': accountName,
        'iban': iban,
        'defaultDues': defaultDues,
        'paymentTermDays': paymentTermDays,
        'interestEnabled': interestEnabled,
        'monthlyInterestRate': monthlyInterestRate,
        'autoDues': autoDues,
        'autoReminders': autoReminders,
        'managerDuesExempt': managerDuesExempt,
        'welcomeTemplate': welcomeTemplate,
        'farewellTemplate': farewellTemplate,
        'managerName': managerName,
        'managerPhone': managerPhone,
        'lastAutoDuesPeriod': lastAutoDuesPeriod,
      };

  AppSettings copyWith({
    String? bankName,
    String? accountName,
    String? iban,
    int? defaultDues,
    int? paymentTermDays,
    bool? interestEnabled,
    double? monthlyInterestRate,
    bool? autoDues,
    bool? autoReminders,
    bool? managerDuesExempt,
    String? welcomeTemplate,
    String? farewellTemplate,
    String? managerName,
    String? managerPhone,
    String? lastAutoDuesPeriod,
  }) =>
      AppSettings(
        buildingName: buildingName,
        unitCount: unitCount,
        bankName: bankName ?? this.bankName,
        accountName: accountName ?? this.accountName,
        iban: iban ?? this.iban,
        defaultDues: defaultDues ?? this.defaultDues,
        paymentTermDays: paymentTermDays ?? this.paymentTermDays,
        interestEnabled: interestEnabled ?? this.interestEnabled,
        monthlyInterestRate: monthlyInterestRate ?? this.monthlyInterestRate,
        autoDues: autoDues ?? this.autoDues,
        autoReminders: autoReminders ?? this.autoReminders,
        managerDuesExempt: managerDuesExempt ?? this.managerDuesExempt,
        welcomeTemplate: welcomeTemplate ?? this.welcomeTemplate,
        farewellTemplate: farewellTemplate ?? this.farewellTemplate,
        managerName: managerName ?? this.managerName,
        managerPhone: managerPhone ?? this.managerPhone,
        lastAutoDuesPeriod: lastAutoDuesPeriod ?? this.lastAutoDuesPeriod,
      );
}
