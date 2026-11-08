import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/contact.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/reconcile.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../shared/attachments.dart';
import 'forms.dart' show PartySelector;
import '../shared/widgets.dart';

/// Yönetici onay kutusu: yeni kayıtlar + dekontlu ödeme bildirimleri + yetkiler
class InboxScreen extends ConsumerWidget {
  const InboxScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final users = ref.watch(usersProvider).value ?? const [];
    final notices = ref.watch(noticesProvider).value ?? const [];
    final units = {for (final u in ref.watch(unitsProvider).value ?? const <Unit>[]) u.id: u};
    final pending = users.where((u) => u.status == UserStatus.pending).toList();
    final pendingNotices = notices.where((n) => n.status == NoticeStatus.pending).toList()..sort((a, b) => b.date.compareTo(a.date));
    final approved = users.where((u) => u.status == UserStatus.approved).toList()..sort((a, b) => a.name.compareTo(b.name));
    final me = ref.watch(meProvider);

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Onaylar'),
          bottom: TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            tabs: [
              Tab(text: 'Kayıtlar (${pending.length})'),
              Tab(text: 'Ödemeler (${pendingNotices.length})'),
              const Tab(text: 'Hesaplar'),
            ],
          ),
        ),
        body: TabBarView(children: [
          Constrained(
            child: ListView(padding: const EdgeInsets.all(16), children: [
              if (pending.isEmpty) const EmptyState(icon: Icons.how_to_reg, text: 'Onay bekleyen kayıt yok'),
              for (final u in pending) _PendingUserCard(user: u),
            ]),
          ),
          Constrained(
            child: ListView(padding: const EdgeInsets.all(16), children: [
              if (pendingNotices.isEmpty) const EmptyState(icon: Icons.receipt_long, text: 'Bekleyen ödeme bildirimi yok'),
              for (final n in pendingNotices) _NoticeCard(notice: n, unitNo: units[n.unitId]?.no ?? 0),
            ]),
          ),
          Constrained(
            child: ListView(padding: const EdgeInsets.all(16), children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text('Uygulamaya giriş yapabilen onaylı hesaplar. Bir sakini yönetici yapabilir veya erişimini kaldırabilirsiniz.',
                    style: TextStyle(color: AppColors.muted)),
              ),
              for (final u in approved)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppCard(
                    padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
                    child: Row(children: [
                      CircleAvatar(
                        backgroundColor: u.role == UserRole.manager ? AppColors.navy : AppColors.blueSoft,
                        child: Icon(u.role == UserRole.manager ? Icons.admin_panel_settings : Icons.person,
                            color: u.role == UserRole.manager ? Colors.white : AppColors.navy),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(u.name.isEmpty ? u.email : u.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text(
                            '${u.role == UserRole.manager ? 'Yönetici' : 'Sakin'}${u.unitId != null ? ' • Daire ${units[u.unitId]?.no ?? '-'}' : ' • daire yok'}',
                            style: const TextStyle(color: AppColors.muted, fontSize: 13),
                          ),
                        ]),
                      ),
                      if (u.uid != me?.uid)
                        PopupMenuButton<String>(
                          onSelected: (v) async {
                            final repo = ref.read(repositoryProvider);
                            switch (v) {
                              case 'mgr':
                                if (await confirm(context, 'Yönetici yap', '${u.name} tüm daireleri görebilecek ve işlem yapabilecek.', ok: 'Yönetici Yap', danger: false) &&
                                    context.mounted) {
                                  await guarded(context, () => repo.setUserRole(u.uid, UserRole.manager), success: 'Yetki verildi');
                                }
                              case 'res':
                                await guarded(context, () => repo.setUserRole(u.uid, UserRole.resident), success: 'Yöneticilik kaldırıldı');
                              case 'revoke':
                                if (await confirm(context, 'Erişimi kaldır', '${u.name} artık uygulamaya giremeyecek.', ok: 'Kaldır') && context.mounted) {
                                  await guarded(context, () => repo.setUserStatus(u.uid, UserStatus.rejected), success: 'Erişim kaldırıldı');
                                }
                            }
                          },
                          itemBuilder: (_) => [
                            if (u.role != UserRole.manager) const PopupMenuItem(value: 'mgr', child: Text('Yönetici yap')),
                            if (u.role == UserRole.manager) const PopupMenuItem(value: 'res', child: Text('Yöneticiliği kaldır')),
                            const PopupMenuItem(value: 'revoke', child: Text('Erişimi kaldır')),
                          ],
                        ),
                    ]),
                  ),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _PendingUserCard extends ConsumerStatefulWidget {
  const _PendingUserCard({required this.user});
  final AppUser user;
  @override
  ConsumerState<_PendingUserCard> createState() => _PendingUserCardState();
}

class _PendingUserCardState extends ConsumerState<_PendingUserCard> {
  late String? _unitId = widget.user.requestedUnitNo == null ? null : Unit.idFor(widget.user.requestedUnitNo!);
  late ResidentType _type = widget.user.requestedType;
  String? _residentId; // mevcut kişi kaydıyla eşleştir

  @override
  Widget build(BuildContext context) {
    final u = widget.user;
    final units = ref.watch(unitsProvider).value ?? const [];
    final residents = (ref.watch(residentsProvider).value ?? const []).where((r) => r.unitId == _unitId && r.uid == null).toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: AppColors.blueSoft,
              backgroundImage: u.photoUrl != null ? NetworkImage(u.photoUrl!) : null,
              child: u.photoUrl == null ? const Icon(Icons.person, color: AppColors.navy) : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(u.name.isEmpty ? '(isim girilmedi)' : u.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                Text(u.email, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                if (u.phone.isNotEmpty) Text(displayPhone(u.phone), style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                Text(
                  u.requestedUnitNo == null ? 'Daire bilgisi girmedi' : 'Beyan: Daire ${u.requestedUnitNo} • ${u.requestedType.label}',
                  style: const TextStyle(color: AppColors.navy, fontSize: 13, fontWeight: FontWeight.w600),
                ),
                if (u.createdAt != null) Text('Kayıt: ${fmtDateTime(u.createdAt!)}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
              ]),
            ),
            if (u.phone.isNotEmpty)
              IconButton(icon: const Icon(Icons.chat, color: AppColors.whatsapp), onPressed: () => openWhatsApp(context, u.phone)),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _unitId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Daire ata', isDense: true),
                items: [for (final x in units) DropdownMenuItem(value: x.id, child: Text('Daire ${x.no}'))],
                onChanged: (v) => setState(() {
                  _unitId = v;
                  _residentId = null;
                }),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonFormField<ResidentType>(
                initialValue: _type,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Tip', isDense: true),
                items: [for (final t in ResidentType.values) DropdownMenuItem(value: t, child: Text(t.label))],
                onChanged: (v) => setState(() => _type = v ?? _type),
              ),
            ),
          ]),
          if (residents.isNotEmpty) ...[
            const SizedBox(height: 8),
            DropdownButtonFormField<String?>(
              initialValue: _residentId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Mevcut kişi kaydıyla eşleştir', isDense: true),
              items: [
                const DropdownMenuItem(value: null, child: Text('Yeni kişi kaydı oluştur')),
                for (final r in residents) DropdownMenuItem(value: r.id, child: Text('${r.name} (${r.type.label})')),
              ],
              onChanged: (v) => setState(() => _residentId = v),
            ),
          ],
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(foregroundColor: AppColors.red),
                onPressed: () async {
                  if (await confirm(context, 'Reddet', '${u.name} kaydı reddedilsin mi?', ok: 'Reddet') && context.mounted) {
                    await guarded(context, () => ref.read(repositoryProvider).setUserStatus(u.uid, UserStatus.rejected), success: 'Kayıt reddedildi');
                  }
                },
                child: const Text('Reddet'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.green, minimumSize: const Size(0, 48)),
                icon: const Icon(Icons.check),
                label: const Text('Onayla'),
                onPressed: _unitId == null
                    ? null
                    : () => guarded(
                          context,
                          () => ref.read(repositoryProvider).approveUser(user: u, unitId: _unitId!, type: _type, existingResidentId: _residentId),
                          success: '${u.name} onaylandı',
                        ),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

class _NoticeCard extends ConsumerStatefulWidget {
  const _NoticeCard({required this.notice, required this.unitNo});
  final PaymentNotice notice;
  final int unitNo;
  @override
  ConsumerState<_NoticeCard> createState() => _NoticeCardState();
}

class _NoticeCardState extends ConsumerState<_NoticeCard> {
  ResidentType? _party;
  bool _partyChosen = false;

  @override
  Widget build(BuildContext context) {
    final n = widget.notice;
    final unitNo = widget.unitNo;
    final repo = ref.read(repositoryProvider);
    // Varsayılan: bildirimi gönderen kişinin tarafı (malik/kiracı)
    final sender = (ref.watch(usersProvider).value ?? const <AppUser>[]).where((u) => u.uid == n.uid).firstOrNull;
    final party = _partyChosen ? _party : sender?.residentType;
    final ledger = ledgerFor(ref.watch(ledgersProvider), n.unitId);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const CircleIcon(Icons.receipt_long, color: AppColors.teal),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Daire $unitNo • ${n.senderName}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                Text('Ödeme tarihi: ${fmtDate(n.date)}', style: const TextStyle(color: AppColors.muted, fontSize: 13)),
              ]),
            ),
            Text(formatTL(n.amount), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: AppColors.green)),
          ]),
          if (n.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(n.note)),
          if (n.attachmentIds.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: AttachmentList(ids: n.attachmentIds)),
          if (n.attachmentIds.isEmpty)
            const Padding(padding: EdgeInsets.only(top: 8), child: Text('Dekont eklenmemiş', style: TextStyle(color: AppColors.orange, fontSize: 13))),
          const SizedBox(height: 12),
          PartySelector(
            value: party,
            label: 'Hangi borca sayılsın?',
            onChanged: (p) => setState(() {
              _party = p;
              _partyChosen = true;
            }),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Daire $unitNo güncel borç: ${partyLabel(party)} ${formatTL(ledger.forViewer(party).totalDue)}'
              '${party != null ? ' (ortak borçlar dahil)' : ''}',
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(foregroundColor: AppColors.red),
                onPressed: () async {
                  final reason = await _askReason(context);
                  if (reason != null && context.mounted) {
                    await guarded(context, () => repo.rejectNotice(n.id, reason), success: 'Bildirim reddedildi');
                  }
                },
                child: const Text('Reddet'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.green, minimumSize: const Size(0, 48)),
                icon: const Icon(Icons.check),
                label: const Text('Onayla ve İşle'),
                onPressed: () => guarded(
                  context,
                  () => repo.approveNotice(
                    n,
                    Payment(
                      id: noticePaymentId(n.id), // aynı bildirim iki kez ödemeye dönüşemez
                      unitId: n.unitId,
                      amount: n.amount,
                      date: n.date,
                      payerName: n.senderName,
                      note: n.note,
                      attachmentIds: n.attachmentIds,
                      noticeId: n.id,
                      party: party,
                    ),
                  ),
                  success: 'Ödeme daireye işlendi',
                ),
              ),
            ),
          ]),
        ]),
      ),
    );
  }

  Future<String?> _askReason(BuildContext context) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reddetme sebebi'),
        content: TextField(controller: c, decoration: const InputDecoration(hintText: 'ör. Hesaba ulaşmadı')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Reddet')),
        ],
      ),
    );
  }
}
