import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/contact.dart';
import '../../core/dates.dart';
import '../../core/messages.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../shared/widgets.dart';
import 'manager_shell.dart';
import 'unit_detail_screen.dart';

class MembersScreen extends ConsumerStatefulWidget {
  const MembersScreen({super.key});
  @override
  ConsumerState<MembersScreen> createState() => _MembersScreenState();
}

enum _Filter { all, owner, tenant, debtor, noApp, left }

class _MembersScreenState extends ConsumerState<MembersScreen> {
  String _q = '';
  _Filter _filter = _Filter.all;

  @override
  Widget build(BuildContext context) {
    final residents = ref.watch(residentsProvider).value ?? const [];
    final units = {for (final u in ref.watch(unitsProvider).value ?? const <Unit>[]) u.id: u};
    final ledgers = ref.watch(ledgersProvider);
    final active = residents.where((r) => r.active).toList();
    final owners = active.where((r) => r.type == ResidentType.owner).length;
    final q = _q.toLowerCase();

    final list = residents.where((r) {
      final no = units[r.unitId]?.no;
      final matches = q.isEmpty || r.name.toLowerCase().contains(q) || r.phone.contains(q) || '$no' == q || 'daire $no'.contains(q);
      if (!matches) return false;
      if (_filter == _Filter.left) return r.hasLeft;
      if (r.hasLeft) return false; // diğer filtreler sadece oturanları gösterir
      return switch (_filter) {
        _Filter.all || _Filter.left => true,
        _Filter.owner => r.type == ResidentType.owner,
        _Filter.tenant => r.type == ResidentType.tenant,
        _Filter.debtor => ledgerFor(ledgers, r.unitId).hasDebt,
        _Filter.noApp => r.uid == null,
      };
    }).toList()
      ..sort((a, b) {
        final c = (units[a.unitId]?.no ?? 0).compareTo(units[b.unitId]?.no ?? 0);
        return c != 0 ? c : a.type.index.compareTo(b.type.index);
      });

    return Scaffold(
      appBar: AppBar(title: const Text('Üyeler'), actions: managerActions(context, ref)),
      floatingActionButton: FloatingActionButton(
        heroTag: null,
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        tooltip: 'Kişi ekle',
        onPressed: () => showResidentSheet(context),
        child: const Icon(Icons.person_add_alt_1),
      ),
      body: Constrained(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: [
          Row(children: [
            Expanded(child: _HeadStat(Icons.people, 'Oturan', '${active.length}', AppColors.green)),
            const SizedBox(width: 8),
            Expanded(child: _HeadStat(Icons.badge_outlined, 'Malik/Kiracı', '$owners/${active.length - owners}', AppColors.navy)),
            const SizedBox(width: 8),
            Expanded(child: _HeadStat(Icons.logout, 'Ayrılan', '${residents.length - active.length}', AppColors.grey)),
          ]),
          const SizedBox(height: 12),
          TextField(
            decoration: const InputDecoration(hintText: 'Ad, daire veya telefon ara', prefixIcon: Icon(Icons.search)),
            onChanged: (v) => setState(() => _q = v.trim()),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final (f, label) in [
                (_Filter.all, 'Oturanlar'),
                (_Filter.owner, 'Malikler'),
                (_Filter.tenant, 'Kiracılar'),
                (_Filter.debtor, 'Borçlular'),
                (_Filter.noApp, 'Uygulamayı kullanmayan'),
                (_Filter.left, 'Ayrılanlar'),
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(label: Text(label), selected: _filter == f, onSelected: (_) => setState(() => _filter = f)),
                ),
            ]),
          ),
          const SizedBox(height: 8),
          if (list.isEmpty) const EmptyState(icon: Icons.person_search, text: 'Kişi bulunamadı'),
          for (final r in list) ResidentTile(resident: r, unitNo: units[r.unitId]?.no ?? 0, showDebt: true, onTapUnit: true),
        ]),
      ),
    );
  }
}

class _HeadStat extends StatelessWidget {
  const _HeadStat(this.icon, this.label, this.value, this.color);
  final IconData icon;
  final String label, value;
  final Color color;
  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 6),
            Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
          ]),
          const SizedBox(height: 6),
          Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: color)),
        ]),
      );
}

/// Kişi satırı: daire, kat, telefon, malik/kiracı, borç rozeti + arama / WhatsApp
class ResidentTile extends ConsumerWidget {
  const ResidentTile({super.key, required this.resident, required this.unitNo, this.showDebt = false, this.onTapUnit = false});
  final Resident resident;
  final int unitNo;
  final bool showDebt;
  final bool onTapUnit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = resident;
    // Borç daireye aittir; daireden ayrılmış kişinin satırında gösterilmez
    final debt = showDebt && r.active ? ledgerFor(ref.watch(ledgersProvider), r.unitId).forViewer(r.type).totalDue : 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        onTap: () => onTapUnit ? openUnit(context, r.unitId) : showResidentSheet(context, existing: r),
        padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
        child: Row(children: [
          Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: r.active ? AppColors.blueSoft : AppColors.greySoft, borderRadius: BorderRadius.circular(14)),
            child: Text('$unitNo', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.navyDark)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(
                  child: Text(r.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: r.active ? AppColors.text : AppColors.muted)),
                ),
                if (r.uid != null) ...[const SizedBox(width: 4), const Icon(Icons.verified, size: 16, color: AppColors.blue)],
              ]),
              const SizedBox(height: 2),
              Row(children: [
                const Icon(Icons.layers_outlined, size: 14, color: AppColors.grey),
                const SizedBox(width: 3),
                Text('${(unitNo - 1) ~/ 2 + 1}. Kat', style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                const SizedBox(width: 10),
                const Icon(Icons.phone_outlined, size: 14, color: AppColors.grey),
                const SizedBox(width: 3),
                Flexible(child: Text(displayPhone(r.phone), overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 13))),
              ]),
              const SizedBox(height: 4),
              Wrap(spacing: 6, runSpacing: 4, children: [
                Pill(r.type.label, color: r.type == ResidentType.owner ? AppColors.navyDark : AppColors.blue, bg: AppColors.greySoft),
                if (r.hasLeft)
                  Pill(r.moveOutDate == null ? 'Ayrıldı' : 'Ayrıldı · ${fmtDateShort(r.moveOutDate!)}',
                      color: AppColors.grey, icon: Icons.logout),
                if (debt > 0) Pill(formatTL(debt), color: AppColors.red, icon: Icons.money_off, outlined: true),
              ]),
            ]),
          ),
          Column(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              tooltip: 'WhatsApp',
              icon: const Icon(Icons.chat, color: AppColors.whatsapp),
              onPressed: () => openWhatsApp(context, r.phone, text: 'Merhaba ${r.name.split(' ').first}, '),
            ),
            PopupMenuButton<String>(
              tooltip: 'İşlemler',
              icon: const Icon(Icons.more_vert, color: AppColors.muted),
              onSelected: (v) {
                switch (v) {
                  case 'edit':
                    showResidentSheet(context, existing: r);
                  case 'call':
                    callPhone(context, r.phone);
                  case 'left':
                    markResidentLeft(context, ref, r, unitNo);
                  case 'back':
                    reactivateResident(context, ref, r);
                  case 'farewell':
                    shareToWhatsApp(context, farewellText(ref.read(settingsValueProvider), r.name, unitNo));
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'edit', child: _MenuRow(Icon(Icons.edit_outlined), 'Bilgileri düzenle')),
                if (r.phone.isNotEmpty) const PopupMenuItem(value: 'call', child: _MenuRow(Icon(Icons.call), 'Ara')),
                if (r.active)
                  const PopupMenuItem(
                    value: 'left',
                    child: _MenuRow(Icon(Icons.logout, color: AppColors.red), 'Ayrıldı olarak işaretle'),
                  )
                else ...[
                  const PopupMenuItem(value: 'farewell', child: _MenuRow(Icon(Icons.waving_hand_outlined), 'Veda mesajı gönder')),
                  const PopupMenuItem(value: 'back', child: _MenuRow(Icon(Icons.undo), 'Tekrar aktif yap')),
                ],
              ],
            ),
          ]),
        ]),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow(this.icon, this.text);
  final Icon icon;
  final String text;
  @override
  Widget build(BuildContext context) => Row(children: [
        icon,
        const SizedBox(width: 12),
        Flexible(child: Text(text)),
      ]);
}

/// Kişiyi "ayrıldı" yapar: kayıt silinmez, uygulama erişimi kapanır,
/// isteğe bağlı olarak veda mesajı WhatsApp'ta hazır açılır.
Future<bool> markResidentLeft(BuildContext context, WidgetRef ref, Resident r, int unitNo) async {
  var date = DateTime.now();
  var sendFarewell = true;
  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: const Text('Ayrıldı olarak işaretle'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${r.name} (Daire $unitNo) daireden ayrıldı olarak işaretlenecek.'
              '${r.uid != null ? ' Uygulama erişimi kapatılır.' : ''} Kayıt ve geçmiş ödemeler silinmez.'),
          const SizedBox(height: 12),
          InkWell(
            onTap: () async {
              final d = await showDatePicker(context: ctx, initialDate: date, firstDate: DateTime(2000), lastDate: DateTime(2100));
              if (d != null) set(() => date = d);
            },
            child: InputDecorator(
              decoration: const InputDecoration(labelText: 'Ayrılış tarihi', prefixIcon: Icon(Icons.event), isDense: true),
              child: Text(fmtDate(date)),
            ),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: sendFarewell,
            onChanged: (v) => set(() => sendFarewell = v ?? true),
            title: const Text('Veda mesajını WhatsApp\'ta paylaş'),
            secondary: const Icon(Icons.chat, color: AppColors.whatsapp),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.red, minimumSize: const Size(0, 40)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ayrıldı'),
          ),
        ],
      ),
    ),
  );
  if (go != true || !context.mounted) return false;
  // Kaydettikten sonra bu satır listeden kalkabilir (filtre) → gerekenleri şimdiden al
  final repo = ref.read(repositoryProvider);
  final messenger = ScaffoldMessenger.of(context);
  final farewell = farewellText(ref.read(settingsValueProvider), r.name, unitNo);
  try {
    await repo.saveResident(r.copyWith(active: false, moveOutDate: date));
    if (r.uid != null) await repo.assignUserUnit(r.uid!, null);
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('İşlem başarısız: $e'), backgroundColor: AppColors.red));
    return false;
  }
  messenger.showSnackBar(SnackBar(content: Text('${r.name} ayrıldı olarak işaretlendi')));
  if (sendFarewell && !await launchWhatsAppShare(farewell)) {
    messenger.showSnackBar(const SnackBar(content: Text('WhatsApp açılamadı; veda mesajını üye menüsünden tekrar gönderebilirsiniz')));
  }
  return true;
}

Future<void> reactivateResident(BuildContext context, WidgetRef ref, Resident r) async {
  if (!await confirm(context, 'Tekrar aktif yap', '${r.name} yeniden dairede oturan olarak işaretlensin mi?', ok: 'Aktif Yap', danger: false) ||
      !context.mounted) {
    return;
  }
  final repo = ref.read(repositoryProvider);
  final messenger = ScaffoldMessenger.of(context);
  try {
    await repo.saveResident(r.copyWith(active: true, clearMoveOut: true));
    if (r.uid != null) await repo.assignUserUnit(r.uid!, r.unitId);
    messenger.showSnackBar(SnackBar(content: Text('${r.name} tekrar aktif')));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('İşlem başarısız: $e'), backgroundColor: AppColors.red));
  }
}

Future<void> showResidentSheet(BuildContext context, {Resident? existing, String? unitId}) =>
    showAppSheet(context, ResidentForm(existing: existing, unitId: unitId));

class ResidentForm extends ConsumerStatefulWidget {
  const ResidentForm({super.key, this.existing, this.unitId});
  final Resident? existing;
  final String? unitId;
  @override
  ConsumerState<ResidentForm> createState() => _ResidentFormState();
}

class _ResidentFormState extends ConsumerState<ResidentForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _phone = TextEditingController(text: phoneToField(widget.existing?.phone ?? ''));
  late final _note = TextEditingController(text: widget.existing?.note ?? '');
  late String? _unitId = widget.existing?.unitId ?? widget.unitId;
  late ResidentType _type = widget.existing?.type ?? ResidentType.owner;
  late DateTime? _moveIn = widget.existing?.moveInDate;

  @override
  Widget build(BuildContext context) {
    final units = ref.watch(unitsProvider).value ?? const [];
    final s = ref.watch(settingsValueProvider);
    final e = widget.existing;
    return SheetScaffold(
      title: e == null ? 'Kişi Ekle' : 'Kişiyi Düzenle',
      subtitle: 'Kat maliki veya kiracı',
      icon: Icons.person_outline,
      children: [
        Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Ad Soyad', prefixIcon: Icon(Icons.person_outline)),
              validator: (v) => (v ?? '').trim().length < 2 ? 'Ad soyad girin' : null,
            ),
            const SizedBox(height: 12),
            PhoneField(controller: _phone, label: 'Telefon', required: false),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _unitId,
              decoration: const InputDecoration(labelText: 'Daire', prefixIcon: Icon(Icons.door_front_door_outlined)),
              items: [for (final u in units) DropdownMenuItem(value: u.id, child: Text('Daire ${u.no} • ${u.floor}. Kat'))],
              onChanged: (v) => setState(() => _unitId = v),
              validator: (v) => v == null ? 'Daire seçin' : null,
            ),
            const SizedBox(height: 12),
            SegmentedButton<ResidentType>(
              segments: const [
                ButtonSegment(value: ResidentType.owner, label: Text('Kat Maliki'), icon: Icon(Icons.key_outlined)),
                ButtonSegment(value: ResidentType.tenant, label: Text('Kiracı'), icon: Icon(Icons.home_outlined)),
              ],
              selected: {_type},
              onSelectionChanged: (v) => setState(() => _type = v.first),
            ),
            const SizedBox(height: 12),
            InkWell(
              onTap: () async {
                final d = await showDatePicker(context: context, initialDate: _moveIn ?? DateTime.now(), firstDate: DateTime(1980), lastDate: DateTime(2100));
                if (d != null) setState(() => _moveIn = d);
              },
              child: InputDecorator(
                decoration: const InputDecoration(labelText: 'Taşınma tarihi (isteğe bağlı)', prefixIcon: Icon(Icons.event)),
                child: Text(_moveIn == null ? '-' : '${_moveIn!.day}.${_moveIn!.month}.${_moveIn!.year}'),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(controller: _note, decoration: const InputDecoration(labelText: 'Not', prefixIcon: Icon(Icons.notes))),
            if (e != null && e.uid != null)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Row(children: [
                  Icon(Icons.verified, size: 16, color: AppColors.blue),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text('Uygulama hesabı bağlı: ad ve telefon değişikliği hesabına da yansır.',
                        style: TextStyle(color: AppColors.muted, fontSize: 12)),
                  ),
                ]),
              ),
            const SizedBox(height: 16),
            FilledButton.icon(icon: const Icon(Icons.check), label: const Text('Kaydet'), onPressed: _save),
            if (e == null) ...[
              const SizedBox(height: 8),
              const Text(
                'Kişi uygulamaya Google ile kayıt olduğunda, onay sırasında bu kayıtla eşleştirebilirsiniz.',
                style: TextStyle(color: AppColors.muted, fontSize: 12),
                textAlign: TextAlign.center,
              ),
            ],
            if (e != null) ...[
              const SizedBox(height: 8),
              if (e.active)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.red),
                  icon: const Icon(Icons.logout),
                  label: const Text('Ayrıldı olarak işaretle'),
                  onPressed: () async {
                    final no = units.where((u) => u.id == e.unitId).firstOrNull?.no ?? 0;
                    final nav = Navigator.of(context);
                    if (await markResidentLeft(context, ref, e, no)) nav.pop();
                  },
                )
              else
                AppCard(
                  color: AppColors.greySoft,
                  child: Row(children: [
                    const Icon(Icons.logout, color: AppColors.muted),
                    const SizedBox(width: 10),
                    Expanded(child: Text('Ayrıldı${e.moveOutDate == null ? '' : ' · ${fmtDate(e.moveOutDate!)}'}')),
                    TextButton(
                      onPressed: () async {
                        final nav = Navigator.of(context);
                        await reactivateResident(context, ref, e);
                        nav.pop();
                      },
                      child: const Text('Tekrar aktif yap'),
                    ),
                  ]),
                ),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.waving_hand_outlined),
                    label: const Text('Hoş geldin mesajı'),
                    onPressed: () {
                      final no = units.where((u) => u.id == e.unitId).firstOrNull?.no ?? 0;
                      openWhatsApp(context, e.phone, text: welcomeText(s, e.name, no));
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: AppColors.red),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Sil'),
                    onPressed: () async {
                      if (await confirm(context, 'Kişiyi sil', '${e.name} kalıcı olarak silinsin mi? Daire borç kayıtları silinmez.') && context.mounted) {
                        final ok = await guarded(context, () async {
                          final repo = ref.read(repositoryProvider);
                          await repo.deleteResident(e.id);
                          if (e.uid != null) await repo.assignUserUnit(e.uid!, null);
                        }, success: 'Kişi silindi');
                        if (ok && context.mounted) Navigator.pop(context);
                      }
                    },
                  ),
                ),
              ]),
            ],
          ]),
        ),
      ],
    );
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final repo = ref.read(repositoryProvider);
    final e = widget.existing;
    final name = _name.text.trim();
    final phone = phoneFromField(_phone.text);
    final active = e?.active ?? true;
    final ok = await guarded(context, () async {
      await repo.saveResident(Resident(
        id: e?.id ?? repo.newId('residents'),
        name: name,
        phone: phone,
        unitId: _unitId!,
        type: _type,
        active: active,
        uid: e?.uid,
        note: _note.text.trim(),
        moveInDate: _moveIn,
        moveOutDate: e?.moveOutDate,
      ));
      if (e?.uid != null) {
        // Bağlı uygulama hesabı: daire değiştiyse erişimi taşı, ad/telefon değiştiyse hesabı güncelle
        if (active && e!.unitId != _unitId) await repo.assignUserUnit(e.uid!, _unitId);
        if (e!.name != name || e.phone != phone || e.type != _type) {
          await repo.updateUserContact(e.uid!, name: name, phone: phone, residentType: _type);
        }
      }
    }, success: 'Kişi kaydedildi');
    if (ok && mounted) Navigator.pop(context);
  }
}
