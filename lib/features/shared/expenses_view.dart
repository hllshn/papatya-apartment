import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'attachments.dart';
import 'widgets.dart';

enum _CashTab { income, monthly, yearly }

/// Kasa defteri: "Gelirler", "Aylık Giderler" ve "Yıllık Giderler" sekmeleri.
/// Tüm onaylı kullanıcılar görür; gelir ve gider dekontları herkese açıktır.
/// Aidat tahsilatları daire bazında gösterilmez (gizlilik), yalnızca aylık toplamı görünür.
class ExpensesView extends ConsumerStatefulWidget {
  const ExpensesView({super.key, this.onEdit, this.onDelete, this.header});
  final Widget? header;
  final void Function(Expense e)? onEdit;
  final void Function(Expense e)? onDelete;
  @override
  ConsumerState<ExpensesView> createState() => _ExpensesViewState();
}

class _ExpensesViewState extends ConsumerState<ExpensesView> {
  _CashTab _tab = _CashTab.income;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  Widget build(BuildContext context) {
    final yearly = _tab == _CashTab.yearly;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 40), children: [
      if (widget.header != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: widget.header!),
      SegmentedButton<_CashTab>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: _CashTab.income, label: Text('Gelirler'), icon: Icon(Icons.arrow_downward)),
          ButtonSegment(value: _CashTab.monthly, label: Text('Aylık Giderler')),
          ButtonSegment(value: _CashTab.yearly, label: Text('Yıllık Giderler')),
        ],
        selected: {_tab},
        onSelectionChanged: (v) => setState(() => _tab = v.first),
      ),
      const SizedBox(height: 8),
      MonthNavigator(month: _month, yearOnly: yearly, onChanged: (m) => setState(() => _month = m)),
      ...(_tab == _CashTab.income ? _incomes() : _expenses(yearly ? ExpenseFrequency.yearly : ExpenseFrequency.monthly)),
    ]);
  }

  List<Widget> _incomes() {
    final all = ref.watch(incomesProvider).value ?? const <Income>[];
    final list = all.where((i) => sameMonth(i.date, _month)).toList()..sort((a, b) => b.date.compareTo(a.date));
    final other = list.fold<int>(0, (s, i) => s + i.amount);
    final summary = ref.watch(cashSummaryProvider).value;
    final total = summary?.income[periodKey(_month)] ?? other;
    final dues = (total - other).clamp(0, total);
    final yearTotal = summary == null
        ? all.where((i) => i.date.year == _month.year).fold<int>(0, (s, i) => s + i.amount)
        : summary.income.entries.where((e) => e.key.startsWith('${_month.year}-')).fold<int>(0, (s, e) => s + e.value);
    return [
      AppCard(
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${monthLabel(_month)} gelirleri', style: const TextStyle(color: AppColors.muted)),
              Text(formatTL(total), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.green)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${_month.year} toplam gelir', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            Text(formatTL(yearTotal), style: const TextStyle(fontWeight: FontWeight.w700)),
          ]),
        ]),
      ),
      const SizedBox(height: 12),
      if (dues > 0)
        _LineCard(
          icon: Icons.home_work_outlined,
          title: 'Aidat ve borç tahsilatları',
          subtitle: 'Dairelerden toplanan (daire bazında gösterilmez)',
          amount: dues,
        ),
      if (list.isEmpty && dues == 0) const EmptyState(icon: Icons.payments_outlined, text: 'Bu ay gelir kaydı yok'),
      for (final i in list)
        _LineCard(
          icon: Icons.payments_outlined,
          title: i.title,
          subtitle: 'Diğer gelir • ${fmtDate(i.date)}',
          note: i.note,
          amount: i.amount,
          attachmentIds: i.attachmentIds,
        ),
    ];
  }

  List<Widget> _expenses(ExpenseFrequency freq) {
    final all = ref.watch(expensesProvider).value ?? const [];
    final monthly = freq == ExpenseFrequency.monthly;
    final list = all
        .where((e) => e.frequency == freq && (monthly ? sameMonth(e.date, _month) : e.date.year == _month.year))
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    final total = list.fold<int>(0, (s, e) => s + e.amount);
    final yearTotal = all.where((e) => e.date.year == _month.year).fold<int>(0, (s, e) => s + e.amount);
    final byCat = <String, int>{};
    for (final e in list) {
      byCat[e.category] = (byCat[e.category] ?? 0) + e.amount;
    }
    return [
      AppCard(
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(monthly ? '${monthLabel(_month)} aylık giderleri' : '${_month.year} yıllık giderleri',
                  style: const TextStyle(color: AppColors.muted)),
              Text(formatTL(total), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.red)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${_month.year} toplam gider', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            Text(formatTL(yearTotal), style: const TextStyle(fontWeight: FontWeight.w700)),
          ]),
        ]),
      ),
      if (byCat.length > 1) ...[
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final e in (byCat.entries.toList()..sort((a, b) => b.value.compareTo(a.value))))
            Pill('${e.key}: ${formatTL(e.value)}', color: AppColors.navy, bg: Colors.white),
        ]),
      ],
      const SizedBox(height: 12),
      if (list.isEmpty)
        EmptyState(icon: Icons.receipt_long_outlined, text: monthly ? 'Bu ay aylık gider kaydı yok' : 'Bu yıl yıllık gider kaydı yok'),
      for (final e in list) ExpenseTile(expense: e, onEdit: widget.onEdit, onDelete: widget.onDelete),
    ];
  }
}

/// Gelir satırı (dekontlu)
class _LineCard extends StatelessWidget {
  const _LineCard({required this.icon, required this.title, required this.subtitle, required this.amount, this.note = '', this.attachmentIds = const []});
  final IconData icon;
  final String title;
  final String subtitle;
  final String note;
  final int amount;
  final List<String> attachmentIds;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: AppCard(
          padding: const EdgeInsets.all(14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleIcon(icon, color: AppColors.green, size: 46),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                const SizedBox(height: 2),
                Text(subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                if (note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(note, style: const TextStyle(fontSize: 13))),
                if (attachmentIds.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: AttachmentList(ids: attachmentIds)),
              ]),
            ),
            Text(formatTL(amount, showSign: true), style: const TextStyle(color: AppColors.green, fontWeight: FontWeight.w800, fontSize: 16)),
          ]),
        ),
      );
}

class ExpenseTile extends StatelessWidget {
  const ExpenseTile({super.key, required this.expense, this.onEdit, this.onDelete});
  final Expense expense;
  final void Function(Expense e)? onEdit;
  final void Function(Expense e)? onDelete;

  @override
  Widget build(BuildContext context) {
    final e = expense;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        onTap: onEdit == null ? null : () => onEdit!(e),
        padding: const EdgeInsets.fromLTRB(14, 14, 6, 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const CircleIcon(Icons.arrow_upward, color: AppColors.red, size: 46),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(e.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              const SizedBox(height: 2),
              Text('${e.category} • ${fmtDate(e.date)}', style: const TextStyle(color: AppColors.muted, fontSize: 13)),
              if (e.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(e.note, style: const TextStyle(fontSize: 13))),
              if (e.attachmentIds.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: AttachmentList(ids: e.attachmentIds)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(formatTL(-e.amount), style: const TextStyle(color: AppColors.red, fontWeight: FontWeight.w800, fontSize: 16)),
            ),
            if (onDelete != null)
              IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.delete_outline, color: AppColors.red), onPressed: () => onDelete!(e)),
          ]),
        ]),
      ),
    );
  }
}

/// Kasa özeti kartı (sakin ekranı): güncel bakiye + bu ayın gelir/gider toplamı.
class CashSummaryCard extends ConsumerWidget {
  const CashSummaryCard({super.key, this.onTap});
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(cashSummaryProvider).value;
    if (c == null) {
      return AppCard(onTap: onTap, child: const Text('Kasa bilgisi henüz yayınlanmadı.', style: TextStyle(color: AppColors.muted)));
    }
    final period = periodKey(DateTime.now());
    return AppCard(
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('APARTMAN KASASI', style: TextStyle(color: AppColors.muted, letterSpacing: 1.5, fontWeight: FontWeight.w600, fontSize: 12)),
        const SizedBox(height: 4),
        Text(formatTL(c.balance),
            style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: c.balance >= 0 ? AppColors.green : AppColors.red)),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(
            child: Text('Bu ay gelir: ${formatTL(c.income[period] ?? 0)}',
                style: const TextStyle(color: AppColors.green, fontWeight: FontWeight.w600, fontSize: 13)),
          ),
          Text('Bu ay gider: ${formatTL(c.expense[period] ?? 0)}',
              style: const TextStyle(color: AppColors.red, fontWeight: FontWeight.w600, fontSize: 13)),
        ]),
      ]),
    );
  }
}
