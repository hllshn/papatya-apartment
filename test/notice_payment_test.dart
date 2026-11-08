import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:papatya_apt/core/ledger.dart';
import 'package:papatya_apt/core/reconcile.dart';
import 'package:papatya_apt/data/demo_repository.dart';
import 'package:papatya_apt/data/models.dart';
import 'package:papatya_apt/data/providers.dart';
import 'package:papatya_apt/main.dart';

const tenant = ResidentType.tenant;
const owner = ResidentType.owner;

// Canlıdaki durum: Kasım aidatı "ortak" (party null) oluştu, kiracı dekontla ödedi
final novDues = Charge(
  id: 'dues_d05_2026-11',
  unitId: 'd05',
  kind: ChargeKind.dues,
  period: '2026-11',
  title: 'Kasım 2026 Aidatı',
  amount: 50000,
  issueDate: DateTime(2026, 11, 1),
  dueDate: DateTime(2026, 12, 1),
);

UnitLedger run(List<Charge> c, List<Payment> p) => computeUnitLedger(
    unitId: 'd05', charges: c, payments: p, now: DateTime(2026, 11, 8), interestEnabled: true, monthlyRate: 0.05);

void main() {
  setUpAll(() => initializeDateFormatting('tr_TR'));

  group('Taraf ödemesi ortak borcu kapatır', () {
    test('canlıdaki durum: ortak aidat + kiracı ödemesi → borç kapanır', () {
      final l = run([novDues], [Payment(id: 'p', unitId: 'd05', amount: 50000, date: DateTime(2026, 11, 8), party: tenant)]);
      expect(l.totalDue, 0);
      expect(l.party(null).charges.single.isPaid, isTrue);
      expect(l.party(tenant).credit, 0, reason: 'aktarılan tutar avans olarak çift sayılmamalı');
      expect(l.forViewer(tenant).totalDue, 0, reason: 'kiracı kendi ekranında borçsuz görmeli');
    });

    test('fazlası sahibine avans olarak döner', () {
      final l = run([novDues], [Payment(id: 'p', unitId: 'd05', amount: 70000, date: DateTime(2026, 11, 8), party: tenant)]);
      expect(l.totalDue, 0);
      expect(l.party(tenant).credit, 20000);
      expect(l.credit, 20000);
    });

    test('önce kendi borcu, sonra ortak borç kapanır', () {
      final own = Charge(
        id: 'k',
        unitId: 'd05',
        kind: ChargeKind.other,
        title: 'Kiracı borcu',
        amount: 30000,
        issueDate: DateTime(2026, 11, 1),
        dueDate: DateTime(2026, 12, 1),
        party: tenant,
      );
      final l = run([novDues, own], [Payment(id: 'p', unitId: 'd05', amount: 40000, date: DateTime(2026, 11, 8), party: tenant)]);
      expect(l.party(tenant).totalDue, 0);
      expect(l.party(null).totalDue, 40000); // 50.000 - 10.000 aktarım
    });

    test('malik ödemesi kiracının kendi borcunu kapatmaz', () {
      final own = Charge(
        id: 'k',
        unitId: 'd05',
        kind: ChargeKind.other,
        title: 'Kiracı borcu',
        amount: 30000,
        issueDate: DateTime(2026, 11, 1),
        dueDate: DateTime(2026, 12, 1),
        party: tenant,
      );
      final l = run([own], [Payment(id: 'p', unitId: 'd05', amount: 30000, date: DateTime(2026, 11, 8), party: owner)]);
      expect(l.party(tenant).totalDue, 30000);
      expect(l.party(owner).credit, 30000);
    });
  });

  group('Onaylı bildirimin ödemesi her zaman var', () {
    final n = PaymentNotice(
      id: 'N1',
      unitId: 'd05',
      uid: 'u5',
      senderName: 'Halil Sahin',
      amount: 50000,
      date: DateTime(2026, 11, 8),
      attachmentIds: const ['a1'],
      status: NoticeStatus.approved,
    );
    final users = [const AppUser(uid: 'u5', name: 'H', email: '', status: UserStatus.approved, unitId: 'd05', residentType: tenant)];

    test('ödemesi olmayan onaylı bildirim için ödeme üretilir (gönderenin tarafıyla)', () {
      final m = missingNoticePayments(notices: [n], payments: const [], users: users);
      expect(m.single.id, 'notice_N1');
      expect(m.single.party, tenant);
      expect(m.single.amount, 50000);
      expect(m.single.attachmentIds, ['a1']);
    });

    test('ödemesi olan, bekleyen veya reddedilen bildirim için üretilmez', () {
      final paid = Payment(id: 'x', unitId: 'd05', amount: 50000, date: DateTime(2026, 11, 8), noticeId: 'N1');
      expect(missingNoticePayments(notices: [n], payments: [paid], users: users), isEmpty);
      final pending = PaymentNotice.fromMap('N2', {...n.toMap(), 'status': 'pending'});
      final rejected = PaymentNotice.fromMap('N3', {...n.toMap(), 'status': 'rejected'});
      expect(missingNoticePayments(notices: [pending, rejected], payments: const [], users: users), isEmpty);
    });
  });

  Future<(DemoRepository, ProviderContainer)> boot(WidgetTester tester, DemoRepository repo) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(overrides: [repositoryProvider.overrideWithValue(repo)], child: const PapatyaApp()));
    await tester.pumpAndSettle();
    repo.signInAs(DemoRepository.managerUid);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    return (repo, ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)));
  }

  testWidgets('Yönetici açılışında eksik ödeme otomatik tamamlanır, borç düşer', (tester) async {
    final repo = DemoRepository();
    // canlıdaki bozuk durumu oluştur: onaylı bildirim, ödeme yok
    final n = (await repo.notices().first).single;
    await repo.createNotice(PaymentNotice.fromMap(n.id, {...n.toMap(), 'status': 'approved'}));
    final (_, c) = await boot(tester, repo);
    final pays = await repo.payments(unitId: n.unitId).first;
    expect(pays.where((p) => p.id == 'notice_${n.id}'), hasLength(1));
    expect(find.textContaining('eksik ödeme kaydı tamamlandı'), findsNothing); // snackbar kapandı
    expect(ledgerFor(c.read(ledgersProvider), n.unitId).totalDue, lessThan(1000000));
  });

  testWidgets('Onaylama tek ödeme oluşturur; ödeme silinince bildirim tekrar onay bekler', (tester) async {
    final (repo, _) = await boot(tester, DemoRepository());
    await tester.tap(find.byTooltip('Onaylar ve bildirimler').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ödemeler (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Hangi borca sayılsın?'), findsOneWidget);
    await tester.tap(find.text('Onayla ve İşle'));
    await tester.pumpAndSettle();
    final n = (await repo.notices().first).single;
    expect(n.status, NoticeStatus.approved);
    final p = (await repo.payments(unitId: n.unitId).first).singleWhere((p) => p.noticeId == n.id);
    expect(p.id, 'notice_${n.id}');

    // ödemeyi sil → bildirim yeniden onay bekler (tutarsızlık kalmaz)
    await repo.deletePayment(p.id);
    await repo.reopenNotice(n.id);
    expect((await repo.notices().first).single.status, NoticeStatus.pending);
  });
}
