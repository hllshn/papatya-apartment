import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/dates.dart';
import '../../core/ledger.dart';
import '../../core/notifications.dart';
import '../../core/reconcile.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../shared/widgets.dart';
import 'assistant_screen.dart';
import 'cash_screen.dart';
import 'dues_screen.dart';
import 'forms.dart';
import 'inbox_screen.dart';
import 'members_screen.dart';
import 'panel_screen.dart';
import 'settings_screen.dart';
import 'sheets.dart';

/// Alt sekmeler: Panel · Aidatlar · Üyeler · Kasa · Asistan (referans ekranlarla aynı)
class ManagerShell extends ConsumerStatefulWidget {
  const ManagerShell({super.key});
  @override
  ConsumerState<ManagerShell> createState() => _ManagerShellState();
}

class _ManagerShellState extends ConsumerState<ManagerShell> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
    // Kasa özetini sakinler için güncel tut (gelir/gider/ödeme her değiştiğinde)
    ref.listenManual(cashSummaryToPublishProvider, fireImmediately: true, (_, next) {
      if (next == null) return;
      ref.read(repositoryProvider).saveCashSummary(next).catchError((Object e) => debugPrint('Kasa özeti yayınlanamadı: $e'));
    });
  }

  /// Açılışta: 16 daireyi garanti et, bu ayın aidatlarını (bir kez) üret.
  Future<void> _bootstrap() async {
    final repo = ref.read(repositoryProvider);
    try {
      final s = await ref.read(settingsProvider.future);
      await repo.ensureUnits(s.unitCount);

      // Yöneticinin kendisi de bir dairede oturuyorsa: kayıtta seçtiği daireye bağla
      final me = ref.read(meProvider);
      if (me != null && me.unitId == null && me.requestedUnitNo != null) {
        await repo.approveUser(user: me, unitId: Unit.idFor(me.requestedUnitNo!), type: me.requestedType);
        if (mounted) showSnack(context, 'Daire ${me.requestedUnitNo} ile eşleştirildiniz (Ayarlar\'dan değiştirebilirsiniz)');
      }
      final period = periodKey(DateTime.now());
      if (s.autoDues && s.lastAutoDuesPeriod != period) {
        var units = await ref.read(unitsProvider.future);
        if (units.isEmpty) {
          units = [for (var n = 1; n <= s.unitCount; n++) Unit(id: Unit.idFor(n), no: n, floor: Unit.floorFor(n))];
        }
        final charges = await ref.read(chargesProvider.future);
        final residents = await ref.read(residentsProvider.future);
        final list = buildDuesCharges(
          period: period,
          units: units,
          settings: s,
          existingChargeIds: charges.map((c) => c.id).toSet(),
          payerByUnit: duesPayers(residents),
          exemptUnitIds: duesExemptUnits(s, await ref.read(usersProvider.future)),
        );
        if (list.isNotEmpty) await repo.addCharges(list);
        await repo.saveSettings(s.copyWith(lastAutoDuesPeriod: period));
        if (list.isNotEmpty && mounted) showSnack(context, '${periodLabel(period)} aidatları ${list.length} daireye otomatik eklendi');
      }
      // Yönetici aidattan muafsa: bu ayın henüz hiç ödenmemiş aidatını yönetici dairesinden kaldır
      final exempt = duesExemptUnits(s, await ref.read(usersProvider.future));
      if (exempt.isNotEmpty) {
        final all = await ref.read(chargesProvider.future);
        final pays = await ref.read(paymentsProvider.future);
        for (final unitId in exempt) {
          final id = Charge.duesId(unitId, period);
          final c = all.where((x) => x.id == id).firstOrNull;
          if (c == null) continue;
          final l = computeUnitLedger(
            unitId: unitId,
            charges: all,
            payments: pays,
            now: DateTime.now(),
            interestEnabled: s.interestEnabled,
            monthlyRate: s.monthlyInterestRate,
          );
          final st = l.charges.where((x) => x.charge.id == id).firstOrNull;
          if (st != null && st.paid == 0) await repo.deleteCharge(id);
        }
      }

      // Dairede hem malik hem kiracı varsa aidat yalnızca kiracıya yansır: bu ayın henüz
      // ödenmemiş aidatı başka tarafa (malik / ortak) yazılmışsa kiracıya aktar
      {
        final payers = duesPayers(await ref.read(residentsProvider.future));
        final all = await ref.read(chargesProvider.future);
        final pays = await ref.read(paymentsProvider.future);
        for (final c in all) {
          if (c.kind != ChargeKind.dues || c.period != period) continue;
          if (payers[c.unitId] != ResidentType.tenant || c.party == ResidentType.tenant) continue;
          final l = computeUnitLedger(
            unitId: c.unitId,
            charges: all,
            payments: pays,
            now: DateTime.now(),
            interestEnabled: s.interestEnabled,
            monthlyRate: s.monthlyInterestRate,
          );
          final st = l.charges.where((x) => x.charge.id == c.id).firstOrNull;
          if (st != null && st.paid == 0) await repo.updateCharge(c.copyWith(party: ResidentType.tenant));
        }
      }

      // Onaylanmış ama ödemesi olmayan bildirim varsa ödemeyi tamamla (veri tutarlılığı)
      final missing = missingNoticePayments(
        notices: await ref.read(noticesProvider.future),
        payments: await ref.read(paymentsProvider.future),
        users: await ref.read(usersProvider.future),
      );
      for (final p in missing) {
        await repo.addPayment(p);
      }
      if (missing.isNotEmpty && mounted) {
        showSnack(context, '${missing.length} onaylı ödeme bildiriminin eksik ödeme kaydı tamamlandı');
      }
    } catch (e, st) {
      debugPrint('Yönetici başlangıç işlemi: $e\n$st');
      if (mounted) showSnack(context, 'Başlangıç işlemi tamamlanamadı: $e', error: true);
    }
  }

  void go(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    ref.listen(ledgersProvider, (_, next) => ReminderService.instance.syncManager(next.values));
    final pages = [
      PanelScreen(onNavigate: go),
      const DuesScreen(),
      const MembersScreen(),
      const CashScreen(),
      const AssistantScreen(),
    ];
    return Scaffold(
      body: IndexedStack(index: _index, children: pages),
      floatingActionButton: _index == 0
          ? FloatingActionButton.extended(
        heroTag: null,
              backgroundColor: AppColors.blueSoft,
              foregroundColor: AppColors.navyDark,
              icon: const Icon(Icons.bolt),
              label: const Text('Hızlı İşlem', style: TextStyle(fontWeight: FontWeight.w700)),
              onPressed: () => showQuickActions(context),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: go,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Panel'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Aidatlar'),
          NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'Üyeler'),
          NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), selectedIcon: Icon(Icons.account_balance_wallet), label: 'Kasa'),
          NavigationDestination(icon: Icon(Icons.smart_toy_outlined), selectedIcon: Icon(Icons.smart_toy), label: 'Asistan'),
        ],
      ),
    );
  }
}

/// Tüm yönetici ekranlarının AppBar sağ ikonları: bildirim kutusu + ayarlar
List<Widget> managerActions(BuildContext context, WidgetRef ref) {
  final users = ref.watch(usersProvider).value ?? const [];
  final notices = ref.watch(noticesProvider).value ?? const [];
  final count = users.where((u) => u.status == UserStatus.pending).length +
      notices.where((n) => n.status == NoticeStatus.pending).length;
  return [
    IconButton(
      tooltip: 'Onaylar ve bildirimler',
      icon: Badge(isLabelVisible: count > 0, label: Text('$count'), child: const Icon(Icons.notifications)),
      onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const InboxScreen())),
    ),
    IconButton(
      tooltip: 'Ayarlar',
      icon: const Icon(Icons.settings),
      onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
    ),
  ];
}

void showQuickActions(BuildContext context) => showAppSheet(
      context,
      SheetScaffold(title: 'Hızlı İşlem', icon: Icons.bolt, children: [
        _QuickTile(Icons.add_card, 'Ödeme Al', 'Aidat / borç tahsilatı', AppColors.green, () => showPaymentSheet(context)),
        _QuickTile(Icons.remove_circle_outline, 'Gider Ekle', 'Dekontlu aylık / yıllık gider', AppColors.red, () => showExpenseSheet(context)),
        _QuickTile(Icons.add_circle_outline, 'Gelir Ekle', 'Aidat dışı gelir', AppColors.teal, () => showIncomeSheet(context)),
        _QuickTile(Icons.request_quote_outlined, 'Ek Ödeme / Borç', 'Dairelere borç yansıt', AppColors.orange, () => showChargeSheet(context)),
        _QuickTile(Icons.campaign_outlined, 'Duyuru Yap', 'Uygulamada yayınla + WhatsApp', AppColors.blue, () => showAnnouncementSheet(context)),
      ]),
    );

class _QuickTile extends StatelessWidget {
  const _QuickTile(this.icon, this.title, this.subtitle, this.color, this.onTap);
  final IconData icon;
  final String title, subtitle;
  final Color color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          onTap: () {
            Navigator.pop(context);
            onTap();
          },
          child: Row(children: [
            CircleIcon(icon, color: color, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                Text(subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
              ]),
            ),
            const Icon(Icons.chevron_right, color: AppColors.grey),
          ]),
        ),
      );
}
