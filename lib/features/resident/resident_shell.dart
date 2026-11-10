import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/contact.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/notifications.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../shared/attachments.dart';
import '../shared/expenses_view.dart';
import '../shared/ledger_views.dart';
import '../shared/poll_card.dart';
import '../shared/widgets.dart';

/// Sakin arayüzü. Gizlilik: tüm borç/ödeme akışları sadece kendi dairesiyle sınırlı
/// (scopeUnitIdProvider) ve Firestore kuralları ile sunucuda da zorunlu.
class ResidentShell extends ConsumerStatefulWidget {
  const ResidentShell({super.key});
  @override
  ConsumerState<ResidentShell> createState() => _ResidentShellState();
}

class _ResidentShellState extends ConsumerState<ResidentShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(meProvider)!;
    ref.listen(ledgersProvider, (_, next) => ReminderService.instance.syncResident(ledgerFor(next, me.unitId!).forViewer(me.residentType)));
    final pages = [
      _HomeTab(onNavigate: (i) => setState(() => _index = i)),
      const _DebtTab(),
      const _ExpensesTab(),
      const _NewsTab(),
      const _ProfileTab(),
    ];
    return Scaffold(
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Ana Sayfa'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Borcum'),
          NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), selectedIcon: Icon(Icons.account_balance_wallet), label: 'Kasa'),
          NavigationDestination(icon: Icon(Icons.campaign_outlined), selectedIcon: Icon(Icons.campaign), label: 'Duyurular'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profil'),
        ],
      ),
    );
  }
}

int _unitNo(String? unitId) => unitId == null ? 0 : int.tryParse(unitId.substring(1)) ?? 0;

// ============================================================== Ana Sayfa

class _HomeTab extends ConsumerWidget {
  const _HomeTab({required this.onNavigate});
  final ValueChanged<int> onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(meProvider)!;
    final s = ref.watch(settingsValueProvider);
    final ledger = ledgerFor(ref.watch(ledgersProvider), me.unitId!).forViewer(me.residentType);
    final news = ref.watch(announcementsProvider).value ?? const [];
    final notices = ref.watch(noticesProvider).value ?? const [];
    final pendingNotice = notices.where((n) => n.status == NoticeStatus.pending).firstOrNull;
    final no = _unitNo(me.unitId);

    return Scaffold(
      appBar: AppBar(title: Text(s.buildingName)),
      body: Constrained(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 40), children: [
          Text('Merhaba ${me.name.split(' ').first} 👋', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          Text('Daire $no • ${Unit.floorFor(no)}. Kat', style: const TextStyle(color: AppColors.muted)),
          const SizedBox(height: 16),
          if (ledger.overdueCharges.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: AppCard(
                color: AppColors.redSoft,
                child: Row(children: [
                  const Icon(Icons.notification_important, color: AppColors.red),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Ödeme süresi ${ledger.maxOverdueDays} gün önce doldu. Gecikme tazminatı günlük işlemektedir.',
                      style: const TextStyle(color: AppColors.red, fontWeight: FontWeight.w600),
                    ),
                  ),
                ]),
              ),
            ),
          DebtSummaryCard(ledger: ledger),
          const SizedBox(height: 12),
          if (pendingNotice != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: AppCard(
                color: AppColors.orangeSoft,
                child: Text('${formatTL(pendingNotice.amount)} tutarındaki ödeme bildiriminiz yönetici onayı bekliyor.',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
            ),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.green),
                icon: const Icon(Icons.upload_file),
                label: const Text('Ödeme Bildir'),
                onPressed: () => showNoticeSheet(context, ledger.totalDue),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.list_alt),
                label: const Text('Detaylar'),
                onPressed: () => onNavigate(1),
              ),
            ),
          ]),
          const SizedBox(height: 16),
          IbanCard(unitNo: no),
          const SizedBox(height: 12),
          CashSummaryCard(onTap: () => onNavigate(2)),
          SectionHeader('Son Duyurular', action: 'Tümü', onAction: () => onNavigate(3)),
          if (news.isEmpty) const AppCard(child: Text('Henüz duyuru yok.')),
          for (final a in news.take(3)) _AnnouncementCard(a),
        ]),
      ),
    );
  }
}

// ============================================================== Borcum

class _DebtTab extends ConsumerWidget {
  const _DebtTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(meProvider)!;
    final s = ref.watch(settingsValueProvider);
    final ledger = ledgerFor(ref.watch(ledgersProvider), me.unitId!).forViewer(me.residentType);
    // Malik ve kiracı dairenin tüm ödemelerini aynı şekilde görür
    final payments = [...ref.watch(paymentsProvider).value ?? const <Payment>[]]..sort((a, b) => b.date.compareTo(a.date));
    final notices = [...ref.watch(noticesProvider).value ?? const <PaymentNotice>[]]..sort((a, b) => b.date.compareTo(a.date));
    final open = ledger.openCharges.reversed.toList();
    final paid = ledger.charges.where((c) => c.isPaid).toList().reversed.toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Borcum')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        backgroundColor: AppColors.green,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.upload_file),
        label: const Text('Ödedim, Bildir'),
        onPressed: () => showNoticeSheet(context, ledger.totalDue),
      ),
      body: Constrained(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: [
          DebtSummaryCard(ledger: ledger),
          if (s.interestEnabled)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Text(
                'Gecikme tazminatı: son ödeme tarihinden sonra ödenmeyen tutara aylık %${(s.monthlyInterestRate * 100).toStringAsFixed(0)} '
                '(günlük hesaplanır) uygulanır. Kat Mülkiyeti Kanunu md. 20.',
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ),
          SectionHeader('Ödenmemiş Borçlar (${open.length})'),
          if (open.isEmpty) const AppCard(child: Text('Ödenmemiş borcunuz yok 🎉')),
          for (final c in open) ChargeTile(status: c, now: ledger.now),
          if (notices.isNotEmpty) ...[
            const SectionHeader('Ödeme Bildirimlerim'),
            for (final n in notices)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(formatTL(n.amount), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        Text(fmtDate(n.date), style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                        if (n.status == NoticeStatus.rejected && n.reason.isNotEmpty)
                          Text('Sebep: ${n.reason}', style: const TextStyle(color: AppColors.red, fontSize: 13)),
                      ]),
                    ),
                    switch (n.status) {
                      NoticeStatus.pending => const Pill('Onay bekliyor', color: AppColors.orange),
                      NoticeStatus.approved => const Pill('İşlendi', color: AppColors.green),
                      NoticeStatus.rejected => const Pill('Reddedildi', color: AppColors.red),
                    },
                  ]),
                ),
              ),
          ],
          SectionHeader('Ödeme Geçmişi (${payments.length})'),
          if (payments.isEmpty) const AppCard(child: Text('Kayıtlı ödeme yok.')),
          for (final p in payments)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppCard(
                child: Row(children: [
                  const CircleIcon(Icons.check, color: AppColors.green, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(formatTL(p.amount), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.green)),
                      Text('${fmtDate(p.date)} • ${p.method.label}', style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                      if (p.attachmentIds.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: AttachmentList(ids: p.attachmentIds)),
                    ]),
                  ),
                ]),
              ),
            ),
          if (paid.isNotEmpty) ...[
            SectionHeader('Ödenmiş Borçlar (${paid.length})'),
            for (final c in paid.take(24)) ChargeTile(status: c, now: ledger.now),
          ],
        ]),
      ),
    );
  }
}

// ============================================================== Giderler

class _ExpensesTab extends StatelessWidget {
  const _ExpensesTab();
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Apartman Kasası')),
        body: const Constrained(child: ExpensesView(header: CashSummaryCard())),
      );
}

// ============================================================== Duyurular + Oylamalar

class _NewsTab extends ConsumerWidget {
  const _NewsTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final news = ref.watch(announcementsProvider).value ?? const [];
    final polls = ref.watch(pollsProvider).value ?? const [];
    final openPolls = polls.where((p) => !p.closed).toList();
    final closedPolls = polls.where((p) => p.closed).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Duyurular')),
      body: Constrained(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
          if (openPolls.isNotEmpty) ...[
            const SectionHeader('Açık Oylamalar', icon: Icons.how_to_vote, color: AppColors.purple),
            for (final p in openPolls) PollCard(poll: p),
          ],
          const SectionHeader('Duyurular', icon: Icons.campaign),
          if (news.isEmpty) const EmptyState(icon: Icons.campaign_outlined, text: 'Henüz duyuru yok'),
          for (final a in news) _AnnouncementCard(a),
          if (closedPolls.isNotEmpty) ...[
            const SectionHeader('Sonuçlanan Oylamalar'),
            for (final p in closedPolls) PollCard(poll: p),
          ],
        ]),
      ),
    );
  }
}

class _AnnouncementCard extends StatelessWidget {
  const _AnnouncementCard(this.a);
  final Announcement a;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const CircleIcon(Icons.campaign, color: AppColors.blue, size: 38),
              const SizedBox(width: 10),
              Expanded(child: Text(a.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
              Text(fmtDate(a.createdAt), style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            ]),
            const SizedBox(height: 8),
            SelectableText(a.body, style: const TextStyle(height: 1.4)),
            if (a.attachmentIds.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: AttachmentList(ids: a.attachmentIds)),
          ]),
        ),
      );
}

// ============================================================== Profil

class _ProfileTab extends ConsumerWidget {
  const _ProfileTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(meProvider)!;
    final s = ref.watch(settingsValueProvider);
    final no = _unitNo(me.unitId);
    return Scaffold(
      appBar: AppBar(title: const Text('Profil')),
      body: Constrained(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          AppCard(
            child: Row(children: [
              CircleAvatar(
                radius: 30,
                backgroundColor: AppColors.blueSoft,
                backgroundImage: me.photoUrl != null ? NetworkImage(me.photoUrl!) : null,
                child: me.photoUrl == null ? const Icon(Icons.person, size: 32, color: AppColors.navy) : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(me.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  Text(me.email, style: const TextStyle(color: AppColors.muted)),
                  const SizedBox(height: 4),
                  Pill('Daire $no • ${Unit.floorFor(no)}. Kat', color: AppColors.navy),
                ]),
              ),
            ]),
          ),
          const SectionHeader('Yönetim ile İletişim', icon: Icons.support_agent),
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(s.managerName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              if (s.managerPhone.isNotEmpty) Text(displayPhone(s.managerPhone), style: const TextStyle(color: AppColors.muted)),
              const SizedBox(height: 12),
              if (s.managerPhone.isNotEmpty)
                Row(children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: AppColors.whatsapp, minimumSize: const Size(0, 46)),
                      icon: const Icon(Icons.chat),
                      label: const Text('WhatsApp'),
                      onPressed: () => openWhatsApp(context, s.managerPhone, text: 'Merhaba, Daire $no\'dan ${me.name}. '),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(icon: const Icon(Icons.call), label: const Text('Ara'), onPressed: () => callPhone(context, s.managerPhone)),
                  ),
                ])
              else
                const Text('Yönetici telefonu henüz eklenmedi.', style: TextStyle(color: AppColors.muted)),
            ]),
          ),
          const SectionHeader('Ödeme Bilgileri', icon: Icons.account_balance),
          IbanCard(unitNo: no),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.red),
            icon: const Icon(Icons.logout),
            label: const Text('Çıkış Yap'),
            onPressed: () => ref.read(repositoryProvider).signOut(),
          ),
          const SizedBox(height: 12),
          const Text(
            'Gizlilik: Bu uygulamada yalnızca kendi dairenizin borç ve ödeme bilgilerini görebilirsiniz. '
            'Apartman kasası (bakiye, aylık gelir/gider toplamı), giderler ve dekontları tüm sakinlere açıktır.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ]),
      ),
    );
  }
}

// ============================================================== Ödeme bildirimi

Future<void> showNoticeSheet(BuildContext context, int suggested) => showAppSheet(context, _NoticeForm(suggested: suggested));

class _NoticeForm extends ConsumerStatefulWidget {
  const _NoticeForm({required this.suggested});
  final int suggested;
  @override
  ConsumerState<_NoticeForm> createState() => _NoticeFormState();
}

class _NoticeFormState extends ConsumerState<_NoticeForm> {
  final _form = GlobalKey<FormState>();
  late final _amount = TextEditingController(text: widget.suggested > 0 ? formatTL(widget.suggested, symbol: false) : '');
  final _note = TextEditingController();
  DateTime _date = DateTime.now();
  List<AttachmentDraft> _files = [];
  bool _busy = false;

  @override
  Widget build(BuildContext context) => SheetScaffold(
        title: 'Ödeme Bildir',
        subtitle: 'Yönetici onayladığında borcunuzdan düşülür',
        icon: Icons.upload_file,
        iconColor: AppColors.green,
        children: [
          Form(
            key: _form,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const IbanCard(compact: true),
              const SizedBox(height: 16),
              MoneyField(controller: _amount, label: 'Ödediğiniz tutar (₺)'),
              const SizedBox(height: 12),
              DateField(label: 'Ödeme tarihi', value: _date, onChanged: (d) => setState(() => _date = d)),
              const SizedBox(height: 12),
              TextFormField(controller: _note, decoration: const InputDecoration(labelText: 'Not (ör. Kasım aidatı)', prefixIcon: Icon(Icons.notes))),
              const SizedBox(height: 12),
              AttachmentPickerField(drafts: _files, onChanged: (v) => setState(() => _files = v), label: 'Dekont Ekle (resim veya PDF)'),
              const SizedBox(height: 20),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.green),
                icon: _busy ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.send),
                label: const Text('Yöneticiye Gönder'),
                onPressed: _busy ? null : _send,
              ),
            ]),
          ),
        ],
      );

  Future<void> _send() async {
    if (!_form.currentState!.validate()) return;
    if (_files.isEmpty && !await confirm(context, 'Dekont yok', 'Dekont eklemeden göndermek istiyor musunuz? Dekont, onayı hızlandırır.', ok: 'Yine de Gönder', danger: false)) {
      return;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    final repo = ref.read(repositoryProvider);
    final me = ref.read(meProvider)!;
    final ok = await guarded(context, () async {
      final ids = await uploadDrafts(repo, _files, unitId: me.unitId);
      await repo.createNotice(PaymentNotice(
        id: repo.newId('notices'),
        unitId: me.unitId!,
        uid: me.uid,
        senderName: me.name,
        amount: parseTL(_amount.text)!,
        date: _date,
        note: _note.text.trim(),
        attachmentIds: ids,
        createdAt: DateTime.now(),
      ));
    }, success: 'Bildiriminiz yöneticiye iletildi');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context);
  }
}
