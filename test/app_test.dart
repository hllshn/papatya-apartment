import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:papatya_apt/data/demo_repository.dart';
import 'package:papatya_apt/data/models.dart';
import 'package:papatya_apt/data/providers.dart';
import 'package:papatya_apt/main.dart';

Future<DemoRepository> pumpApp(WidgetTester tester, {String? as}) async {
  await initializeDateFormatting('tr_TR');
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.6;
  addTearDown(tester.view.reset);
  final repo = DemoRepository();
  await tester.pumpWidget(ProviderScope(overrides: [repositoryProvider.overrideWithValue(repo)], child: const PapatyaApp()));
  await tester.pumpAndSettle();
  if (as != null) {
    repo.signInAs(as);
    await tester.pumpAndSettle();
  }
  return repo;
}

/// Provider'ı canlı tutup akışın ilk değerini bekler (fake-async uyumlu).
Future<T> readP<T>(WidgetTester tester, ProviderContainer c, StreamProvider<T> p) async {
  final sub = c.listen(p, (_, _) {});
  await tester.pumpAndSettle();
  final v = c.read(p).value as T;
  sub.close();
  return v;
}

Future<void> tapNav(WidgetTester tester, String label) async {
  await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(label)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('giriş ekranı demo modunu gösterir', (tester) async {
    await pumpApp(tester);
    expect(find.text('Papatya Apartmanı'), findsOneWidget);
    expect(find.text('Yönetici olarak dene'), findsOneWidget);
  });

  testWidgets('yönetici tüm sekmeleri gezebilir', (tester) async {
    await pumpApp(tester, as: DemoRepository.managerUid);
    expect(find.text('KASA BAKİYESİ'), findsOneWidget);
    expect(find.textContaining('Bugün'), findsOneWidget);

    await tapNav(tester, 'Aidatlar');
    expect(find.text('Rapor Paylaş'), findsOneWidget);
    await tester.tap(find.text('Yıllık Matris'));
    await tester.pumpAndSettle();
    expect(find.text('D16'), findsOneWidget);

    await tapNav(tester, 'Üyeler');
    expect(find.text('Oturan'), findsOneWidget);
    expect(find.text('Ayrılan'), findsOneWidget);
    expect(find.text('Can Yılmaz'), findsOneWidget);

    await tapNav(tester, 'Kasa');
    expect(find.text('GÜNCEL KASA BAKİYESİ'), findsOneWidget);

    await tapNav(tester, 'Asistan');
    expect(find.text('Hızlı İşlemler'), findsOneWidget);
    expect(find.text('Bina içi boyanacak'), findsOneWidget);
  });

  testWidgets('yönetici daire detayından ödeme alır, borç kapanır', (tester) async {
    final repo = await pumpApp(tester, as: DemoRepository.managerUid);
    final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
    final before = ledgerFor(container.read(ledgersProvider), 'd11').totalDue;
    expect(before, greaterThan(0));

    await repo.addPayment(Payment(id: 'tp', unitId: 'd11', amount: before, date: DateTime.now(), party: ResidentType.owner));
    await tester.pumpAndSettle();
    expect(ledgerFor(container.read(ledgersProvider), 'd11').totalDue, 0);
  });

  testWidgets('sakin yalnızca kendi dairesini görür', (tester) async {
    await pumpApp(tester, as: DemoRepository.residentUid);
    final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));

    final charges = await readP(tester, container, chargesProvider);
    expect(charges, isNotEmpty);
    expect(charges.every((c) => c.unitId == 'd03'), isTrue, reason: 'başka dairenin borcu sızmamalı');
    expect((await readP(tester, container, paymentsProvider)).every((p) => p.unitId == 'd03'), isTrue);
    expect(await readP(tester, container, residentsProvider), isEmpty, reason: 'sakin kişi listesini görmemeli');
    expect(await readP(tester, container, incomesProvider), isNotEmpty, reason: 'gelirler herkese açık');
    expect(await readP(tester, container, usersProvider), isEmpty);

    expect(find.text('Güncel Borcunuz'), findsOneWidget);
    expect(find.text('IBAN Kopyala'), findsOneWidget);
    expect(find.text('TR89 0006 4000 0015 3005 5383 61'), findsOneWidget);

    await tapNav(tester, 'Borcum');
    expect(find.textContaining('Ödenmemiş Borçlar'), findsOneWidget);
    await tapNav(tester, 'Kasa');
    expect(find.text('Aylık Giderler'), findsOneWidget);
    expect(find.text('APARTMAN KASASI'), findsWidgets, reason: 'sakin kasa bakiyesini görür');
    await tester.tap(find.text('Yıllık Giderler'));
    await tester.pumpAndSettle();
    await tapNav(tester, 'Duyurular');
    expect(find.text('Açık Oylamalar'), findsOneWidget);
    await tapNav(tester, 'Profil');
    expect(find.text('Çıkış Yap'), findsOneWidget);
  });

  testWidgets('onay bekleyen kullanıcı veri göremez', (tester) async {
    await pumpApp(tester, as: DemoRepository.pendingUid);
    expect(find.text('Hesap Onayı'), findsOneWidget);
    final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
    expect(await readP(tester, container, chargesProvider), isEmpty);
    expect(await readP(tester, container, expensesProvider), isEmpty);
    expect(await readP(tester, container, announcementsProvider), isEmpty);
  });

  testWidgets('yönetici kullanıcıyı onaylar ve daireye bağlar', (tester) async {
    final repo = await pumpApp(tester, as: DemoRepository.managerUid);
    await tester.tap(find.byTooltip('Onaylar ve bildirimler').first);
    await tester.pumpAndSettle();
    expect(find.text('Deniz Acar'), findsOneWidget);
    await tester.tap(find.text('Onayla').first);
    await tester.pumpAndSettle();
    final users = await repo.users().first;
    final u = users.firstWhere((e) => e.uid == DemoRepository.pendingUid);
    expect(u.status, UserStatus.approved);
    expect(u.unitId, 'd09');
  });
}
