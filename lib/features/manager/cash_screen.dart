import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../shared/attachments.dart';
import '../shared/expenses_view.dart';
import '../shared/widgets.dart';
import 'forms.dart';
import 'manager_shell.dart';
import 'panel_screen.dart';
import 'sheets.dart';

enum _TxFilter { all, income, expense }

class CashScreen extends ConsumerStatefulWidget {
  const CashScreen({super.key});
  @override
  ConsumerState<CashScreen> createState() => _CashScreenState();
}

class _CashScreenState extends ConsumerState<CashScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  _TxFilter _filter = _TxFilter.all;

  @override
  Widget build(BuildContext context) {
    final balance = ref.watch(cashBalanceProvider);
    final all = ref.watch(cashTxProvider).where((t) => sameMonth(t.date, _month)).toList();
    final inc = all.where((t) => t.amount > 0).toList();
    final exp = all.where((t) => t.amount < 0).toList();
    final incSum = inc.fold<int>(0, (s, t) => s + t.amount);
    final expSum = exp.fold<int>(0, (s, t) => s + t.amount);
    final shown = switch (_filter) {
      _TxFilter.all => all,
      _TxFilter.income => inc,
      _TxFilter.expense => exp,
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Kasa'), actions: managerActions(context, ref)),
      body: Constrained(
        child: ListView(padding: const EdgeInsets.only(bottom: 40), children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
            child: Column(children: [
              const Text('GÜNCEL KASA BAKİYESİ', style: TextStyle(color: AppColors.muted, letterSpacing: 2, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Text(formatTL(balance),
                  style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: balance >= 0 ? AppColors.green : AppColors.red)),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.green, shape: const StadiumBorder()),
                    icon: const Icon(Icons.add),
                    label: const Text('Gelir'),
                    onPressed: () => _addIncome(context),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.red, shape: const StadiumBorder()),
                    icon: const Icon(Icons.remove),
                    label: const Text('Gider'),
                    onPressed: () => showExpenseSheet(context),
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                    icon: const Icon(Icons.calendar_month),
                    label: const Text('Gelir & Gider'),
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: const Text('Gelir & Gider Defteri')),
                        body: Constrained(child: ExpensesView(onEdit: (e) => showExpenseSheet(context, existing: e), onDelete: (e) => _deleteExpense(e))),
                      ),
                    )),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                    icon: const Icon(Icons.bar_chart),
                    label: const Text('Raporlar'),
                    onPressed: () => showSummarySheet(context, yearly: false),
                  ),
                ),
              ]),
            ]),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: MonthNavigator(
              month: _month,
              subtitle: '${formatTL(incSum, showSign: true)} | ${formatTL(expSum)}',
              onChanged: (m) => setState(() => _month = m),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              _chip('Tümü (${all.length})', _TxFilter.all, AppColors.navy),
              _chip('Gelirler (${inc.length})', _TxFilter.income, AppColors.green),
              _chip('Giderler (${exp.length})', _TxFilter.expense, AppColors.red),
            ]),
          ),
          if (shown.isEmpty) const EmptyState(icon: Icons.account_balance_wallet_outlined, text: 'Bu ay hareket yok'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(children: [
              for (final t in shown)
                TxTile(
                  title: t.title,
                  subtitle: t.subtitle,
                  amount: t.amount,
                  date: t.date,
                  badge: t.badge,
                  hasAttachment: t.attachmentIds.isNotEmpty,
                  onTap: () => _open(t),
                  onDelete: () => _delete(t),
                ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _chip(String label, _TxFilter f, Color color) {
    final sel = _filter == f;
    return Flexible(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: ChoiceChip(
          label: Text(label, overflow: TextOverflow.ellipsis),
          selected: sel,
          showCheckmark: false,
          selectedColor: color,
          labelStyle: TextStyle(color: sel ? Colors.white : color, fontWeight: FontWeight.w700),
          side: BorderSide(color: color.withValues(alpha: 0.5)),
          backgroundColor: color.withValues(alpha: 0.06),
          onSelected: (_) => setState(() => _filter = f),
        ),
      ),
    );
  }

  void _addIncome(BuildContext context) => showAppSheet(
        context,
        SheetScaffold(title: 'Gelir Türü', icon: Icons.add, iconColor: AppColors.green, children: [
          ListTile(
            leading: const CircleIcon(Icons.add_card, color: AppColors.green, size: 40),
            title: const Text('Aidat / Borç Tahsilatı'),
            subtitle: const Text('Daireye ödeme olarak işlenir'),
            onTap: () {
              Navigator.pop(context);
              showPaymentSheet(context);
            },
          ),
          ListTile(
            leading: const CircleIcon(Icons.payments_outlined, color: AppColors.teal, size: 40),
            title: const Text('Diğer Gelir'),
            subtitle: const Text('Devir, kira, faiz geliri vb.'),
            onTap: () {
              Navigator.pop(context);
              showIncomeSheet(context);
            },
          ),
        ]),
      );

  void _open(CashTx t) {
    final src = t.source;
    if (src is Expense) {
      showExpenseSheet(context, existing: src);
    } else if (t.attachmentIds.isNotEmpty) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => AttachmentViewer(id: t.attachmentIds.first)));
    }
  }

  Future<void> _deleteExpense(Expense e) async {
    if (!await confirm(context, 'Gideri sil', '"${e.title}" (${formatTL(e.amount)}) silinsin mi?') || !mounted) return;
    final repo = ref.read(repositoryProvider);
    await guarded(context, () async {
      await repo.deleteExpense(e.id);
      for (final a in e.attachmentIds) {
        await repo.deleteAttachment(a);
      }
    }, success: 'Gider silindi');
  }

  Future<void> _delete(CashTx t) async {
    final src = t.source;
    if (src is Expense) return _deleteExpense(src);
    if (!await confirm(context, 'Kaydı sil', '"${t.title}" (${formatTL(t.amount.abs())}) silinsin mi?') || !mounted) return;
    final repo = ref.read(repositoryProvider);
    await guarded(context, () async {
      if (src is Payment) {
        await repo.deletePayment(src.id);
        if (src.noticeId != null) await repo.reopenNotice(src.noticeId!); // bildirim tekrar onay bekler
      }
      if (src is Income) await repo.deleteIncome(src.id);
    }, success: 'Kayıt silindi');
  }
}
