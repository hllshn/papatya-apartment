import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/dates.dart';
import '../../core/ledger.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'widgets.dart';

/// Mevcut borç + gecikme tazminatı özeti
class DebtSummaryCard extends ConsumerWidget {
  const DebtSummaryCard({super.key, required this.ledger, this.title = 'Güncel Borcunuz'});
  final UnitLedger ledger;
  final String title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsValueProvider);
    final debt = ledger.totalDue;
    final overdue = ledger.overdueCharges.isNotEmpty;
    final color = debt == 0 ? AppColors.green : (overdue ? AppColors.red : AppColors.orange);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: color.withValues(alpha: 0.35), width: 1.4),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(title, style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600))),
          Pill(
            debt == 0 ? 'Borç yok' : (overdue ? '${ledger.maxOverdueDays} gün gecikme' : 'Ödeme bekleniyor'),
            color: color,
            icon: debt == 0 ? Icons.check_circle_outline : (overdue ? Icons.warning_amber_rounded : Icons.schedule),
          ),
        ]),
        const SizedBox(height: 8),
        FittedBox(
          child: Text(formatTL(debt), style: TextStyle(fontSize: 38, fontWeight: FontWeight.w800, color: debt == 0 ? AppColors.green : AppColors.text)),
        ),
        if (ledger.credit > 0)
          Text('Avans (fazla ödeme): ${formatTL(ledger.credit)}', style: const TextStyle(color: AppColors.green, fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _Part('Anapara', formatTL(ledger.principalDue), AppColors.text)),
          Container(width: 1, height: 36, color: AppColors.border),
          Expanded(
            child: _Part(
              s.interestEnabled ? 'Gecikme Faizi (%${(s.monthlyInterestRate * 100).toStringAsFixed(s.monthlyInterestRate * 100 % 1 == 0 ? 0 : 1)}/ay)' : 'Gecikme Faizi',
              formatTL(ledger.interestDue),
              ledger.interestDue > 0 ? AppColors.red : AppColors.text,
            ),
          ),
          Container(width: 1, height: 36, color: AppColors.border),
          Expanded(
            child: _Part(
              overdue ? 'Gecikmiş' : 'Son Ödeme',
              overdue ? formatTL(ledger.overduePrincipal) : (ledger.nextDueDate == null ? '-' : fmtDateShort(ledger.nextDueDate!)),
              overdue ? AppColors.red : AppColors.text,
            ),
          ),
        ]),
      ]),
    );
  }
}

class _Part extends StatelessWidget {
  const _Part(this.label, this.value, this.color);
  final String label, value;
  final Color color;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Column(children: [
          FittedBox(child: Text(value, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: color))),
          const SizedBox(height: 2),
          Text(label, textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(color: AppColors.muted, fontSize: 11)),
        ]),
      );
}

/// Tek bir borç satırı (aidat / ek ödeme) — durum, kalan ve işleyen faiz
class ChargeTile extends StatelessWidget {
  const ChargeTile({
    super.key,
    required this.status,
    required this.now,
    this.onDelete,
    this.onMarkPaid,
    this.onChangeParty,
    this.showParty = false,
  });
  final ChargeStatus status;
  final DateTime now;
  final VoidCallback? onDelete;
  final VoidCallback? onMarkPaid; // yönetici: uygulama dışında ödendi
  final ValueChanged<ResidentType?>? onChangeParty; // yönetici: sorumluyu değiştir
  final bool showParty;

  @override
  Widget build(BuildContext context) {
    final c = status.charge;
    final late = status.overdueDays(now);
    final (label, color) = status.isPaid
        ? ('Ödendi', AppColors.green)
        : late > 0
            ? ('$late gün gecikti', AppColors.red)
            : status.isPartial
                ? ('Kısmi ödendi', AppColors.orange)
                : ('Bekliyor', AppColors.orange);
    final managed = onDelete != null || onMarkPaid != null || onChangeParty != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        padding: EdgeInsets.fromLTRB(14, 12, managed ? 4 : 14, 12),
        child: Row(children: [
          CircleIcon(status.isPaid ? Icons.check : Icons.receipt_long, color: color, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              if (showParty)
                Padding(
                  padding: const EdgeInsets.only(top: 2, bottom: 2),
                  child: Pill('Sorumlu: ${partyLabel(c.party)}',
                      color: c.party == ResidentType.tenant ? AppColors.blue : (c.party == null ? AppColors.muted : AppColors.navyDark),
                      bg: AppColors.greySoft),
                ),
              Text('Tutar ${formatTL(c.amount)} • Son ödeme ${fmtDateShort(c.dueDate)}', style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
              if (!status.isPaid && status.paid > 0)
                Text('Ödenen ${formatTL(status.paid)} • Kalan ${formatTL(status.remaining)}', style: const TextStyle(fontSize: 12.5)),
              if (status.interestAccrued > 0)
                Text(
                  c.interestFree ? 'Faiz silindi' : 'Gecikme faizi: ${formatTL(status.interestAccrued)}',
                  style: TextStyle(color: c.interestFree ? AppColors.muted : AppColors.red, fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Pill(label, color: color),
            if (managed)
              PopupMenuButton<String>(
                tooltip: 'Borç işlemleri',
                icon: const Icon(Icons.more_horiz, color: AppColors.muted),
                onSelected: (v) {
                  switch (v) {
                    case 'paid':
                      onMarkPaid?.call();
                    case 'owner':
                      onChangeParty?.call(ResidentType.owner);
                    case 'tenant':
                      onChangeParty?.call(ResidentType.tenant);
                    case 'shared':
                      onChangeParty?.call(null);
                    case 'delete':
                      onDelete?.call();
                  }
                },
                itemBuilder: (_) => [
                  if (onMarkPaid != null && !status.isPaid)
                    const PopupMenuItem(value: 'paid', child: Text('✓  Ödendi olarak işaretle')),
                  if (onChangeParty != null) ...[
                    if (c.party != ResidentType.owner) const PopupMenuItem(value: 'owner', child: Text('Sorumlu: Malik yap')),
                    if (c.party != ResidentType.tenant) const PopupMenuItem(value: 'tenant', child: Text('Sorumlu: Kiracı yap')),
                    if (c.party != null) const PopupMenuItem(value: 'shared', child: Text('Sorumlu: Ortak yap')),
                  ],
                  if (onDelete != null) const PopupMenuItem(value: 'delete', child: Text('Borcu sil', style: TextStyle(color: AppColors.red))),
                ],
              ),
          ]),
        ]),
      ),
    );
  }
}
