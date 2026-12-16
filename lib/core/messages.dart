/// WhatsApp / paylaşım metinleri ve duyuru şablonları
library;

import '../data/models.dart';
import 'dates.dart';
import 'ledger.dart';
import 'money.dart';

String ibanBlock(AppSettings s) => '🏦 *${s.bankName}*\n'
    'Alıcı: ${s.accountName}\n'
    'IBAN: ${s.ibanGrouped}';

/// Kişiye özel borç hatırlatma mesajı
String debtReminderText({
  required AppSettings s,
  required Unit unit,
  required String name,
  required UnitLedger ledger,
}) {
  final b = StringBuffer()
    ..writeln('Merhaba ${name.isEmpty ? 'Sayın Sakinimiz' : name},')
    ..writeln()
    ..writeln('${s.buildingName} *Daire ${unit.no}* için güncel borç bilginiz:');
  for (final c in ledger.openCharges) {
    final late = c.overdueDays(ledger.now);
    b.writeln('• ${c.charge.title}: ${formatTLText(c.remaining)}${late > 0 ? ' ($late gün gecikmeli)' : ''}');
  }
  if (ledger.interestDue > 0) {
    b.writeln('• Gecikme tazminatı: ${formatTLText(ledger.interestDue)}');
  }
  b
    ..writeln()
    ..writeln('*Toplam: ${formatTLText(ledger.totalDue)}*')
    ..writeln()
    ..writeln(ibanBlock(s))
    ..writeln('Açıklama: Daire ${unit.no} aidat')
    ..writeln()
    ..writeln('Ödemenizi yaptıysanız bu mesajı dikkate almayınız. Teşekkürler 🌼');
  return b.toString();
}

/// Aylık raporda bir dairenin aidat durumu: seçili ay + diğer ayların kalan aidatı + gecikme faizi
class DuesCardRow {
  const DuesCardRow({
    required this.unitNo,
    required this.name,
    this.amount = 0,
    this.paid = 0,
    this.otherMonths = const [],
    this.otherMonthsDue = 0,
    this.interest = 0,
    this.overdueDays = 0,
  });
  final int unitNo;
  final String name;
  final int amount; // seçili ayın aidatı (kuruş), aidat yazılmadıysa 0
  final int paid; // seçili aya ödenen
  final List<String> otherMonths; // borcu kalan diğer aylar ("Ekim", "Kasım")
  final int otherMonthsDue; // diğer ayların kalan aidatı
  final int interest; // aidat gecikme faizi (kesinleşmiş + işleyen, ödenmemiş)
  final int overdueDays; // en eski gecikme

  bool get hasCharge => amount > 0;
  int get remaining => hasCharge && paid < amount ? amount - paid : 0; // seçili ay
  bool get isPaid => remaining == 0; // seçili ay ödendi (veya aidat yok)
  int get totalDue => remaining + otherMonthsDue + interest;
  bool get hasDebt => totalDue > 0;
}

/// Bir dairenin açık demirbaş / ek ödeme borcu (aidat dışı kalemler)
class OtherDebtRow {
  const OtherDebtRow(
      {required this.unitNo, required this.name, required this.titles, required this.amount, this.interest = 0, this.overdueDays = 0});
  final int unitNo;
  final String name;
  final List<String> titles; // açık kalemlerin adları
  final int amount; // kalan anapara + gecikme faizi (kuruş)
  final int interest; // bunun gecikme faizi kısmı
  final int overdueDays;
}

int _maxOverdue(UnitLedger l, PaymentTarget t) =>
    l.charges.where((c) => c.target == t).fold(0, (m, c) => c.overdueDays(l.now) > m ? c.overdueDays(l.now) : m);

/// "2026-11" → "Kasım" (seçili yılla aynıysa), değilse "Kasım 2025"
String _monthName(String period, String selected) =>
    period.substring(0, 4) == selected.substring(0, 4) ? periodLabel(period).split(' ').first : periodLabel(period);

/// Rapordaki daire satırları: seçili ayın aidatı yazılmış ya da aidat borcu/faizi olan daireler
List<DuesCardRow> duesReportRows({
  required String period,
  required List<Unit> units,
  required Map<String, UnitLedger> ledgers,
  required String Function(String unitId) nameOf,
}) {
  final out = <DuesCardRow>[];
  for (final u in units) {
    final l = ledgers[u.id];
    if (l == null) continue;
    final st = l.statusForPeriod(period);
    final others = l.charges.where((c) => c.target == PaymentTarget.dues && c.remaining > 0 && c != st).toList();
    final interest = l.interestByTarget[PaymentTarget.dues] ?? 0;
    if (st == null && others.isEmpty && interest == 0) continue;
    out.add(DuesCardRow(
      unitNo: u.no,
      name: nameOf(u.id),
      amount: st?.charge.amount ?? 0,
      paid: st?.paid ?? 0,
      otherMonths: [for (final c in others) c.charge.period == null ? c.charge.title : _monthName(c.charge.period!, period)],
      otherMonthsDue: others.fold(0, (s, c) => s + c.remaining),
      interest: interest,
      overdueDays: _maxOverdue(l, PaymentTarget.dues),
    ));
  }
  return out;
}

/// Aidat dışı borcu olan daireler (daire sırasıyla)
List<OtherDebtRow> otherDebtRows({
  required List<Unit> units,
  required Map<String, UnitLedger> ledgers,
  required String Function(String unitId) nameOf,
}) =>
    [
      for (final u in units)
        if (ledgers[u.id] case final l? when l.dueFor(PaymentTarget.other) > 0)
          OtherDebtRow(
            unitNo: u.no,
            name: nameOf(u.id),
            titles: {for (final c in l.openCharges) if (c.target == PaymentTarget.other) c.charge.title}.toList(),
            amount: l.dueFor(PaymentTarget.other),
            interest: l.interestByTarget[PaymentTarget.other] ?? 0,
            overdueDays: _maxOverdue(l, PaymentTarget.other),
          ),
    ];

/// Borç satırının ayrıntıları: "Aralık 500 ₺", "Ekim, Kasım 1.000 ₺"; faiz ayrı döner
({List<String> parts, String? interest}) duesDetail(DuesCardRow r, String period, String Function(int) money) {
  final month = periodLabel(period).split(' ').first;
  return (
    parts: [
      if (r.hasCharge)
        r.isPaid
            ? '$month ödendi'
            : '$month ${money(r.remaining)}${r.paid > 0 ? ' (${money(r.paid)} ödendi)' : ''}',
      if (r.otherMonthsDue > 0) '${r.otherMonths.join(', ')} ${money(r.otherMonthsDue)}',
    ],
    interest: r.interest > 0 ? 'Gecikme faizi ${money(r.interest)}${r.overdueDays > 0 ? ' · ${r.overdueDays} gün' : ''}' : null,
  );
}

String? otherInterestDetail(OtherDebtRow o, String Function(int) money) =>
    o.interest > 0 ? 'Gecikme faizi ${money(o.interest)}${o.overdueDays > 0 ? ' · ${o.overdueDays} gün' : ''}' : null;

String _name(int no, String name) => 'Daire $no${name.isEmpty ? '' : ' ($name)'}';

/// Aylık aidat durum raporu (grup paylaşımı): seçili ay, geçmiş aylar, gecikme faizi ve demirbaş borçları
String monthlyDuesReportText({
  required AppSettings s,
  required String period,
  required List<Unit> units,
  required Map<String, UnitLedger> ledgers,
  required String Function(String unitId) nameOf,
}) {
  final rows = duesReportRows(period: period, units: units, ledgers: ledgers, nameOf: nameOf);
  final others = otherDebtRows(units: units, ledgers: ledgers, nameOf: nameOf);
  final clean = rows.where((r) => r.hasCharge && !r.hasDebt).toList();
  final debtors = rows.where((r) => r.hasDebt).toList();
  final b = StringBuffer()
    ..writeln('📢 *${periodLabel(period)} Aidat Durum Raporu*')
    ..writeln()
    ..writeln('✅ *BORCU OLMAYANLAR (${clean.length}):*');
  for (final r in clean) {
    b.writeln('- ${_name(r.unitNo, r.name)}');
  }
  b
    ..writeln()
    ..writeln('❌ *AİDAT BORCU OLANLAR (${debtors.length}):*');
  if (debtors.isEmpty) b.writeln('- Yok 🎉');
  for (final r in debtors) {
    final d = duesDetail(r, period, formatTLText);
    b
      ..writeln('- ${_name(r.unitNo, r.name)}: *${formatTLText(r.totalDue)}*')
      ..writeln('   ${[...d.parts, ?d.interest].join(' · ')}');
  }
  if (debtors.isNotEmpty) b.writeln('Toplam: *${formatTLText(debtors.fold(0, (a, r) => a + r.totalDue))}*');
  if (others.isNotEmpty) {
    b
      ..writeln()
      ..writeln('🧰 *DEMİRBAŞ / EK ÖDEME BORÇLARI (${others.length}):*');
    for (final o in others) {
      b
        ..writeln('- ${_name(o.unitNo, o.name)}: *${formatTLText(o.amount)}*')
        ..writeln('   ${[...o.titles, ?otherInterestDetail(o, formatTLText)].join(' · ')}');
    }
    b.writeln('Toplam: *${formatTLText(others.fold(0, (a, o) => a + o.amount))}*');
  }
  if (s.interestEnabled && (debtors.any((r) => r.interest > 0) || others.any((o) => o.interest > 0))) {
    b
      ..writeln()
      ..writeln('_Gecikme faizi: KMK md. 20 gereği aylık %${_rate(s)}_');
  }
  b
    ..writeln()
    ..write(ibanBlock(s));
  return b.toString();
}

String _rate(AppSettings s) {
  final r = s.monthlyInterestRate * 100;
  return r % 1 == 0 ? r.toStringAsFixed(0) : r.toStringAsFixed(1).replaceAll('.', ',');
}

/// Kartta kullanılan faiz oranı açıklaması
String interestNote(AppSettings s) => 'Gecikme faizi: KMK md. 20 gereği aylık %${_rate(s)}';

class MessageTemplate {
  final String title;
  final String body;
  const MessageTemplate(this.title, this.body);
}

const announcementTemplates = [
  MessageTemplate('Su Kesintisi', '🚰 Bugün bölgemizde planlı su kesintisi yapılacaktır. Lütfen gerekli tedbirleri alınız.'),
  MessageTemplate('Elektrik Kesintisi', '⚡ Bugün bölgemizde planlı elektrik kesintisi yapılacaktır. Asansörü kullanırken dikkatli olunuz.'),
  MessageTemplate('İnternet Kesintisi', '🌐 Bina altyapı çalışması nedeniyle kısa süreli internet kesintisi yaşanabilir.'),
  MessageTemplate('Asansör Bakımı', '🛗 Bugün asansörümüzün periyodik aylık bakımı yapılacağı için kısa süreliğine kapalı olacaktır.'),
  MessageTemplate('Temizlik Günü', '🧹 Yarın apartmanımızda genel temizlik yapılacaktır. Lütfen kapı önlerine eşya ve çöp bırakmayınız.'),
  MessageTemplate('Aidat Hatırlatma', '💰 Bu ayın aidat ödemelerini son ödeme tarihine kadar apartman hesabına yatırmanızı rica ederiz.'),
  MessageTemplate('Kendi Şablonum', ''),
];

String meetingInviteText(AppSettings s, DateTime when, String place, String agenda) =>
    '👥 *${s.buildingName} Kat Malikleri Toplantısı*\n\n'
    '📅 Tarih: ${fmtDateTime(when)}\n'
    '📍 Yer: $place\n\n'
    '*Gündem:*\n$agenda\n\n'
    'Katılımınız önemlidir. Katılamayacak malikler vekâletname ile temsil edilebilir.';

const emergencyTemplates = [
  MessageTemplate('Su Baskını', '🚨 ACİL: Binada su kaçağı/baskın tespit edildi. Lütfen ana vanayı kontrol ediniz ve yöneticiyle iletişime geçiniz.'),
  MessageTemplate('Gaz Kokusu', '🚨 ACİL: Binada gaz kokusu var! Elektrik düğmelerine dokunmayın, pencereleri açın ve 187 Doğalgaz Acil\'i arayın.'),
  MessageTemplate('Yangın', '🔥 ACİL: Binada yangın! Asansörü kullanmadan binayı terk edin. İtfaiye: 112'),
  MessageTemplate('Asansör Arızası', '⚠️ Asansör arızalanmıştır. Servis çağrıldı, lütfen merdivenleri kullanınız.'),
];

/// Hoş geldin / veda şablonlarında kullanılabilecek alanlar
const templateFields = {
  '{ad}': 'Komşunun adı',
  '{daire}': 'Daire no',
  '{apartman}': 'Apartman adı',
  '{iban}': 'IBAN',
  '{alici}': 'Hesap adı (alıcı)',
  '{banka}': 'Banka',
  '{yonetici}': 'Yönetici adı',
};

const defaultWelcomeTemplate = '🌼 Aramıza hoş geldiniz {ad}! {apartman} Daire {daire}\'e taşınan komşumuza mutluluklar dileriz.\n\n'
    'Aidat ödemeleri için:\n🏦 {banka}\nAlıcı: {alici}\nIBAN: {iban}\n\n'
    'Her türlü konuda yönetimle iletişime geçebilirsiniz.\n{yonetici}';

const defaultFarewellTemplate = '👋 Daire {daire}\'den ayrılan komşumuz {ad}\'a yeni evinde mutluluklar dileriz. '
    'Bizimle olduğunuz için teşekkür ederiz.\n{apartman} Yönetimi';

String fillTemplate(String template, AppSettings s, String name, int unitNo) => template
    .replaceAll('{ad}', name.trim().isEmpty ? 'komşumuz' : name.trim())
    .replaceAll('{daire}', '$unitNo')
    .replaceAll('{apartman}', s.buildingName)
    .replaceAll('{iban}', s.ibanGrouped)
    .replaceAll('{alici}', s.accountName)
    .replaceAll('{banka}', s.bankName)
    .replaceAll('{yonetici}', s.managerName);

String welcomeText(AppSettings s, String name, int unitNo) =>
    fillTemplate(s.welcomeTemplate.trim().isEmpty ? defaultWelcomeTemplate : s.welcomeTemplate, s, name, unitNo);

String farewellText(AppSettings s, String name, int unitNo) =>
    fillTemplate(s.farewellTemplate.trim().isEmpty ? defaultFarewellTemplate : s.farewellTemplate, s, name, unitNo);
