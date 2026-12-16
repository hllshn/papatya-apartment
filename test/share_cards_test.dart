import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:papatya_apt/core/messages.dart';
import 'package:papatya_apt/data/models.dart';
import 'package:papatya_apt/features/shared/share_cards.dart';

Future<void> render(WidgetTester t, Widget card, String name) async {
  final key = GlobalKey();
  await t.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    home: Scaffold(body: SingleChildScrollView(child: Align(alignment: Alignment.topLeft, child: RepaintBoundary(key: key, child: card)))),
  ));
  await t.runAsync(() async {
    await precacheImage(const AssetImage('assets/brand/app_logo.png'), key.currentContext!);
  });
  await t.pump();
  expect(t.takeException(), isNull, reason: name); // taşma vb. yok
  final png = await t.runAsync(() => captureCard(key, pixelRatio: 1));
  expect(png!.length, greaterThan(1000), reason: name);
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('tr_TR');
    final l = FontLoader('NotoSans')
      ..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/NotoSans-Bold.ttf'));
    await l.load();
    final m = FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await m.load();
  });
  const s = AppSettings(managerName: 'Halil Şahin');
  final names = ['Ayşe Yılmaz', 'Mehmet Demir', 'Fatma Kaya', 'Ali Çelik', 'Zeynep Arslan', 'Mustafa Öztürk', 'Emine Aydın', 'Hüseyin Koç',
    'Hatice Şahin', 'İbrahim Yıldız', 'Elif Polat', 'Ahmet Kurt', 'Merve Aksoy', 'Hasan Erdoğan', 'Selin Güneş', 'Kemal Tekin'];
  testWidgets('paylaşım kartları hatasız çizilir ve PNG olur', (t) async {
    t.view.physicalSize = const Size(1200, 3000);
    final rows = [
      for (var i = 0; i < 16; i++)
        switch (i + 1) {
          3 => DuesCardRow(unitNo: 3, name: names[2], amount: 50000, otherMonths: const ['Ekim', 'Kasım'], otherMonthsDue: 100000, interest: 5083, overdueDays: 46),
          7 => DuesCardRow(unitNo: 7, name: names[6], amount: 50000),
          8 => DuesCardRow(unitNo: 8, name: names[7], amount: 50000, paid: 50000, interest: 2500),
          11 => DuesCardRow(unitNo: 11, name: names[10], amount: 50000, paid: 20000),
          _ => DuesCardRow(unitNo: i + 1, name: names[i], amount: 50000, paid: 50000),
        },
    ];
    await render(t, DuesReportCard(settings: s, period: '2026-12', rows: rows, date: DateTime(2026, 12, 16), otherDebts: const [
      OtherDebtRow(unitNo: 3, name: 'Fatma Kaya', titles: ['Çatı tamiri', 'Dış cephe boyası'], amount: 257667, interest: 7667, overdueDays: 46),
      OtherDebtRow(unitNo: 9, name: 'Hatice Şahin', titles: ['Çatı tamiri'], amount: 120000),
    ]), 'dues');
    await render(t, AnnouncementCard(settings: s, title: 'Asansör Bakımı', body: '🛗 Bugün asansörümüzün periyodik aylık bakımı yapılacağı için kısa süreliğine kapalı olacaktır.', date: DateTime(2026, 12, 16)), 'ann');
    await render(t, AnnouncementCard(settings: s, title: 'Gaz Kokusu', body: '🚨 ACİL: Binada gaz kokusu var! Elektrik düğmelerine dokunmayın, pencereleri açın ve 187 Doğalgaz Acil\'i arayın.', date: DateTime(2026, 12, 16)), 'urgent');
    await render(t, AnnouncementCard(settings: s, title: 'Kat Malikleri Toplantısı', heading: 'Toplantı Daveti', body: 'Tarih: 23 Ara 2026 20:00\nYer: Apartman girişi\n\nGündem:\n1. Açılış ve yoklama\n2. Yönetim faaliyet raporu\n3. Aidat ve bütçe\n4. Dilek ve temenniler\n\nKatılımınız önemlidir. Katılamayacak malikler vekâletname ile temsil edilebilir.', date: DateTime(2026, 12, 16)), 'meeting');
  });
}
