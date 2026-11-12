import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/ledger.dart';
import 'models.dart';
import 'repository.dart';

/// main.dart içinde Firestore veya Demo gerçeklemesiyle override edilir.
final repositoryProvider = Provider<Repository>((ref) => throw UnimplementedError('repositoryProvider override edilmeli'));

final authUserProvider = StreamProvider<AppUser?>((ref) => ref.watch(repositoryProvider).currentUser());

/// Oturumdaki kullanıcı (yüklenmediyse null)
final meProvider = Provider<AppUser?>((ref) => ref.watch(authUserProvider).value);

/// Veri kapsamı: yönetici → null (tüm daireler), sakin → kendi dairesi.
/// Onaylanmamış kullanıcı için '__none__' döner, hiçbir kayıt gelmez.
final scopeUnitIdProvider = Provider<String?>((ref) {
  final me = ref.watch(meProvider);
  if (me == null || !me.isApproved) return '__none__';
  if (me.isManager) return null;
  return me.unitId ?? '__none__';
});

final isManagerProvider = Provider<bool>((ref) => ref.watch(meProvider)?.isManager ?? false);

final settingsProvider = StreamProvider<AppSettings>((ref) => ref.watch(repositoryProvider).settings());
final settingsValueProvider = Provider<AppSettings>((ref) => ref.watch(settingsProvider).value ?? const AppSettings());

final unitsProvider = StreamProvider<List<Unit>>((ref) => ref.watch(repositoryProvider).units());

/// Aylık aidattan muaf daireler (yöneticinin dairesi)
final duesExemptUnitsProvider = Provider<Set<String>>(
    (ref) => duesExemptUnits(ref.watch(settingsValueProvider), ref.watch(usersProvider).value ?? const []));

/// Yöneticiye özel akışlar: sakinler için boş liste (güvenlik kuralları zaten engeller).
Stream<List<T>> _managerOnly<T>(Ref ref, Stream<List<T>> Function(Repository) f) {
  if (!ref.watch(isManagerProvider)) return Stream.value(<T>[]);
  return f(ref.watch(repositoryProvider));
}

final residentsProvider = StreamProvider<List<Resident>>((ref) => _managerOnly(ref, (r) => r.residents()));
final usersProvider = StreamProvider<List<AppUser>>((ref) => _managerOnly(ref, (r) => r.users()));
final tasksProvider = StreamProvider<List<TodoTask>>((ref) => _managerOnly(ref, (r) => r.tasks()));

final chargesProvider = StreamProvider<List<Charge>>((ref) {
  final scope = ref.watch(scopeUnitIdProvider);
  if (scope == '__none__') return Stream.value(const []);
  return ref.watch(repositoryProvider).charges(unitId: scope);
});

final paymentsProvider = StreamProvider<List<Payment>>((ref) {
  final scope = ref.watch(scopeUnitIdProvider);
  if (scope == '__none__') return Stream.value(const []);
  return ref.watch(repositoryProvider).payments(unitId: scope);
});

final noticesProvider = StreamProvider<List<PaymentNotice>>((ref) {
  final scope = ref.watch(scopeUnitIdProvider);
  if (scope == '__none__') return Stream.value(const []);
  return ref.watch(repositoryProvider).notices(unitId: scope);
});

/// Giderler tüm onaylı kullanıcılara açıktır (şeffaflık).
final expensesProvider = StreamProvider<List<Expense>>((ref) {
  if (ref.watch(scopeUnitIdProvider) == '__none__') return Stream.value(const []);
  return ref.watch(repositoryProvider).expenses();
});

/// Aidat dışı gelirler (dekontlarıyla) de tüm onaylı kullanıcılara açıktır.
final incomesProvider = StreamProvider<List<Income>>((ref) {
  if (ref.watch(scopeUnitIdProvider) == '__none__') return Stream.value(const []);
  return ref.watch(repositoryProvider).incomes();
});

final announcementsProvider = StreamProvider<List<Announcement>>((ref) {
  if (ref.watch(scopeUnitIdProvider) == '__none__') return Stream.value(const []);
  return ref.watch(repositoryProvider).announcements().map((l) => l..sort((a, b) => b.createdAt.compareTo(a.createdAt)));
});

final pollsProvider = StreamProvider<List<Poll>>((ref) {
  if (ref.watch(scopeUnitIdProvider) == '__none__') return Stream.value(const []);
  return ref.watch(repositoryProvider).polls().map((l) => l..sort((a, b) => b.createdAt.compareTo(a.createdAt)));
});

final votesProvider = StreamProvider.family<List<Vote>, String>((ref, pollId) => ref.watch(repositoryProvider).votes(pollId));

/// Daire bazında cari hesaplar (yönetici: 16 daire, sakin: kendi dairesi).
final ledgersProvider = Provider<Map<String, UnitLedger>>((ref) {
  final charges = ref.watch(chargesProvider).value ?? const [];
  final payments = ref.watch(paymentsProvider).value ?? const [];
  final s = ref.watch(settingsValueProvider);
  final now = DateTime.now();
  final ids = {...charges.map((c) => c.unitId), ...payments.map((p) => p.unitId)};
  return {
    for (final id in ids)
      id: computeUnitLedger(
        unitId: id,
        charges: charges,
        payments: payments,
        now: now,
        interestEnabled: s.interestEnabled,
        monthlyRate: s.monthlyInterestRate,
      ),
  };
});

UnitLedger ledgerFor(Map<String, UnitLedger> m, String unitId) => m[unitId] ?? UnitLedger.empty(unitId, DateTime.now());

/// Kasa bakiyesi = aidat tahsilatları (borç silme hariç) + diğer gelirler − giderler
final cashBalanceProvider = Provider<int>((ref) {
  final payments = ref.watch(paymentsProvider).value ?? const [];
  final incomes = ref.watch(incomesProvider).value ?? const [];
  final expenses = ref.watch(expensesProvider).value ?? const [];
  return payments.where((p) => p.method.countsAsIncome).fold<int>(0, (s, p) => s + p.amount) +
      incomes.fold<int>(0, (s, i) => s + i.amount) -
      expenses.fold<int>(0, (s, e) => s + e.amount);
});

/// Sakinlere açık kasa özeti (bakiye + aylık gelir/gider toplamları)
final cashSummaryProvider = StreamProvider<CashSummary?>((ref) {
  if (ref.watch(scopeUnitIdProvider) == '__none__') return Stream.value(null);
  return ref.watch(repositoryProvider).cashSummary();
});

/// Yönetici: yayınlanması gereken güncel kasa özeti.
/// Veriler henüz yüklenmediyse veya yayındaki özet zaten güncelse null.
final cashSummaryToPublishProvider = Provider<CashSummary?>((ref) {
  if (!ref.watch(isManagerProvider)) return null;
  final payments = ref.watch(paymentsProvider);
  final incomes = ref.watch(incomesProvider);
  final expenses = ref.watch(expensesProvider);
  final published = ref.watch(cashSummaryProvider);
  if (!payments.hasValue || !incomes.hasValue || !expenses.hasValue || !published.hasValue) return null;
  final next = CashSummary.from(payments: payments.value!, incomes: incomes.value!, expenses: expenses.value!);
  return next == published.value ? null : next;
});
