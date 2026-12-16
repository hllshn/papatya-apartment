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

/// Bir dairenin açık demirbaş / ek ödeme borcu (aidat dışı kalemler)
class OtherDebtRow {
  const OtherDebtRow({required this.unitNo, required this.name, required this.titles, required this.amount});
  final int unitNo;
  final String name;
  final List<String> titles; // açık kalemlerin adları
  final int amount; // kalan + gecikme tazminatı (kuruş)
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
          ),
    ];

/// Aylık aidat durum raporu (grup paylaşımı), açık demirbaş / ek ödeme borçlarıyla
String monthlyDuesReportText({
  required AppSettings s,
  required String period,
  required List<Unit> units,
  required Map<String, UnitLedger> ledgers,
  required String Function(String unitId) nameOf,
}) {
  final others = otherDebtRows(units: units, ledgers: ledgers, nameOf: nameOf);
  final otherBlock = others.isEmpty
      ? ''
      : '🧰 *DEMİRBAŞ / EK ÖDEME BORÇLARI (${others.length}):*\n'
          '${others.map((o) => '- Daire ${o.unitNo}${o.name.isEmpty ? '' : ' (${o.name})'}: ${o.titles.join(', ')} [Bakiye: ${formatTLText(o.amount)}]').join('\n')}\n\n';
  final paid = <String>[];
  final unpaid = <String>[];
  for (final u in units) {
    final st = ledgers[u.id]?.statusForPeriod(period);
    if (st == null) continue;
    final name = nameOf(u.id);
    if (st.isPaid) {
      paid.add('- Daire ${u.no}${name.isEmpty ? '' : ' ($name)'}');
    } else {
      unpaid.add('- Daire ${u.no}${name.isEmpty ? '' : ' ($name)'} [Bakiye: ${formatTLText(st.remaining)}]');
    }
  }
  return '📢 *${periodLabel(period)} Aidat Durum Raporu*\n\n'
      '✅ *ÖDEYENLER (${paid.length}):*\n${paid.join('\n')}\n\n'
      '❌ *ÖDEMEYENLER (${unpaid.length}):*\n${unpaid.isEmpty ? '- Yok 🎉' : unpaid.join('\n')}\n\n'
      '$otherBlock'
      '${ibanBlock(s)}';
}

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
