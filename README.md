<p align="center"><img src="assets/brand/logo_wordmark.png" alt="Papatya Apartmanı" width="420"></p>

# 🌼 Papatya Apartmanı — Aidat & Borç Takip

8 katlı, 16 daireli Papatya Apartmanı için aidat, borç, gider ve iletişim uygulaması.
**Flutter** (Android · iOS · Web) + **Firebase ücretsiz (Spark) plan**.

## Özellikler

| Yönetici | Kat maliki / kiracı |
|---|---|
| Panel: kasa bakiyesi, tahsilat oranı, bugünkü işler, geciken alacak | Sadece **kendi** borcu: anapara + gecikme faizi + gecikme günü |
| Aidatlar: aylık liste, 16×12 yıllık matris, WhatsApp rapor | IBAN ve alıcı adını **tek dokunuşla kopyalama** |
| Her ay aidatları **otomatik oluşturma** (daireye özel tutar, yönetici dairesi muaf) | "Ödeme Bildir": dekont (fotoğraf/PDF) ekleyip yöneticiye gönderme |
| Ödeme al / borç ekle / borç sil / faizi sil (yalnızca yönetici) | **Kasa**: güncel bakiye, **Gelirler** (aidat dışı gelirler + dekontları), **Aylık** ve **Yıllık** giderler, dekontlar |
| Gider ekleme (aylık/yıllık) + **dekont/resim ekleme** | Duyurular ve oylamalar (daire başı tek oy) |
| Üyeler: malik/kiracı, telefon, tek dokunuşla **WhatsApp / arama** | Yöneticiye WhatsApp / arama |
| Google ile kayıt olan kişileri **onaylama** ve daireye atama | Vade yaklaşınca ve 30 gün dolunca **otomatik bildirim** |
| Dekontlu ödeme bildirimlerini onaylama | |
| Asistan: duyuru şablonları, oylama, ek ödeme, gider paylaştır, borç hatırlat, toplantı daveti, aylık/yıl sonu **PDF özet**, acil durum, hoş geldin/veda, ajanda | |

**Gecikme tazminatı:** Kat Mülkiyeti Kanunu md. 20'ye göre aylık **%5**. Vadesi geçen anaparaya günlük
olarak işler (oran ayarlardan değiştirilebilir veya kapatılabilir). Hesap kuralları
[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) dosyasında anlatılıyor.

**Daire tek hesaptır:** Malik ve kiracı dairenin **aynı borcunu** görür; ödemeyi herhangi biri yapabilir,
daire borcundan düşer. Hatırlatmalar dairedeki herkese gider.

**Aidat ve demirbaş ayrı kalemdir:** Her ödeme *Aidat* veya *Demirbaş / Ek Ödeme* olarak işaretlenir ve yalnızca
o kalemin borcunu düşer (ör. 500 ₺ aidat + 3.000 ₺ demirbaş; aidat ödenince demirbaş 3.000 ₺ olarak kalır).

**Yönetici muafiyeti:** Yöneticinin oturduğu daireye aylık aidat yazılmaz (ek ödeme / demirbaş yansır).
**Ayarlar → Yönetici aylık aidattan muaf** ile kapatılabilir.

**Kasa şeffaflığı:** Sakinler kasa bakiyesini, tüm gelir ve giderleri dekontlarıyla görür; aidat tahsilatları yalnızca
aylık toplam olarak görünür, hangi dairenin ne ödediği görünmez. Özeti yönetici uygulaması her gelir/gider/ödeme değişikliğinde günceller (`settings/cash`).

## Hemen deneyin (Firebase olmadan)

Firebase bağlanmadan uygulama **DEMO modunda** örnek verilerle açılır. Bu modda yönetici, sakin ve onay
bekleyen kullanıcı rolleri denenebilir:

```bash
flutter pub get
flutter run -d chrome          # veya bağlı Android cihaz: flutter run
```

## Kurulum (gerçek kullanım)

### 1) Firebase projesi
1. <https://console.firebase.google.com> adresinde yeni bir proje açın (ör. `papatya-apt`). Plan **Spark (ücretsiz)** kalabilir.
2. **Authentication → Sign-in method** altında **Google** sağlayıcısını açın. (iOS için ayrıca **Apple**.)
3. **Firestore Database → Create database** (bölge: `europe-west3` gibi yakın bir bölge, *production mode*).

### 2) Uygulamayı projeye bağlayın
```bash
dart pub global activate flutterfire_cli
npm i -g firebase-tools && firebase login
flutterfire configure --project=<proje-id> --platforms=android,ios,web
```
Bu komut `lib/firebase_options.dart` dosyasını gerçek ayarlarla değiştirir. Uygulama bundan sonra demo yerine Firebase ile açılır.

**Android Google girişi için SHA parmak izleri:**
```bash
cd android && ./gradlew signingReport
```
Çıkan SHA-1 ve SHA-256 değerlerini *Firebase Console → Proje ayarları → Android uygulaması* altına ekleyin.

### 3) Güvenlik kurallarını yükleyin (zorunlu)
```bash
firebase deploy --only firestore:rules
```
Kişinin başkasının borcunu görememesini **sunucu tarafında** bu kurallar sağlıyor (`firestore.rules`).

### 4) İlk yöneticiyi atayın (bir kerelik)
1. Uygulamaya Google ile giriş yapın. Hesabınız "onay bekliyor" durumunda açılır.
2. Firebase Console → Firestore → `users` → kendi dokümanınız → alanları değiştirin:
   `role: "manager"`, `status: "approved"`
3. Uygulama yönetici paneliyle açılır. **Ayarlar** (⚙️) bölümünden yönetici telefonunu girin.
   IBAN ve aidat tutarı ön tanımlı gelir, gerekirse değiştirin.

Bundan sonra diğer yöneticileri uygulamadan atayabilirsiniz: **Onaylar → Hesaplar → Yönetici yap**.

### 5) Sakinleri ekleyin
- **Üyeler → +** ile malik ve kiracıları ad, telefon ve daire bilgileriyle kaydedin.
- Sakinler uygulamayı indirip Google ile kayıt olur. **Onaylar → Kayıtlar** bölümünde kişiyi daireye atayıp
  isterseniz mevcut kayıtla eşleştirerek onaylarsınız.

## Derleme ve dağıtım

| Platform | Komut | Not |
|---|---|---|
| Android APK | `tool/release.sh "not"` | APK GitHub Releases'a, web Firebase'e yayınlanır (aşağıya bakın) |
| Play Store | `flutter build appbundle` | Bir kerelik 25$ geliştirici hesabı gerekir. Önce kendi imza anahtarınızı tanımlayın |
| Web | `flutter build web && firebase deploy --only hosting` | Ücretsiz `https://<proje-id>.web.app` adresi |
| iOS | `flutter build ipa` | Mac'te **Xcode** ve Apple geliştirici hesabı (99$/yıl) gerekir |

### Android APK güncellemeleri (uygulama içi güncelleme uyarısı)

APK Play Store'dan gelmediği için telefonlarda **kendiliğinden güncellenmez**. Web sürümü ise deploy
edildiği anda herkeste günceldir. İki taraf da aynı Firebase verisini kullanır; değişen yalnızca
hesaplama/ekran kodudur. Bu yüzden eski APK'yı kullananlar düzeltmeleri göremez.

Çözüm (1.0.12'den itibaren): uygulama açılışta `https://papatya-apt.web.app/android.json` dosyasını okur
ve kurulu sürümü (`pubspec.yaml` → `+build` numarası) karşılaştırır:

| Durum | Ne olur |
|---|---|
| Kurulu build < `minBuild` | **Güncelleme gerekli** ekranı — uygulama güncellenmeden açılmaz |
| Kurulu build < `build` | "Yeni sürüm var" penceresi — *Sonra* denebilir |
| Güncel / web / iOS / internet yok | Hiçbir şey gösterilmez |

"Güncelle" butonu APK'yı GitHub Releases'tan indirir
(`https://github.com/hllshn/papatya-apartment/releases/latest/download/papatya.apk` — Firebase'in ücretsiz
Spark planı Hosting'de APK dosyasına izin vermediği için). Depo bu yüzden **herkese açık** olmalıdır; sakin dosyayı açıp **Yükle**'ye dokunur, veriler silinmez.
APK her zaman `android/release-key.jks` ile imzalanmalıdır (anahtar değişirse eski sürümün üstüne kurulmaz).

**Yeni sürüm yayınlama:**
1. `pubspec.yaml` → `version` satırını artırın (ör. `1.0.12+13` → `1.0.13+14`).
2. `tool/release.sh "Kısa sürüm notu"` — testler, APK, web derlenir; APK GitHub Release olarak, web ve
   `android.json` Firebase Hosting'e yüklenir. `gh` girişi yoksa GitHub sayfası açılır; APK'yı sürükleyip
   *Publish release* deyip Enter'a basmanız yeterli.
3. Borç hesabını etkileyen kritik düzeltmelerde: `tool/release.sh --zorunlu "Sürüm notu"` → eski APK'lar güncellenmeden açılmaz.

Not: 1.0.12'den **eski** APK'larda bu kontrol yoktur; o sürümü kullananlara 1.0.12 bir kez elle (WhatsApp'tan
link/dosya ile) kurdurulmalıdır. Sonraki tüm güncellemeler uygulama içinden gelir.

## Testler
```bash
flutter test          # birim + widget testleri (borç/faiz motoru, gizlilik, roller)
flutter analyze
# Ekran görüntüleri üretmek için:
flutter test test/screenshots --update-goldens --dart-define=SCREENSHOTS=true
```

## Otomatik borç hatırlatma (push bildirimi)

Uygulama kapalı olsa bile her sabah **10:00'da** GitHub Actions üzerinde `tool/send_reminders.dart` çalışır
(`.github/workflows/reminders.yml`). Borç hesabı uygulamanın kendi motoruyla yapılır.

| Ne zaman | Kime | Mesaj |
|---|---|---|
| Son ödeme tarihine 3 gün kala | O dairenin onaylı sakinleri | "Aidat son ödeme tarihi yaklaşıyor" |
| Süre dolduğu gün (30. gün dolunca) | O dairenin onaylı sakinleri | Borç + işleyen faiz + IBAN |
| Gecikmenin 8., 15., 22. ... günü | O dairenin onaylı sakinleri | "Gecikmiş aidat borcu (n gün)" |
| Yeni geciken daire olduğunda + her pazartesi | Yöneticiler | Geciken daire sayısı ve toplam |

- Her bildirim `reminderLog` koleksiyonuna yazılır; aynı gün iki kez gönderilmez.
- Yönetici **Ayarlar → Otomatik borç hatırlatma bildirimi** ile kapatabilir.
- Geçersiz cihaz adresleri otomatik temizlenir.

**Kurulum (bir kerelik):**
1. Firebase Console → Proje ayarları → **Hizmet hesapları** → "Yeni özel anahtar oluştur" (JSON iner).
   Bu dosya tam yetkili bir anahtardır: kimseyle paylaşmayın, depoya eklemeyin (`.gitignore` engeller).
2. GitHub'da bir depo açıp (APK güncellemeleri için herkese açık olmalı) projeyi yükleyin.
3. Depo → Settings → Secrets and variables → Actions → **New repository secret**:
   ad `FIREBASE_SERVICE_ACCOUNT`, değer JSON dosyasının tamamı.
4. Actions → "Borç hatırlatma" → **Run workflow** (`dry-run` seçerek önce deneyin).

## Uçtan uca testler

```bash
flutter test                                                         # birim + widget (56 test)
firebase emulators:exec --only firestore "cd test/e2e && npm test"   # güvenlik kuralları + hatırlatma görevi (18 test)
```

## Ücretsiz plan sınırları
- **Dosyalar:** Dekontlar (fotoğraflar 1600 px'e sıkıştırılır, PDF en fazla 4 MB) Firestore'da parçalar halinde
  saklanır. 1 GB'lık ücretsiz kota binlerce dekont için yeterli. Bir kez açılan dekont cihazda saklanır
  (mobil: uygulama klasörü, web: oturum boyunca bellek), tekrar indirilmez.
- **Otomatik bildirim:** Cloud Functions ücretli plan istediği için bildirimler **cihazda planlanır**.
  Uygulama her açıldığında vade öncesi, vade günü ve gecikmeden sonra haftalık hatırlatmalar yeniden kurulur.
  Uygulama uzun süre hiç açılmazsa yeni borçlar için bildirim planlanamaz. Yönetici "Borç Hatırlat" ile
  kişiye özel WhatsApp mesajını (borç + IBAN) tek dokunuşla gönderebilir.
  - *İleride istenirse:* GitHub Actions'ta zamanlanmış ücretsiz bir görevle FCM push bildirimi eklenebilir.
