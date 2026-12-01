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
import 'manager_shell.dart';
import 'unit_detail_screen.dart';

class DuesScreen extends ConsumerStatefulWidget {
  const DuesScreen({super.key});
  @override
  ConsumerState<DuesScreen> createState() => _DuesScreenState();
}

class _DuesScreenState extends ConsumerState<DuesScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  bool _matrix = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Aidatlar'), actions: managerActions(context, ref)),
      body: Constrained(
        maxWidth: 900,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Liste'), icon: Icon(Icons.list)),
                ButtonSegment(value: true, label: Text('Yıllık Matris'), icon: Icon(Icons.grid_on)),
              ],
              selected: {_matrix},
              onSelectionChanged: (v) => setState(() => _matrix = v.first),
            ),
          ),
          Expanded(child: _matrix ? _MatrixView(year: _month.year, onYear: (y) => setState(() => _month = DateTime(y, _month.month))) : _listView()),
        ]),
      ),
    );
  }

  Widget _listView() {
    final s = ref.watch(settingsValueProvider);
    final units = ref.watch(unitsProvider).value ?? const [];
    final residents = ref.watch(residentsProvider).value ?? const [];
    final ledgers = ref.watch(ledgersProvider);
    final period = periodKey(_month);
    final now = DateTime.now();

    var paid = 0, unpaid = 0, collected = 0, outstanding = 0;
    for (final u in units) {
      final st = ledgerFor(ledgers, u.id).statusForPeriod(period);
      if (st == null) continue;
      if (st.isPaid) {
        paid++;
      } else {
        unpaid++;
        outstanding += st.remaining;
      }
      collected += st.paid > st.charge.amount ? st.charge.amount : st.paid;
    }
    final hasDues = paid + unpaid > 0;
    // Tüm dairelerin toplam alacağı: geçmiş aylar, demirbaş/ek ödemeler ve faiz dahil
    final all = [for (final u in units) ledgerFor(ledgers, u.id)];
    int sumOf(int Function(UnitLedger) f) => all.fold(0, (t, l) => t + f(l));
    final totalDue = sumOf((l) => l.totalDue);
    final duesDue = sumOf((l) => l.dueFor(PaymentTarget.dues));
    final otherDue = sumOf((l) => l.dueFor(PaymentTarget.other));
    final overdueUnits = units.where((u) => ledgerFor(ledgers, u.id).overdueCharges.isNotEmpty).toList();

    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
      MonthNavigator(month: _month, onChanged: (m) => setState(() => _month = m)),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: _MiniStat('Ödeyen', '$paid', AppColors.green)),
        const SizedBox(width: 8),
        Expanded(child: _MiniStat('Ödemeyen', '$unpaid', AppColors.red)),
        const SizedBox(width: 8),
        Expanded(child: _MiniStat('Tahsilat', formatTL(collected), AppColors.blue)),
        const SizedBox(width: 8),
        Expanded(child: _MiniStat('Bu ay kalan', formatTL(outstanding), AppColors.orange)),
      ]),
      const SizedBox(height: 8),
      AppCard(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Expanded(child: Text('Toplam kalan borç', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
            Text(formatTL(totalDue), style: const TextStyle(color: AppColors.red, fontWeight: FontWeight.w800, fontSize: 18)),
          ]),
          const SizedBox(height: 2),
          Text('Tüm daireler, geçmiş aylar dahil • Aidat ${formatTL(duesDue)} • Demirbaş ${formatTL(otherDue)}',
              style: const TextStyle(color: AppColors.muted, fontSize: 12)),
        ]),
      ),
      const SizedBox(height: 12),
      if (!hasDues)
        AppCard(
          child: Column(children: [
            Text('${monthLabel(_month)} için aidat oluşturulmamış.', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.icon(
              icon: const Icon(Icons.playlist_add),
              label: const Text('Aidatları Oluştur'),
              onPressed: () => _generate(period, units, s),
            ),
          ]),
        )
      else
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.share, color: AppColors.green),
              label: const Text('Rapor Paylaş'),
              onPressed: () => _showReport(period, units, residents, ledgers, s),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.playlist_add),
              label: const Text('Eksik Aidat'),
              onPressed: () => _generate(period, units, s),
            ),
          ),
        ]),
      if (overdueUnits.isNotEmpty) ...[
        const SizedBox(height: 12),
        AppCard(
          color: AppColors.redSoft,
          onTap: () => _showBulkReminder(overdueUnits, residents, ledgers, s),
          child: Row(children: [
            const Icon(Icons.notifications_active, color: AppColors.red),
            const SizedBox(width: 12),
            Expanded(
              child: Text('${overdueUnits.length} dairenin 30 günü dolan borcu var. Toplu hatırlatma gönder',
                  style: const TextStyle(color: AppColors.red, fontWeight: FontWeight.w600)),
            ),
            const Icon(Icons.chevron_right, color: AppColors.red),
          ]),
        ),
      ],
      const SizedBox(height: 12),
      for (final u in units) _UnitDuesRow(unit: u, period: period, residents: residents, ledger: ledgerFor(ledgers, u.id), now: now),
    ]);
  }

  Future<void> _generate(String period, List<Unit> units, AppSettings s) async {
    final charges = ref.read(chargesProvider).value ?? const [];
    final list = buildDuesCharges(
      period: period,
      units: units,
      settings: s,
      existingChargeIds: charges.map((c) => c.id).toSet(),
      payerByUnit: duesPayers(ref.read(residentsProvider).value ?? const []),
      exemptUnitIds: ref.read(duesExemptUnitsProvider),
    );
    if (list.isEmpty) {
      showSnack(context, 'Tüm dairelerin bu ay aidatı zaten var');
      return;
    }
    final ok = await confirm(context, 'Aidat oluştur',
        '${periodLabel(period)} için ${list.length} daireye aidat borcu eklenecek. Son ödeme: ${fmtDate(list.first.dueDate)}.',
        ok: 'Oluştur', danger: false);
    if (!ok || !mounted) return;
    await guarded(context, () => ref.read(repositoryProvider).addCharges(list), success: '${list.length} daireye aidat eklendi');
  }

  void _showReport(String period, List<Unit> units, List<Resident> residents, Map<String, UnitLedger> ledgers, AppSettings s) {
    final text = monthlyDuesReportText(
      s: s,
      period: period,
      units: units,
      ledgers: ledgers,
      nameOf: (id) => residentNames(residents, id),
    );
    showAppSheet(context, ReportPreviewSheet(text: text));
  }

  void _showBulkReminder(List<Unit> units, List<Resident> residents, Map<String, UnitLedger> ledgers, AppSettings s) {
    showAppSheet(
      context,
      SheetScaffold(
        title: 'Borç Hatırlat',
        subtitle: 'Her kişiye dairenin borcu ve IBAN bilgisi gider',
        icon: Icons.notifications_active,
        iconColor: AppColors.red,
        children: [
          for (final u in units)
            for (final r in residents.where((r) => r.unitId == u.id && r.active && ledgerFor(ledgers, u.id).overdueCharges.isNotEmpty))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Daire ${u.no} • ${r.name}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text('${r.type.label}: ${formatTL(ledgerFor(ledgers, u.id).totalDue)} • ${ledgerFor(ledgers, u.id).maxOverdueDays} gün gecikme',
                            style: const TextStyle(color: AppColors.red, fontSize: 13)),
                      ]),
                    ),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: AppColors.whatsapp, minimumSize: const Size(0, 40)),
                      icon: const Icon(Icons.chat, size: 18),
                      label: const Text('Gönder'),
                      onPressed: () => openWhatsApp(context, r.phone,
                          text: debtReminderText(s: s, unit: u, name: r.name, ledger: ledgerFor(ledgers, u.id))),
                    ),
                  ]),
                ),
              ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat(this.label, this.value, this.color);
  final String label, value;
  final Color color;
  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        child: Column(children: [
          FittedBox(child: Text(value, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 17))),
          FittedBox(child: Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 12))),
        ]),
      );
}

class _UnitDuesRow extends ConsumerWidget {
  const _UnitDuesRow({required this.unit, required this.period, required this.residents, required this.ledger, required this.now});
  final Unit unit;
  final String period;
  final List<Resident> residents;
  final UnitLedger ledger;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ledger.statusForPeriod(period);
    final exempt = ref.watch(duesExemptUnitsProvider).contains(unit.id);
    final (label, color) = switch (st) {
      null when exempt => ('Muaf (yönetici)', AppColors.teal),
      null => ('Aidat yok', AppColors.grey),
      final s when s.isPaid => ('Ödendi', AppColors.green),
      final s when s.isOverdue(now) => ('${s.overdueDays(now)} gün gecikti', AppColors.red),
      final s when s.isPartial => ('Kısmi', AppColors.orange),
      _ => ('Bekliyor', AppColors.orange),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        onTap: () => openUnit(context, unit.id),
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          _UnitBox(no: unit.no),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(residentNames(residents, unit.id).isEmpty ? 'Sakin kaydı yok' : residentNames(residents, unit.id),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              const SizedBox(height: 2),
              Text(
                st == null ? '${unit.floor}. Kat' : '${unit.floor}. Kat • Aidat ${formatTL(st.charge.amount)}',
                style: const TextStyle(color: AppColors.muted, fontSize: 13),
              ),
              if (ledger.totalDue > 0)
                Text('Toplam borç: ${formatTL(ledger.totalDue)}',
                    style: const TextStyle(color: AppColors.red, fontSize: 13, fontWeight: FontWeight.w600)),
            ]),
          ),
          Pill(label, color: color),
        ]),
      ),
    );
  }
}

class _UnitBox extends StatelessWidget {
  const _UnitBox({required this.no});
  final int no;
  @override
  Widget build(BuildContext context) => Container(
        width: 50,
        height: 50,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: AppColors.blueSoft, borderRadius: BorderRadius.circular(14)),
        child: Text('$no', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.navyDark)),
      );
}

/// 16 daire × 12 ay tahsilat matrisi
class _MatrixView extends ConsumerWidget {
  const _MatrixView({required this.year, required this.onYear});
  final int year;
  final ValueChanged<int> onYear;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final units = ref.watch(unitsProvider).value ?? const [];
    final ledgers = ref.watch(ledgersProvider);
    final now = DateTime.now();
    return ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 32), children: [
      MonthNavigator(month: DateTime(year), yearOnly: true, onChanged: (d) => onYear(d.year)),
      const SizedBox(height: 8),
      AppCard(
        padding: const EdgeInsets.all(10),
        child: Column(children: [
          Row(children: [
            const SizedBox(width: 44),
            for (var m = 0; m < 12; m++)
              Expanded(child: Center(child: Text(trMonthsShort[m], style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.muted)))),
          ]),
          const Divider(height: 16),
          for (final u in units)
            InkWell(
              onTap: () => openUnit(context, u.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  SizedBox(width: 44, child: Text('D${u.no}', style: const TextStyle(fontWeight: FontWeight.w700))),
                  for (var m = 1; m <= 12; m++)
                    Expanded(
                      child: Center(child: _dot(ledgerFor(ledgers, u.id).statusForPeriod(periodKey(DateTime(year, m))), now)),
                    ),
                ]),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 12),
      const Wrap(spacing: 14, runSpacing: 6, alignment: WrapAlignment.center, children: [
        _Legend(AppColors.green, 'Ödendi'),
        _Legend(AppColors.orange, 'Bekliyor / Kısmi'),
        _Legend(AppColors.red, 'Gecikti'),
        _Legend(AppColors.greySoft, 'Aidat yok'),
      ]),
    ]);
  }

  Widget _dot(ChargeStatus? st, DateTime now) {
    final c = st == null
        ? AppColors.greySoft
        : st.isPaid
            ? AppColors.green
            : st.isOverdue(now)
                ? AppColors.red
                : AppColors.orange;
    return Tooltip(
      message: st == null ? 'Aidat yok' : '${st.charge.title}: ${st.isPaid ? 'Ödendi' : 'Kalan ${formatTL(st.remaining)}'}',
      child: Container(width: 18, height: 18, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.color, this.text);
  final Color color;
  final String text;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 12, height: 12, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
      ]);
}

/// Paylaşılacak mesaj metni önizleme (referans: "Rapor Önizleme")
class ReportPreviewSheet extends StatelessWidget {
  const ReportPreviewSheet({super.key, required this.text, this.title = 'Rapor Önizleme'});
  final String text;
  final String title;
  @override
  Widget build(BuildContext context) => SheetScaffold(
        title: title,
        subtitle: 'Paylaşılacak mesaj metni',
        icon: Icons.preview_outlined,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: const Color(0xFFE3F2FD), borderRadius: BorderRadius.circular(16)),
            child: SelectableText(text, style: const TextStyle(fontSize: 15, height: 1.45)),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.whatsapp),
            icon: const Icon(Icons.chat),
            label: const Text("WhatsApp'ta Paylaş"),
            onPressed: () => shareToWhatsApp(context, text),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.copy), label: const Text('Kopyala'), onPressed: () => copyText(context, text))),
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.share), label: const Text('Diğer'), onPressed: () => shareText(text))),
          ]),
        ],
      );
}
