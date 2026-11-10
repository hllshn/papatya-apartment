import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:papatya_apt/core/ledger.dart';
import 'package:papatya_apt/core/reminders.dart';
import 'package:papatya_apt/data/demo_repository.dart';
import 'package:papatya_apt/data/models.dart';
import 'package:papatya_apt/data/providers.dart';
import 'package:papatya_apt/features/shared/ledger_views.dart';
import 'package:papatya_apt/main.dart';

const owner = ResidentType.owner;
const tenant = ResidentType.tenant;

Charge ch(String id, int amount, DateTime issue, {ResidentType? party, ChargeKind kind = ChargeKind.dues}) => Charge(
      id: id,
      unitId: 'd02',
      kind: kind,
      period: kind == ChargeKind.dues ? '${issue.year}-${issue.month.toString().padLeft(2, '0')}' : null,
      title: id,
      amount: amount,
      issueDate: issue,
      dueDate: issue.add(const Duration(days: 30)),
      party: party,
    );

Payment pay(int amount, DateTime date, {ResidentType? party}) =>
    Payment(id: 'p$amount${date.day}${party?.name}', unitId: 'd02', amount: amount, date: date, party: party);

UnitLedger run(List<Charge> c, List<Payment> p, DateTime now) =>
    computeUnitLedger(unitId: 'd02', charges: c, payments: p, now: now, interestEnabled: true, monthlyRate: 0.05);

void main() {
  setUpAll(() => initializeDateFormatting('tr_TR'));

  group('Malik / kiracı ayrı hesap', () {
    final oct = DateTime(2026, 10, 1);

    test('kiracı aidatı ödedi, malikin demirbaş borcu ayrı kalır', () {
      final l = run(
        [ch('aidat', 350000, oct, party: tenant), ch('demirbas', 1000000, oct, party: owner, kind: ChargeKind.extra)],
        [pay(350000, DateTime(2026, 10, 10), party: tenant)],
        DateTime(2026, 10, 20),
      );
      expect(l.party(tenant).totalDue, 0);
      expect(l.party(owner).totalDue, 1000000);
      expect(l.totalDue, 1000000);
      expect(l.hasPartySplit, isTrue);
    });

    test('kiracının fazla ödemesi malikin borcunu kapatmaz (kiracı avansı olarak kalır)', () {
      final l = run(
        [ch('aidat', 350000, oct, party: tenant), ch('demirbas', 500000, oct, party: owner, kind: ChargeKind.extra)],
        [pay(500000, DateTime(2026, 10, 10), party: tenant)],
        DateTime(2026, 10, 20),
      );
      expect(l.party(tenant).credit, 150000);
      expect(l.party(owner).totalDue, 500000);
    });

    test('sakin kendi payını + ortak borcu görür, diğer tarafınkini görmez', () {
      final l = run(
        [
          ch('aidat', 350000, oct, party: tenant),
          ch('demirbas', 500000, oct, party: owner, kind: ChargeKind.extra),
          ch('eski', 100000, DateTime(2026, 9, 1)), // taraf yok → ortak
        ],
        [],
        DateTime(2026, 10, 20),
      );
      final t = l.forViewer(tenant);
      expect(t.charges.map((c) => c.charge.id).toSet(), {'aidat', 'eski'});
      expect(t.principalDue, 450000);
      final o = l.forViewer(owner);
      expect(o.charges.map((c) => c.charge.id).toSet(), {'demirbas', 'eski'});
      expect(l.forViewer(null).charges.length, 3, reason: 'rolü bilinmeyen eski hesap tüm daireyi görür');
    });

    test('taraf belirtilmemiş eski kayıtlar eskisi gibi çalışır (ortak hesap)', () {
      final l = run([ch('a', 350000, oct)], [pay(350000, DateTime(2026, 10, 5))], DateTime(2026, 12, 1));
      expect(l.totalDue, 0);
      expect(l.hasPartySplit, isFalse);
    });

    test('her tarafın gecikme faizi kendi borcundan işler', () {
      final l = run(
        [ch('aidat', 300000, oct, party: tenant), ch('demirbas', 600000, oct, party: owner, kind: ChargeKind.extra)],
        [pay(300000, DateTime(2026, 10, 10), party: tenant)],
        DateTime(2026, 11, 30), // vade 31 Ekim → 30 gün gecikme
      );
      expect(l.party(tenant).interestDue, 0);
      expect(l.party(owner).interestDue, 30000); // 6.000 × %5
    });

    test('aidat sorumlusu: kiracı varsa kiracı, yoksa malik; ayrılan kiracı sayılmaz', () {
      final p = duesPayers(const [
        Resident(id: '1', name: 'M', phone: '', unitId: 'd01'),
        Resident(id: '2', name: 'M2', phone: '', unitId: 'd02'),
        Resident(id: '3', name: 'K2', phone: '', unitId: 'd02', type: tenant),
        Resident(id: '4', name: 'M3', phone: '', unitId: 'd03'),
        Resident(id: '5', name: 'K3', phone: '', unitId: 'd03', type: tenant, active: false),
      ]);
      expect(p, {'d01': owner, 'd02': tenant, 'd03': owner});
    });
  });

  test('Yönetici dairesi aylık aidattan muaf, kiracılı dairede aidat kiracıya yazılır', () {
    const units = [Unit(id: 'd01', no: 1, floor: 1), Unit(id: 'd02', no: 2, floor: 1)];
    const users = [
      AppUser(uid: 'm', name: 'Y', email: '', role: UserRole.manager, status: UserStatus.approved, unitId: 'd01'),
    ];
    List<Charge> build(AppSettings s) => buildDuesCharges(
          period: '2026-11',
          units: units,
          settings: s,
          existingChargeIds: const {},
          payerByUnit: const {'d02': ResidentType.tenant},
          exemptUnitIds: duesExemptUnits(s, users),
        );
    final list = build(const AppSettings());
    expect(list.map((c) => c.unitId), ['d02'], reason: 'yönetici dairesine aidat yazılmaz');
    expect(list.single.party, tenant);
    expect(build(const AppSettings(managerDuesExempt: false)).length, 2);
  });

  test('Kasa özeti: bakiye ve aylık toplamlar (borç silme gelir sayılmaz)', () {
    final c = CashSummary.from(
      payments: [
        pay(50000, DateTime(2026, 11, 3)),
        Payment(id: 'w', unitId: 'd02', amount: 99900, date: DateTime(2026, 11, 4), method: PaymentMethod.waiver),
      ],
      incomes: [Income(id: 'i', title: 'Devir', amount: 100000, date: DateTime(2026, 10, 1))],
      expenses: [Expense(id: 'e', title: 'Elektrik', category: 'Elektrik', amount: 30000, date: DateTime(2026, 11, 5))],
    );
    expect(c.balance, 120000);
    expect(c.income, {'2026-11': 50000, '2026-10': 100000});
    expect(c.expense, {'2026-11': 30000});
    expect(CashSummary.fromMap(c.toMap()), c);
  });

  test('Hatırlatma: tarafın borcu o tarafa gider, ortak borç herkese', () {
    PushUser pu(String uid, ResidentType? type) =>
        PushUser(AppUser(uid: uid, name: uid, email: '', status: UserStatus.approved, unitId: 'd02', residentType: type), ['t-$uid']);
    final plans = planReminders(
      settings: const AppSettings(),
      enabled: true,
      units: const [Unit(id: 'd02', no: 2, floor: 1)],
      users: [pu('malik', owner), pu('kiraci', tenant), pu('eski', null)],
      charges: [
        ch('aidat', 350000, DateTime(2026, 10, 1), party: tenant),
        ch('demirbas', 500000, DateTime(2026, 10, 1), party: owner, kind: ChargeKind.extra),
      ],
      payments: const [],
      now: DateTime(2026, 11, 1, 10),
    );
    final overdue = plans.where((p) => p.kind == ReminderKind.overdue).toList();
    expect(overdue.length, 2);
    final t = overdue.singleWhere((p) => p.key.contains('_tenant_'));
    expect(t.recipients.map((r) => r.uid).toSet(), {'kiraci', 'eski'});
    expect(t.body, contains('kiracı payı'));
    expect(t.body, contains('3.505,83 ₺'));
    final o = overdue.singleWhere((p) => p.key.contains('_owner_'));
    expect(o.recipients.map((r) => r.uid).toSet(), {'malik', 'eski'});
  });

  testWidgets('Daire detayı: malik/kiracı kartları ve "Ödendi olarak işaretle"', (tester) async {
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

    // Daire 2'ye malik borcu (demirbaş) ekle; aidatlar kiracıda (Can Yılmaz)
    await repo.addCharges([
      Charge(
        id: 'demirbas',
        unitId: 'd02',
        kind: ChargeKind.extra,
        title: 'Çatı demirbaş payı',
        amount: 120000,
        issueDate: DateTime.now(),
        dueDate: DateTime.now().add(const Duration(days: 30)),
        party: owner,
      ),
    ]);
    await tester.pumpAndSettle();

    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Aidatlar')));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Mehmet Kaya').first);
    await tester.pumpAndSettle();
    expect(find.text('Malik / Kiracı Borç Durumu'), findsOneWidget);
    expect(find.textContaining('Kiracı · Can Yılmaz'), findsOneWidget);

    final ownerBefore = ledgerFor(c.read(ledgersProvider), 'd02').party(owner).totalDue;
    expect(ownerBefore, 120000);

    // Demirbaş borcunun menüsünden "Ödendi olarak işaretle" → ödeme formu malik adına dolu gelir
    await tester.scrollUntilVisible(find.text('Çatı demirbaş payı'), 300, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    final tile = find.ancestor(of: find.text('Çatı demirbaş payı'), matching: find.byType(ChargeTile));
    expect(find.descendant(of: tile, matching: find.text('Sorumlu: Malik')), findsOneWidget);
    await tester.tap(find.descendant(of: tile, matching: find.byTooltip('Borç işlemleri')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('✓  Ödendi olarak işaretle'));
    await tester.pumpAndSettle();
    expect(find.text('Ödeme Al'), findsWidgets);
    expect(find.textContaining('uygulama dışında ödendi'), findsOneWidget);
    expect(find.textContaining('Ödeme yalnızca malik borçlarına sayılır'), findsOneWidget);
    await tester.ensureVisible(find.text('Ödemeyi Kaydet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ödemeyi Kaydet'));
    await tester.pumpAndSettle();

    final l = ledgerFor(c.read(ledgersProvider), 'd02');
    expect(l.party(owner).totalDue, 0);
    final p = (await repo.payments(unitId: 'd02').first).firstWhere((p) => p.note.contains('uygulama dışında'));
    expect(p.party, owner);
    expect(p.amount, 120000);
    expect(p.payerName, 'Mehmet Kaya');
  });
}
