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
import '../shared/attachments.dart';
import '../shared/ledger_views.dart';
import '../shared/widgets.dart';
import 'forms.dart';
import 'members_screen.dart';

void openUnit(BuildContext context, String unitId) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => UnitDetailScreen(unitId: unitId)));

class UnitDetailScreen extends ConsumerWidget {
  const UnitDetailScreen({super.key, required this.unitId});
  final String unitId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsValueProvider);
    final units = ref.watch(unitsProvider).value ?? const [];
    final unit = units.where((u) => u.id == unitId).firstOrNull;
    if (unit == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final residents = (ref.watch(residentsProvider).value ?? const []).where((r) => r.unitId == unitId).toList();
    final ledger = ledgerFor(ref.watch(ledgersProvider), unitId);
    final payments = (ref.watch(paymentsProvider).value ?? const []).where((p) => p.unitId == unitId).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    final repo = ref.read(repositoryProvider);
    // Daire tek hesap: malik ve kiracı aynı borcu görür; hatırlatma dairedeki herkese
    final reachable = residents.where((r) => r.active && r.phone.isNotEmpty).toList();
    final hasOther = ledger.charges.any((c) => c.target == PaymentTarget.other);

    return Scaffold(
      appBar: AppBar(
        title: Text('Daire ${unit.no}'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) async {
              switch (v) {
                case 'dues':
                  await _editDues(context, ref, unit, s);
                case 'interest':
                  final open = ledger.charges.where((c) => !c.charge.interestFree && c.interestAccrued > 0).toList();
                  if (open.isEmpty) {
                    showSnack(context, 'Silinecek faiz yok');
                    return;
                  }
                  if (await confirm(context, 'Faizi sil', 'Bu dairenin ${open.length} borcundaki gecikme tazminatı (${formatTL(ledger.interestDue)}) silinecek.', ok: 'Faizi Sil') &&
                      context.mounted) {
                    await guarded(context, () async {
                      for (final c in open) {
                        await repo.updateCharge(c.charge.copyWith(interestFree: true));
                      }
                    }, success: 'Gecikme tazminatı silindi');
                  }
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'dues', child: Text('Aylık aidat tutarını değiştir')),
              PopupMenuItem(value: 'interest', child: Text('Gecikme faizini sil')),
            ],
          ),
        ],
      ),
      body: Constrained(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 40), children: [
          DebtSummaryCard(ledger: ledger, title: 'Daire ${unit.no} • ${unit.floor}. Kat'),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.green),
                icon: const Icon(Icons.add_card),
                label: const Text('Ödeme Al'),
                onPressed: () => showPaymentSheet(context, unitId: unitId),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.orange),
                icon: const Icon(Icons.request_quote_outlined),
                label: const Text('Borç Ekle'),
                onPressed: () => showChargeSheet(context, unitId: unitId),
              ),
            ),
          ]),
          if (hasOther) ...[
            const SectionHeader('Borç Kalemleri'),
            for (final t in PaymentTarget.values) _TargetCard(unitId: unitId, target: t, ledger: ledger),
          ],
          if (ledger.hasDebt)
            for (final r in reachable)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.chat, color: AppColors.whatsapp),
                  label: Text('${r.name} (${r.type.label.toLowerCase()}) kişisine borç hatırlat'),
                  onPressed: () => openWhatsApp(context, r.phone, text: debtReminderText(s: s, unit: unit, name: r.name, ledger: ledger)),
                ),
              ),
          SectionHeader('Oturanlar', action: 'Ekle', onAction: () => showResidentSheet(context, unitId: unitId)),
          if (residents.isEmpty) const AppCard(child: Text('Bu daireye kayıtlı kişi yok.')),
          for (final r in residents) ResidentTile(resident: r, unitNo: unit.no),
          SectionHeader('Borçlar (${ledger.charges.length})'),
          if (ledger.charges.isEmpty) const AppCard(child: Text('Borç kaydı yok.')),
          for (final c in ledger.charges.reversed)
            ChargeTile(
              status: c,
              now: ledger.now,
              onMarkPaid: () => showPaymentSheet(
                context,
                unitId: unitId,
                target: c.target,
                suggestedAmount: c.remaining + (c.charge.interestFree ? 0 : c.interestAccrued),
                note: '${c.charge.title} — uygulama dışında ödendi',
              ),
              onDelete: () async {
                if (await confirm(context, 'Borcu sil', '"${c.charge.title}" (${formatTL(c.charge.amount)}) silinsin mi?') && context.mounted) {
                  await guarded(context, () => repo.deleteCharge(c.charge.id), success: 'Borç silindi');
                }
              },
            ),
          SectionHeader('Ödemeler (${payments.length})'),
          if (payments.isEmpty) const AppCard(child: Text('Ödeme kaydı yok.')),
          for (final p in payments)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppCard(
                padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                child: Row(children: [
                  CircleIcon(p.method == PaymentMethod.waiver ? Icons.money_off : Icons.check, color: AppColors.green, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Text(formatTL(p.amount), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.green)),
                        if (p.target != null) ...[
                          const SizedBox(width: 8),
                          Flexible(child: Pill(p.target!.label, color: AppColors.navyDark, bg: AppColors.greySoft)),
                        ],
                      ]),
                      Text('${fmtDate(p.date)} • ${p.method.label}${p.payerName.isEmpty ? '' : ' • ${p.payerName}'}',
                          style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                      if (p.note.isNotEmpty) Text(p.note, style: const TextStyle(fontSize: 13)),
                      if (p.attachmentIds.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: AttachmentList(ids: p.attachmentIds)),
                    ]),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: AppColors.red),
                    onPressed: () async {
                      if (await confirm(context, 'Ödemeyi sil', '${formatTL(p.amount)} tutarındaki ödeme silinsin mi? Daire borcu yeniden hesaplanır.') &&
                          context.mounted) {
                        await guarded(context, () async {
                          await repo.deletePayment(p.id);
                          if (p.noticeId != null) await repo.reopenNotice(p.noticeId!); // bildirim tekrar onay bekler
                        }, success: p.noticeId != null ? 'Ödeme silindi; bildirim tekrar onay bekliyor' : 'Ödeme silindi');
                      }
                    },
                  ),
                ]),
              ),
            ),
        ]),
      ),
    );
  }

  Future<void> _editDues(BuildContext context, WidgetRef ref, Unit unit, AppSettings s) async {
    final c = TextEditingController(text: unit.monthlyDues == null ? '' : formatTL(unit.monthlyDues!, symbol: false));
    var enabled = unit.duesEnabled;
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text('Daire ${unit.no} aidatı'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: c,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: 'Aylık aidat (₺)', helperText: 'Boş bırakılırsa varsayılan: ${formatTL(s.defaultDues)}'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Aidat uygulanır'),
              value: enabled,
              onChanged: (v) => set(() => enabled = v),
            ),
            const Text('Değişiklik sonraki ayın aidatından itibaren geçerli olur.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Kaydet')),
          ],
        ),
      ),
    );
    if (result != true || !context.mounted) return;
    final v = parseTL(c.text);
    await guarded(
      context,
      () => ref.read(repositoryProvider).saveUnit(unit.copyWith(monthlyDues: v, clearDues: v == null, duesEnabled: enabled)),
      success: 'Aidat tutarı güncellendi',
    );
  }
}

/// Bir borç kaleminin (aidat / demirbaş & ek ödeme) kartı: kalan borç ve ödeme al
class _TargetCard extends StatelessWidget {
  const _TargetCard({required this.unitId, required this.target, required this.ledger});
  final String unitId;
  final PaymentTarget target;
  final UnitLedger ledger;

  @override
  Widget build(BuildContext context) {
    final debt = ledger.dueFor(target);
    final overdue = ledger.overdueCharges.any((c) => c.target == target);
    final color = debt == 0 ? AppColors.green : (overdue ? AppColors.red : AppColors.orange);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        borderColor: color.withValues(alpha: 0.3),
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        child: Row(children: [
          CircleIcon(target == PaymentTarget.dues ? Icons.calendar_month_outlined : Icons.construction_outlined, color: color, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(target.label, style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(formatTL(debt), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: color)),
            ]),
          ),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40), foregroundColor: AppColors.green),
            icon: const Icon(Icons.add_card, size: 18),
            label: const Text('Ödeme Al'),
            onPressed: () => showPaymentSheet(context, unitId: unitId, target: target),
          ),
        ]),
      ),
    );
  }
}
