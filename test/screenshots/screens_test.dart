// Ekran görüntüsü üretici (normal test koşusunda atlanır).
//
//   flutter test test/screenshots --update-goldens --dart-define=SCREENSHOTS=true
//
// Çıktılar: test/screenshots/out/*.png
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:papatya_apt/data/demo_repository.dart';
import 'package:papatya_apt/data/models.dart';
import 'package:papatya_apt/data/providers.dart';
import 'package:papatya_apt/main.dart';

const _enabled = bool.fromEnvironment('SCREENSHOTS');

Future<void> _loadFonts() async {
  final noto = FontLoader('NotoSans')
    ..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/NotoSans-Bold.ttf'));
  await noto.load();
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '/opt/homebrew/share/flutter';
  final icons = File('$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final bytes = icons.readAsBytesSync();
    await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  }
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('tr_TR');
    await _loadFonts();
  });

  Future<DemoRepository> boot(WidgetTester tester, String? uid) async {
    tester.view.physicalSize = const Size(390 * 2, 844 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final repo = DemoRepository();
    await tester.pumpWidget(ProviderScope(overrides: [repositoryProvider.overrideWithValue(repo)], child: const PapatyaApp()));
    await tester.pumpAndSettle();
    if (uid != null) {
      repo.signInAs(uid);
      await tester.pumpAndSettle();
    }
    await tester.pump(const Duration(seconds: 5)); // snackbar'lar kapansın
    await tester.pumpAndSettle();
    return repo;
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/$name.png'));
  }

  Future<void> nav(WidgetTester tester, String label) async {
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(label)));
    await tester.pumpAndSettle();
  }

  testWidgets('giriş', (t) async {
    await boot(t, null);
    await shot(t, '01_giris');
  }, skip: !_enabled);

  testWidgets('yönetici', (t) async {
    await boot(t, DemoRepository.managerUid);
    await shot(t, '02_panel');
    await t.drag(find.byType(ListView).first, const Offset(0, -700));
    await shot(t, '03_panel_alt');
    await nav(t, 'Aidatlar');
    await shot(t, '04_aidatlar');
    await t.tap(find.text('Yıllık Matris'));
    await shot(t, '05_matris');
    await nav(t, 'Üyeler');
    await shot(t, '06_uyeler');
    await nav(t, 'Kasa');
    await shot(t, '07_kasa');
    await nav(t, 'Asistan');
    await shot(t, '08_asistan');
    await nav(t, 'Panel');
    await t.tap(find.text('Hızlı İşlem'));
    await shot(t, '09_hizli_islem');
  }, skip: !_enabled);

  testWidgets('daire detay + gider formu', (t) async {
    await boot(t, DemoRepository.managerUid);
    await nav(t, 'Aidatlar');
    await t.tap(find.text('Fatma Şahin').first);
    await shot(t, '10_daire_detay');
    await t.tap(find.byType(BackButton)); await t.pumpAndSettle();
    await nav(t, 'Kasa');
    await t.tap(find.text('Gider'));
    await shot(t, '11_gider_formu');
  }, skip: !_enabled);

  testWidgets('onaylar', (t) async {
    await boot(t, DemoRepository.managerUid);
    await t.tap(find.byTooltip('Onaylar ve bildirimler').first);
    await shot(t, '12_onaylar');
  }, skip: !_enabled);

  testWidgets('sakin', (t) async {
    await boot(t, DemoRepository.residentUid);
    await shot(t, '13_sakin_ana');
    await nav(t, 'Borcum');
    await shot(t, '14_sakin_borcum');
    await nav(t, 'Giderler');
    await shot(t, '15_sakin_giderler');
    await nav(t, 'Duyurular');
    await shot(t, '16_sakin_duyurular');
  }, skip: !_enabled);

  testWidgets('dekont arşivi + şablon', (t) async {
    await boot(t, DemoRepository.managerUid);
    await nav(t, 'Asistan');
    await shot(t, '18_asistan_yeni');
    await t.tap(find.text('Dekont\nArşivi'));
    await shot(t, '19_dekont_arsivi');
    await t.longPress(find.textContaining('Asansör aylık bakım'));
    await shot(t, '20_dekont_secim');
    await t.tap(find.byIcon(Icons.close));
    await t.pumpAndSettle();
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    await t.tap(find.text('Hoşgeldin\n& Veda'));
    await t.pumpAndSettle();
    await t.tap(find.text('Hoş geldin metnini düzenle'));
    await shot(t, '21_sablon_duzenle');
  }, skip: !_enabled);

  testWidgets('ayrıldı akışı', (t) async {
    await boot(t, DemoRepository.managerUid);
    await nav(t, 'Üyeler');
    await t.ensureVisible(find.text('Fatma Şahin'));
    await t.pumpAndSettle();
    final menu = find.descendant(
        of: find.ancestor(of: find.text('Fatma Şahin'), matching: find.byWidgetPredicate((w) => w.runtimeType.toString() == 'ResidentTile')).first,
        matching: find.byTooltip('İşlemler'));
    await t.tap(menu);
    await shot(t, '22_uye_menu');
    await t.tap(find.text('Ayrıldı olarak işaretle'));
    await shot(t, '23_ayrildi_dialog');
    await t.tap(find.widgetWithText(FilledButton, 'Ayrıldı'));
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    await t.drag(find.byType(ListView).first, const Offset(0, 3000));
    await t.pumpAndSettle();
    await t.ensureVisible(find.widgetWithText(ChoiceChip, 'Ayrılanlar'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(ChoiceChip, 'Ayrılanlar'));
    await shot(t, '24_ayrilanlar');
  }, skip: !_enabled);

  testWidgets('malik kiracı ayrı borç', (t) async {
    final repo = await boot(t, DemoRepository.managerUid);
    await repo.addCharges([
      Charge(
        id: 'demirbas',
        unitId: 'd02',
        kind: ChargeKind.extra,
        title: 'Çatı demirbaş payı',
        amount: 120000,
        issueDate: DateTime.now(),
        dueDate: DateTime.now().add(const Duration(days: 30)),
        party: ResidentType.owner,
      ),
    ]);
    await t.pumpAndSettle();
    await nav(t, 'Aidatlar');
    await t.tap(find.textContaining('Mehmet Kaya').first);
    await shot(t, '25_malik_kiraci');
    await t.drag(find.byType(ListView).first, const Offset(0, -900));
    await shot(t, '26_borc_sorumlu');
  }, skip: !_enabled);

  testWidgets('onay bekleyen', (t) async {
    await boot(t, DemoRepository.pendingUid);
    await shot(t, '17_onay_bekliyor');
  }, skip: !_enabled);
}
