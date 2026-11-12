import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:papatya_apt/core/messages.dart';
import 'package:papatya_apt/data/demo_repository.dart';
import 'package:papatya_apt/data/models.dart';
import 'package:papatya_apt/data/providers.dart';
import 'package:papatya_apt/features/manager/announcements_admin_screen.dart';
import 'package:papatya_apt/features/manager/members_screen.dart';
import 'package:papatya_apt/features/manager/receipts_screen.dart';
import 'package:papatya_apt/main.dart';

Future<(DemoRepository, ProviderContainer)> boot(WidgetTester tester) async {
  await initializeDateFormatting('tr_TR');
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.6;
  addTearDown(tester.view.reset);
  final repo = DemoRepository();
  await tester.pumpWidget(ProviderScope(overrides: [repositoryProvider.overrideWithValue(repo)], child: const PapatyaApp()));
  await tester.pumpAndSettle();
  repo.signInAs(DemoRepository.managerUid);
  await tester.pumpAndSettle();
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
  final c = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
  return (repo, c);
}

void main() {
  group('Hoş geldin / veda şablonları', () {
    const s = AppSettings(managerName: 'Halil Şahin');
    test('alanlar doldurulur', () {
      final t = fillTemplate('{ad} · Daire {daire} · {apartman} · {iban} · {alici} · {banka} · {yonetici}', s, 'Ayşe', 7);
      expect(
        t,
        'Ayşe · Daire 7 · Papatya Apartmanı · TR89 0006 4000 0015 3005 5383 61 · '
        'Papatya Apartmanı Kat Malikleri Yönetim Kurulu Başkanlığı · Türkiye İş Bankası · Halil Şahin',
      );
    });
    test('boş şablon → varsayılan metin; özel şablon kullanılır', () {
      expect(welcomeText(s, 'Ayşe', 7), contains('Aramıza hoş geldiniz Ayşe'));
      expect(welcomeText(s, 'Ayşe', 7), contains('TR89 0006'));
      final custom = s.copyWith(welcomeTemplate: 'Selam {ad}, {daire} numaraya hoş geldin!');
      expect(welcomeText(custom, 'Ali', 3), 'Selam Ali, 3 numaraya hoş geldin!');
      expect(farewellText(s, '', 4), contains('komşumuz'));
    });
  });

  testWidgets('Dekont arşivi: tüm kayıtların dekontları, onay sonrası çift kayıt yok', (tester) async {
    final (repo, c) = await boot(tester);
    // sağlayıcıları canlı tut
    final subs = [
      c.listen(paymentsProvider, (_, _) {}),
      c.listen(expensesProvider, (_, _) {}),
      c.listen(incomesProvider, (_, _) {}),
      c.listen(noticesProvider, (_, _) {}),
      c.listen(announcementsProvider, (_, _) {}),
    ];
    await tester.pumpAndSettle();
    var entries = c.read(receiptEntriesProvider);
    expect(entries.length, 5);
    expect(entries.map((e) => e.type).toSet(), {ReceiptType.expense, ReceiptType.payment, ReceiptType.notice});
    final notice = entries.singleWhere((e) => e.type == ReceiptType.notice);
    expect(notice.who, 'Hatice Polat');
    expect(notice.unitNo, 11);
    expect(notice.status, 'Onay bekliyor');

    // Bildirimi onayla → dekont ödemeye taşınır, liste yine 5 (çift yok)
    final n = (await repo.notices().first).single;
    await repo.approveNotice(
      n,
      Payment(
        id: 'pn',
        unitId: n.unitId,
        amount: n.amount,
        date: n.date,
        payerName: n.senderName,
        attachmentIds: n.attachmentIds,
        noticeId: n.id,
      ),
    );
    await tester.pumpAndSettle();
    entries = c.read(receiptEntriesProvider);
    expect(entries.length, 5);
    expect(entries.where((e) => e.attachmentId == n.attachmentIds.first).single.type, ReceiptType.payment);
    for (final s in subs) {
      s.close();
    }
  });

  testWidgets('Asistan → Dekont Arşivi ekranı açılır, filtre ve seçim çalışır', (tester) async {
    await boot(tester);
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Asistan')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dekont\nArşivi'));
    await tester.pumpAndSettle();
    expect(find.text('Dekont Arşivi'), findsOneWidget);
    expect(find.textContaining('belge'), findsWidgets);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Gider'));
    await tester.pumpAndSettle();
    expect(find.text('3 belge'), findsOneWidget); // asansör (1) + sundurma (2)
    expect(find.text('Toplam tutar 67.500 ₺'), findsOneWidget); // sundurma iki dosya ama tek kayıt
    await tester.longPress(find.textContaining('Asansör aylık bakım'));
    await tester.pumpAndSettle();
    expect(find.text('1 dekont seçildi'), findsOneWidget);
    expect(find.text('1 dekontu paylaş'), findsOneWidget);
  });

  testWidgets('Yönetici kişiyi "ayrıldı" yapar: erişim kapanır, listeden çıkar, Ayrılanlar\'da görünür', (tester) async {
    final (repo, _) = await boot(tester);
    await openMembers(tester);
    expect(find.text('Fatma Şahin'), findsOneWidget);
    await openMenuFor(tester, 'Fatma Şahin');
    await tester.tap(find.text('Ayrıldı olarak işaretle'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Uygulama erişimi kapatılır'), findsOneWidget);
    expect(find.text('Veda mesajını WhatsApp\'ta paylaş'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Ayrıldı'));
    await tester.pumpAndSettle();

    final r3 = (await repo.residents().first).firstWhere((r) => r.id == 'r3');
    expect(r3.active, isFalse);
    expect(r3.moveOutDate, isNotNull);
    final u = (await repo.users().first).firstWhere((u) => u.uid == DemoRepository.residentUid);
    expect(u.unitId, isNull, reason: 'taşınan kişinin uygulama erişimi kapanmalı');

    expect(find.text('Fatma Şahin'), findsNothing); // oturanlar listesinden çıktı
    await tester.drag(find.byType(ListView).first, const Offset(0, 3000)); // listenin başına dön
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Ayrılanlar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Ayrılanlar'));
    await tester.pumpAndSettle();
    expect(find.text('Fatma Şahin'), findsOneWidget);
    expect(find.textContaining('Ayrıldı ·'), findsOneWidget);

    // geri al
    await openMenuFor(tester, 'Fatma Şahin');
    await tester.tap(find.text('Tekrar aktif yap'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Aktif Yap'));
    await tester.pumpAndSettle();
    expect((await repo.residents().first).firstWhere((r) => r.id == 'r3').active, isTrue);
    expect((await repo.users().first).firstWhere((u) => u.uid == DemoRepository.residentUid).unitId, 'd03');
  });

  testWidgets('Yönetici adı/telefonu düzenler, bağlı uygulama hesabına da yansır', (tester) async {
    final (repo, _) = await boot(tester);
    await openMembers(tester);
    await openMenuFor(tester, 'Fatma Şahin');
    await tester.tap(find.text('Bilgileri düzenle'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Uygulama hesabı bağlı'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'Ad Soyad'), 'Fatma Şahin Yılmaz');
    await tester.enterText(find.widgetWithText(TextFormField, 'Telefon'), '5551234567');
    await tester.ensureVisible(find.text('Kaydet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
    final r3 = (await repo.residents().first).firstWhere((r) => r.id == 'r3');
    expect(r3.name, 'Fatma Şahin Yılmaz');
    expect(r3.phone, '05551234567');
    expect(r3.active, isTrue);
    final u = (await repo.users().first).firstWhere((u) => u.uid == DemoRepository.residentUid);
    expect(u.name, 'Fatma Şahin Yılmaz');
    expect(u.phone, '05551234567');
  });

  testWidgets('Hoş geldin metni düzenlenip kaydedilir', (tester) async {
    final (repo, _) = await boot(tester);
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Asistan')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hoşgeldin\n& Veda'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hoş geldin metnini düzenle'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Metin'), 'Hoş geldin {ad}! Daire {daire} artık senin.');
    await tester.pumpAndSettle();
    expect(find.text('Hoş geldin Ayşe Yılmaz! Daire 7 artık senin.'), findsOneWidget); // önizleme
    await tester.ensureVisible(find.text('Kaydet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
    expect((await repo.settings().first).welcomeTemplate, 'Hoş geldin {ad}! Daire {daire} artık senin.');
  });

  testWidgets('Yönetici duyuruyu silebilir', (tester) async {
    final (repo, _) = await boot(tester);
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute(builder: (_) => const AnnouncementsAdminScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Asansör Bakımı'), findsOneWidget);
    final before = (await repo.announcements().first).length;

    await tester.tap(find.byTooltip('Duyuruyu sil').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Sil'));
    await tester.pumpAndSettle();
    expect((await repo.announcements().first).length, before - 1);
  });
}

// ---------------------------------------------------------------- Ayrıldı / düzenleme
Future<void> openMembers(WidgetTester tester) async {
  await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Üyeler')));
  await tester.pumpAndSettle();
}

Future<void> openMenuFor(WidgetTester tester, String name) async {
  final tile = find.ancestor(of: find.text(name), matching: find.byType(ResidentTile)).first;
  await tester.ensureVisible(tile);
  await tester.pumpAndSettle();
  await tester.tap(find.descendant(of: tile, matching: find.byTooltip('İşlemler')));
  await tester.pumpAndSettle();
}
