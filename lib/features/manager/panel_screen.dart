import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/contact.dart';
import '../../core/dates.dart';
import '../../core/ledger.dart';
import '../../core/messages.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../shared/widgets.dart';
import 'inbox_screen.dart';
import 'manager_shell.dart';
import 'unit_detail_screen.dart';

/// Kasa hareketlerini tek listede birleştirmek için
class CashTx {
  final String id;
  final String title;
  final String subtitle;
  final int amount; // + gelir, − gider
  final DateTime date;
  final String? badge;
  final List<String> attachmentIds;
  final Object source; // Payment | Income | Expense
  const CashTx(this.id, this.title, this.subtitle, this.amount, this.date, this.source, {this.badge, this.attachmentIds = const []});
}

final cashTxProvider = Provider<List<CashTx>>((ref) {
  final payments = ref.watch(paymentsProvider).value ?? const [];
  final incomes = ref.watch(incomesProvider).value ?? const [];
  final expenses = ref.watch(expensesProvider).value ?? const [];
  final units = {for (final u in ref.watch(unitsProvider).value ?? const <Unit>[]) u.id: u};
  final list = <CashTx>[
    for (final p in payments.where((p) => p.method.countsAsIncome))
      CashTx(p.id, 'Aidat Tahsilatı', '${p.payerName.isEmpty ? '' : '${p.payerName} '}(Daire ${units[p.unitId]?.no ?? '?'})', p.amount, p.date, p,
          attachmentIds: p.attachmentIds),
    for (final i in incomes) CashTx(i.id, i.title, i.note, i.amount, i.date, i, attachmentIds: i.attachmentIds),
    for (final e in expenses)
      CashTx(e.id, e.title, e.category, -e.amount, e.date, e, badge: e.frequency.label, attachmentIds: e.attachmentIds),
  ]..sort((a, b) => b.date.compareTo(a.date));
  return list;
});

class PanelScreen extends ConsumerWidget {
  const PanelScreen({super.key, required this.onNavigate});
  final ValueChanged<int> onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsValueProvider);
    final units = ref.watch(unitsProvider).value ?? const [];
    final residents = ref.watch(residentsProvider).value ?? const [];
    final ledgers = ref.watch(ledgersProvider);
    final balance = ref.watch(cashBalanceProvider);
    final txs = ref.watch(cashTxProvider);
    final tasks = ref.watch(tasksProvider).value ?? const [];
    final users = ref.watch(usersProvider).value ?? const [];
    final notices = ref.watch(noticesProvider).value ?? const [];
    final charges = ref.watch(chargesProvider).value ?? const [];
    final payments = ref.watch(paymentsProvider).value ?? const [];

    final now = DateTime.now();
    final period = periodKey(now);
    final debtors = units.where((u) => ledgerFor(ledgers, u.id).hasDebt).toList()
      ..sort((a, b) => ledgerFor(ledgers, b.id).totalDue.compareTo(ledgerFor(ledgers, a.id).totalDue));
    final overdueUnits = units.where((u) => ledgerFor(ledgers, u.id).overdueCharges.isNotEmpty).toList();
    final overdueTotal = overdueUnits.fold<int>(0, (s, u) => s + ledgerFor(ledgers, u.id).totalDue);
    final monthIncome = txs.where((t) => t.amount > 0 && sameMonth(t.date, now)).fold<int>(0, (s, t) => s + t.amount);
    final monthExpense = txs.where((t) => t.amount < 0 && sameMonth(t.date, now)).fold<int>(0, (s, t) => s + t.amount);
    final pendingTasks = tasks.where((t) => !t.done).toList();
    final pendingUsers = users.where((u) => u.status == UserStatus.pending).length;
    final pendingNotices = notices.where((n) => n.status == NoticeStatus.pending).length;

    var paidThisMonth = 0, unpaidThisMonth = 0;
    for (final u in units) {
      final st = ledgerFor(ledgers, u.id).statusForPeriod(period);
      if (st == null) continue;
      st.isPaid ? paidThisMonth++ : unpaidThisMonth++;
    }
    final totalCharged = charges.fold<int>(0, (s, c) => s + c.amount);
    final totalCollected = payments.fold<int>(0, (s, p) => s + p.amount);
    final collectionRate = totalCharged == 0 ? 100 : (totalCollected * 100 / totalCharged).clamp(0, 100).round();

    final todos = <Widget>[
      if (pendingUsers > 0)
        _TodoRow(Icons.person_add_alt, AppColors.blue, 'Onay bekleyen kullanıcı', '$pendingUsers kişi uygulamaya kayıt oldu', 'Gör',
            () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const InboxScreen()))),
      if (pendingNotices > 0)
        _TodoRow(Icons.receipt_long, AppColors.teal, 'Ödeme bildirimi', '$pendingNotices dekontlu ödeme bildirimi var', 'Gör',
            () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const InboxScreen()))),
      if (overdueUnits.isNotEmpty)
        _TodoRow(Icons.money_off, AppColors.orange, 'Geciken Aidatlar', '${overdueUnits.length} dairenin 30 günü dolan borcu var', 'Gör',
            () => onNavigate(1)),
      for (final t in pendingTasks.take(3))
        _TodoRow(Icons.checklist, AppColors.teal, t.title, 'Bekleyen görev', 'Tamamla',
            () => ref.read(repositoryProvider).saveTask(TodoTask(id: t.id, title: t.title, done: true, createdAt: t.createdAt))),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Panel'), actions: managerActions(context, ref)),
      body: Constrained(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: [
          _BalanceCard(balance: balance, rate: collectionRate),
          const SizedBox(height: 16),
          if (ref.watch(meProvider)?.unitId case final myUnit?) ...[
            _MyUnitCard(unitId: myUnit, ledger: ledgerFor(ledgers, myUnit)),
            const SizedBox(height: 16),
          ],
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.notifications_active, color: AppColors.navy),
                const SizedBox(width: 8),
                Text(todos.isEmpty ? 'Bugün iş yok 🎉' : 'Bugün ${todos.length} iş var',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              ]),
              ...todos,
            ]),
          ),
          const SizedBox(height: 16),
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text('${trMonths[now.month - 1]} Aidat Özeti', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
                Pill('${now.year}', color: AppColors.navy, bg: AppColors.blueSoft),
              ]),
              const SizedBox(height: 16),
              Row(children: [
                const Icon(Icons.warning_amber_rounded, color: AppColors.red),
                const SizedBox(width: 6),
                Expanded(
                  child: Text('Ödemeyen: $unpaidThisMonth Daire',
                      overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.red, fontWeight: FontWeight.w700, fontSize: 16)),
                ),
                Pill('Ödeyen: $paidThisMonth', color: AppColors.green, bg: AppColors.greenSoft, icon: Icons.check_circle_outline),
              ]),
              const SizedBox(height: 16),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.red),
                icon: const Icon(Icons.arrow_forward),
                label: const Text('Borçluları Gör ve Hatırlat'),
                onPressed: () => onNavigate(1),
              ),
              const SizedBox(height: 12),
              _YearDots(onTap: () => onNavigate(1)),
            ]),
          ),
          const SizedBox(height: 16),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.85,
            children: [
              StatCard(icon: Icons.warning_amber_rounded, label: 'Geciken Alacak', value: formatTL(overdueTotal), color: AppColors.red, highlight: overdueTotal > 0, onTap: () => onNavigate(1)),
              StatCard(icon: Icons.trending_up, label: 'Aylık Gelir', value: formatTL(monthIncome, showSign: true), color: AppColors.green, onTap: () => onNavigate(3)),
              StatCard(icon: Icons.trending_down, label: 'Aylık Gider', value: formatTL(monthExpense), color: AppColors.orange, onTap: () => onNavigate(3)),
              StatCard(icon: Icons.checklist_rtl, label: 'Bekleyen Görev', value: '${pendingTasks.length}', color: AppColors.blue, onTap: () => onNavigate(4)),
            ],
          ),
          SectionHeader('Borçlu Daireler (${debtors.length})', icon: Icons.money_off, color: AppColors.red, action: 'Tümü', onAction: () => onNavigate(1)),
          if (debtors.isEmpty)
            const AppCard(child: Text('Borçlu daire yok 🎉', textAlign: TextAlign.center))
          else
            SizedBox(
              height: 168,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: debtors.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (_, i) {
                  final u = debtors[i];
                  final l = ledgerFor(ledgers, u.id);
                  final r = primaryResident(residents, u.id);
                  return SizedBox(
                    width: 170,
                    child: AppCard(
                      borderColor: AppColors.red.withValues(alpha: 0.15),
                      onTap: () => openUnit(context, u.id),
                      padding: const EdgeInsets.all(12),
                      child: Column(children: [
                        Text('Daire ${u.no}', style: const TextStyle(color: AppColors.red, fontWeight: FontWeight.w700, fontSize: 16)),
                        const SizedBox(height: 4),
                        Text(r?.name ?? '-', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                        Text(formatTL(l.totalDue), style: const TextStyle(color: AppColors.muted)),
                        const Spacer(),
                        SizedBox(
                          width: double.infinity,
                          child: TextButton.icon(
                            style: TextButton.styleFrom(backgroundColor: AppColors.redSoft, foregroundColor: AppColors.red),
                            icon: const Icon(Icons.notifications_active, size: 18),
                            label: const Text('Hatırlat'),
                            onPressed: r == null
                                ? null
                                : () => openWhatsApp(context, r.phone, text: debtReminderText(s: s, unit: u, name: r.name, ledger: l.forViewer(r.type))),
                          ),
                        ),
                      ]),
                    ),
                  );
                },
              ),
            ),
          SectionHeader('Son Kasa Hareketleri', action: 'Tümü', onAction: () => onNavigate(3)),
          if (txs.isEmpty) const EmptyState(icon: Icons.account_balance_wallet_outlined, text: 'Henüz kasa hareketi yok'),
          for (final t in txs.take(6))
            TxTile(title: t.title, subtitle: t.subtitle, amount: t.amount, date: t.date, badge: t.badge, hasAttachment: t.attachmentIds.isNotEmpty),
        ]),
      ),
    );
  }
}

/// Yöneticinin kendi dairesinin borcu
class _MyUnitCard extends StatelessWidget {
  const _MyUnitCard({required this.unitId, required this.ledger});
  final String unitId;
  final UnitLedger ledger;
  @override
  Widget build(BuildContext context) {
    final no = int.tryParse(unitId.substring(1)) ?? 0;
    final debt = ledger.totalDue;
    final overdue = ledger.overdueCharges.isNotEmpty;
    final color = debt == 0 ? AppColors.green : (overdue ? AppColors.red : AppColors.orange);
    return AppCard(
      onTap: () => openUnit(context, unitId),
      borderColor: color.withValues(alpha: 0.35),
      child: Row(children: [
        CircleIcon(Icons.home_rounded, color: color),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Benim Dairem • Daire $no', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            Text(
              debt == 0
                  ? 'Borcunuz yok'
                  : '${formatTL(debt)}${ledger.interestDue > 0 ? ' (faiz ${formatTL(ledger.interestDue)} dahil)' : ''}'
                      '${overdue ? ' • ${ledger.maxOverdueDays} gün gecikme' : ''}',
              style: TextStyle(color: color, fontWeight: FontWeight.w600),
            ),
          ]),
        ),
        const Icon(Icons.chevron_right, color: AppColors.grey),
      ]),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.balance, required this.rate});
  final int balance;
  final int rate;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: const LinearGradient(colors: [Color(0xFF4A5D7E), Color(0xFF4F5BFF)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          boxShadow: [BoxShadow(color: const Color(0xFF4F5BFF).withValues(alpha: 0.25), blurRadius: 18, offset: const Offset(0, 8))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('KASA BAKİYESİ', style: TextStyle(color: Colors.white.withValues(alpha: 0.85), letterSpacing: 2, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          FittedBox(
            child: Text(formatTL(balance), style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(20)),
            child: Text('Tahsilat: %$rate', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
          ),
        ]),
      );
}

class _TodoRow extends StatelessWidget {
  const _TodoRow(this.icon, this.color, this.title, this.subtitle, this.action, this.onTap);
  final IconData icon;
  final Color color;
  final String title, subtitle, action;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Row(children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
              Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
            ]),
          ),
          TextButton(
            style: TextButton.styleFrom(backgroundColor: color.withValues(alpha: 0.12), foregroundColor: color),
            onPressed: onTap,
            child: Text(action, style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ]),
      );
}

/// Bu yılın 12 ayı için tahsilat durumu noktaları
class _YearDots extends ConsumerWidget {
  const _YearDots({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final units = ref.watch(unitsProvider).value ?? const [];
    final ledgers = ref.watch(ledgersProvider);
    final now = DateTime.now();
    Color colorFor(int m) {
      final p = periodKey(DateTime(now.year, m));
      var total = 0, unpaid = 0, overdue = 0;
      for (final u in units) {
        final st = ledgerFor(ledgers, u.id).statusForPeriod(p);
        if (st == null) continue;
        total++;
        if (!st.isPaid) unpaid++;
        if (st.isOverdue(now)) overdue++;
      }
      if (total == 0) return AppColors.greySoft;
      if (overdue > 0) return AppColors.red;
      if (unpaid > 0) return AppColors.orange;
      return AppColors.green;
    }

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
        child: Row(children: [
          const CircleIcon(Icons.grid_view_rounded, color: AppColors.navy, size: 40),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Yıllık Aidat Matrisi', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Row(children: [
                for (var m = 1; m <= 12; m++)
                  Expanded(
                    child: Column(children: [
                      Container(width: 14, height: 14, decoration: BoxDecoration(color: colorFor(m), shape: BoxShape.circle)),
                      const SizedBox(height: 2),
                      Text(trMonthsShort[m - 1], style: const TextStyle(fontSize: 10, color: AppColors.muted)),
                    ]),
                  ),
              ]),
            ]),
          ),
          const Icon(Icons.chevron_right, color: AppColors.grey),
        ]),
      ),
    );
  }
}
