import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:papatya_apt/core/reminders.dart';
import 'package:papatya_apt/data/models.dart';

const s = AppSettings(paymentTermDays: 30);
final units = [for (var n = 1; n <= 3; n++) Unit(id: Unit.idFor(n), no: n, floor: Unit.floorFor(n))];

Charge dues(String unit, DateTime issue) => Charge(
      id: 'dues_${unit}_${issue.month}',
      unitId: unit,
      kind: ChargeKind.dues,
      period: '${issue.year}-${issue.month.toString().padLeft(2, '0')}',
      title: 'Aidat',
      amount: 350000,
      issueDate: issue,
      dueDate: issue.add(const Duration(days: 30)),
    );

PushUser pu(String uid, String? unit, {UserRole role = UserRole.resident, UserStatus status = UserStatus.approved}) =>
    PushUser(AppUser(uid: uid, name: uid, email: '', role: role, status: status, unitId: unit), ['tok-$uid']);

final users = [
  pu('u1', 'd01'),
  pu('u2', 'd02'),
  pu('u2b', 'd02'), // aynı dairede ikinci kişi (kiracı)
  pu('pend', 'd03', status: UserStatus.pending),
  pu('mgr', 'd03', role: UserRole.manager),
];

List<ReminderPlan> plan(DateTime now, {List<Payment> payments = const [], Set<String> sent = const {}, bool enabled = true}) =>
    planReminders(
      settings: s,
      enabled: enabled,
      units: units,
      users: users,
      charges: [for (final u in units) dues(u.id, DateTime(2026, 10, 1))], // son ödeme 31 Ekim
      payments: payments,
      now: now,
      alreadySent: sent,
    );

void main() {
  setUpAll(() => initializeDateFormatting('tr_TR'));

  test('vadeye 3 gün kala: tüm borçlu dairelere "yaklaşıyor"', () {
    final p = plan(DateTime(2026, 10, 28, 10));
    expect(p.map((e) => e.kind).toSet(), {ReminderKind.upcoming});
    expect(p.length, 3);
    expect(p.firstWhere((e) => e.unitId == 'd02').recipients.map((r) => r.uid), ['u2', 'u2b']);
  });

  test('30 gün dolunca (ertesi gün) gecikme bildirimi + yönetici özeti', () {
    final p = plan(DateTime(2026, 11, 1, 10));
    expect(p.where((e) => e.kind == ReminderKind.overdue).length, 3);
    final mgr = p.singleWhere((e) => e.kind == ReminderKind.managerSummary);
    expect(mgr.recipients.map((r) => r.uid), ['mgr']);
    expect(mgr.title, contains('3 dairenin'));
  });

  test('gecikmede haftada bir: 8. gün gönderilir, 2-7. günler gönderilmez', () {
    expect(plan(DateTime(2026, 11, 4, 10)).where((e) => e.kind == ReminderKind.overdue), isEmpty);
    final day8 = plan(DateTime(2026, 11, 8, 10)).where((e) => e.kind == ReminderKind.overdue).toList();
    expect(day8.length, 3);
    expect(day8.first.title, contains('8 gün'));
    expect(day8.first.body, contains('gecikme faizi'));
  });

  test('borcunu ödeyen daireye bildirim gitmez', () {
    final p = plan(DateTime(2026, 11, 1, 10),
        payments: [Payment(id: 'p', unitId: 'd01', amount: 350000, date: DateTime(2026, 10, 10))]);
    expect(p.where((e) => e.unitId == 'd01'), isEmpty);
    expect(p.where((e) => e.unitId == 'd02'), isNotEmpty);
  });

  test('aynı gün ikinci çalıştırma tekrar göndermez (reminderLog)', () {
    final first = plan(DateTime(2026, 11, 1, 10));
    final again = plan(DateTime(2026, 11, 1, 18), sent: first.map((e) => e.key).toSet());
    expect(again, isEmpty);
  });

  test('onay bekleyen kullanıcıya bildirim gitmez; başkasının borcu başkasına gitmez', () {
    final p = plan(DateTime(2026, 11, 1, 10));
    final d3 = p.singleWhere((e) => e.kind == ReminderKind.overdue && e.unitId == 'd03');
    expect(d3.recipients.map((r) => r.uid), ['mgr']); // yönetici aynı dairede oturuyor
    final d1 = p.singleWhere((e) => e.kind == ReminderKind.overdue && e.unitId == 'd01');
    expect(d1.recipients.map((r) => r.uid), ['u1']);
    expect(d1.body, contains('Daire 1'));
  });

  test('ayarlardan kapatılınca hiç bildirim yok', () {
    expect(plan(DateTime(2026, 11, 1, 10), enabled: false), isEmpty);
  });
}
