import 'dart:typed_data';

import 'models.dart';

/// Veri erişim sözleşmesi. Firestore ve Demo (bellek içi) gerçeklemeleri vardır.
///
/// Gizlilik kuralı: `unitId` parametresi verilen akışlar yalnızca o dairenin
/// kayıtlarını döndürür. Sakinler her zaman kendi `unitId`'leriyle sorgular;
/// Firestore güvenlik kuralları da bunu sunucu tarafında zorunlu kılar.
abstract class Repository {
  bool get isDemo;

  // ---- Kimlik
  Stream<AppUser?> currentUser();
  Future<void> signInWithGoogle();
  Future<void> signInWithApple();
  Future<void> signOut();

  /// Bu cihazın push bildirim adresini kullanıcı kaydına ekler.
  Future<void> addFcmToken(String uid, String token);

  /// Onay bekleyen kullanıcının kendi profilini (ad, telefon, daire talebi) güncellemesi
  Future<void> updateOwnProfile(AppUser user);

  // ---- Yönetici: kullanıcı onayı
  Stream<List<AppUser>> users();
  Future<void> approveUser({
    required AppUser user,
    required String unitId,
    required ResidentType type,
    String? existingResidentId,
  });
  Future<void> setUserStatus(String uid, UserStatus status);
  Future<void> setUserRole(String uid, UserRole role);

  /// Yönetici, bağlı uygulama hesabının ad/telefon (ve dairedeki rol) bilgisini günceller.
  Future<void> updateUserContact(String uid, {required String name, required String phone, ResidentType? residentType});

  /// Kullanıcının daire bağlantısını değiştirir; null → erişim kaldırılır (taşınan kişi).
  Future<void> assignUserUnit(String uid, String? unitId);

  // ---- Ayarlar & daireler
  Stream<AppSettings> settings();
  Future<void> saveSettings(AppSettings s);
  Stream<List<Unit>> units();
  Future<void> saveUnit(Unit u);
  Future<void> ensureUnits(int count);

  // ---- Sakinler (sadece yönetici)
  Stream<List<Resident>> residents();
  Future<void> saveResident(Resident r);
  Future<void> deleteResident(String id);

  // ---- Borç / ödeme
  Stream<List<Charge>> charges({String? unitId});
  Future<void> addCharges(List<Charge> list);
  Future<void> updateCharge(Charge c);
  Future<void> deleteCharge(String id);
  Stream<List<Payment>> payments({String? unitId});
  Future<void> addPayment(Payment p);
  Future<void> deletePayment(String id);

  // ---- Ödeme bildirimleri
  Stream<List<PaymentNotice>> notices({String? unitId});
  Future<void> createNotice(PaymentNotice n);
  Future<void> approveNotice(PaymentNotice n, Payment payment);
  Future<void> rejectNotice(String id, String reason);

  /// Bildirimi tekrar "onay bekliyor" yapar (bağlı ödeme silindiğinde)
  Future<void> reopenNotice(String id);

  // ---- Kasa
  Stream<List<Expense>> expenses();
  Future<void> saveExpense(Expense e);
  Future<void> deleteExpense(String id);
  Stream<List<Income>> incomes();
  Future<void> saveIncome(Income i);
  Future<void> deleteIncome(String id);

  /// Sakinlere açık kasa özeti (yönetici uygulaması yazar, herkes okur)
  Stream<CashSummary?> cashSummary();
  Future<void> saveCashSummary(CashSummary s);

  // ---- İletişim
  Stream<List<Announcement>> announcements();
  Future<void> saveAnnouncement(Announcement a);
  Future<void> deleteAnnouncement(String id);
  Stream<List<Poll>> polls();
  Future<void> savePoll(Poll p);
  Future<void> deletePoll(String id);
  Stream<List<Vote>> votes(String pollId);
  Future<void> vote(String pollId, Vote v);

  // ---- Ajanda
  Stream<List<TodoTask>> tasks();
  Future<void> saveTask(TodoTask t);
  Future<void> deleteTask(String id);

  // ---- Ekler
  Future<String> uploadAttachment({
    required Uint8List bytes,
    required String name,
    required String mime,
    String? unitId,
  });
  Future<Attachment?> attachmentInfo(String id);
  Future<Uint8List> downloadAttachment(String id);
  Future<void> deleteAttachment(String id);

  /// Yeni doküman kimliği üretir.
  String newId(String collection);
}

/// Ek boyut sınırları (ücretsiz Firestore planına göre).
const maxAttachmentBytes = 4 * 1024 * 1024; // 4 MB
const attachmentChunkBytes = 700 * 1024; // Firestore doküman limiti 1 MiB
