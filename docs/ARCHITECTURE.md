# Mimari

## Katmanlar

```
lib/
├── main.dart                 Firebase başlatma → olmazsa DemoRepository
├── firebase_options.dart     flutterfire configure ile üretilir (şu an yer tutucu)
├── core/                     Saf Dart iş kuralları (UI'dan bağımsız, test edilebilir)
│   ├── ledger.dart           Cari hesap + gecikme tazminatı motoru, aidat üretimi
│   ├── money.dart            Kuruş tabanlı para biçimlendirme / ayrıştırma
│   ├── dates.dart            Türkçe tarih, dönem anahtarları ("2026-11")
│   ├── messages.dart         WhatsApp metinleri ve duyuru şablonları
│   ├── pdf_reports.dart      Aylık / yıl sonu PDF raporları
│   ├── notifications.dart    Cihazda planlanan borç hatırlatmaları
│   ├── contact.dart          WhatsApp (wa.me), arama, kopyalama, TR telefon normalizasyonu
│   └── theme.dart            Referans ekranlara göre renk paleti
├── data/
│   ├── models.dart           Alan modelleri (Firestore'dan bağımsız)
│   ├── repository.dart       Veri sözleşmesi
│   ├── firestore_repository.dart
│   ├── demo_repository.dart  Bellek içi, örnek verili gerçekleme
│   └── providers.dart        Riverpod: rol bazlı veri kapsamı + türetilmiş hesaplar
└── features/
    ├── auth/                 Giriş, onay bekleme, yönlendirme (AuthGate)
    ├── manager/              Panel · Aidatlar · Üyeler · Kasa · Asistan + formlar
    ├── resident/             Ana Sayfa · Borcum · Kasa · Duyurular · Profil
    └── shared/               Ortak bileşenler (borç kartı, gider listesi, ekler, oylama)
```

## Veri modeli (Firestore)

| Koleksiyon | İçerik | Okuma | Yazma |
|---|---|---|---|
| `settings/app` | IBAN, aidat, faiz oranı, vade günü, yönetici tel. | giriş yapan herkes | yönetici |
| `settings/cash` | kasa özeti: bakiye + aylık gelir/gider toplamı (daire bazında ödeme yok) | giriş yapan herkes | yönetici (uygulama otomatik günceller) |
| `units/{d01..d16}` | daire no, kat, daireye özel aidat | onaylı | yönetici |
| `users/{uid}` | Google hesabı, rol, durum, bağlı daire | kendisi + yönetici | kendisi (sadece ad/tel/talep), yönetici |
| `residents` | malik/kiracı kişi kaydı, telefon | yönetici | yönetici |
| `charges` | tahakkuk (aidat, ek ödeme, diğer) | yönetici + **o daire** | yönetici |
| `payments` | tahsilat / borç silme | yönetici + **o daire** | yönetici |
| `notices` | sakinin dekontlu "ödedim" bildirimi | yönetici + o daire | o daire oluşturur, yönetici onaylar |
| `expenses` | gider (aylık/yıllık), dekont kimlikleri | onaylı herkes | yönetici |
| `incomes` | aidat dışı gelir, dekont kimlikleri | onaylı herkes | yönetici |
| `tasks` | ajanda | yönetici | yönetici |
| `announcements`, `polls/{id}/votes/{unitId}` | duyuru, oylama | onaylı | yönetici / oy: o daire |
| `attachments/{id}/chunks/{n}` | dosya parçaları (≤700 KB) | `unitId` boşsa onaylı herkes, doluysa o daire + yönetici | yönetici, sakin kendi dairesi için |

Para alanları **kuruş (int)** olarak tutulur.

## Borç ve gecikme tazminatı kuralları (`core/ledger.dart`)

1. Faiz **hiçbir yerde saklanmaz**. Her açılışta tahakkuk ve ödemelerden yeniden hesaplanır, bu yüzden tutarsızlık oluşmaz.
2. Aidat ayın 1'inde kesilir; **son ödeme = kesim + `paymentTermDays` (varsayılan 30 gün)**.
3. Vadesi geçen kalan anaparaya **basit faiz** işler: `kalan × aylık oran / 30 × gecikme günü`.
4. Daire tek hesaptır (malik/kiracı ayrımı yok). Aidat ile demirbaş/ek ödeme/diğer borçlar **ayrı kalemdir**
   (`PaymentTarget`): ödeme yalnızca kendi kaleminde **en eski vadeli anapara (FIFO) → o kalemin faizi → avans**
   sırasıyla uygulanır; avans aynı kalemin sonraki tahakkuklarına geçer. Kalemi olmayan eski ödemeler önce aidata,
   sonra diğer borçlara sayılır.
5. Geç ödenen anaparanın faizi ödeme anında *kesinleşir* ve borç olarak kalır. Ana parayı ödeyen
   kişinin faizi kendiliğinden silinmez.
6. Yönetici faizi silebilir (`interestFree`) veya "Borç Silme / İndirim" kaydıyla borcu düşebilir.
   Borç silme kaydı kasaya gelir olarak yazılmaz.
7. Otomatik aidat: yönetici uygulamayı açtığında o ay için **bir kez** üretilir (`lastAutoDuesPeriod`).
   Aidat kimliği deterministiktir (`dues_{daire}_{dönem}`), bu yüzden aynı ay iki kez oluşamaz ve
   bilerek silinen aidat geri gelmez.

Kurallar `test/ledger_test.dart` ile doğrulanıyor.

## Gizlilik

- İstemcide `scopeUnitIdProvider` sakinin bütün sorgularını `where unitId == kendi dairesi` ile sınırlar.
- Sunucuda `firestore.rules` aynı kuralı zorunlu kılar. Değiştirilmiş bir istemci bile başka dairenin
  kaydını okuyamaz.
- Kişi listesi ve telefonlar yalnızca yöneticiye açıktır. Sakin, yönetici iletişim bilgisini ayarlardan görür.
- Taşınan veya pasif yapılan kişinin uygulama hesabının daire bağlantısı otomatik kaldırılır.

## Neden bu tercihler?

- **Spark planı:** Storage ve Cloud Functions ücretli plan istiyor. Dekontlar Firestore'da parçalanarak
  saklanıyor, bildirimler cihazda planlanıyor.
- **Repository + Demo:** Firebase olmadan tüm ekranlar denenebilir, widget testleri gerçek akışları çalıştırır.
- **Google girişi `signInWithProvider`/`signInWithPopup`:** Ek `google_sign_in` paketi gerekmeden üç platformda çalışır.
