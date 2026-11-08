import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/contact.dart';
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

enum _Filter { all, owner, tenant, debtor, noApp }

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
      return switch (_filter) {
        _Filter.all => true,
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
            Expanded(child: _HeadStat(Icons.people, 'Toplam Üye', '${residents.length}', AppColors.navy)),
            const SizedBox(width: 8),
            Expanded(child: _HeadStat(Icons.check_circle, 'Aktif', '${active.length}', AppColors.green)),
            const SizedBox(width: 8),
            Expanded(child: _HeadStat(Icons.badge_outlined, 'Malik/Kiracı', '$owners/${active.length - owners}', AppColors.navy)),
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
                (_Filter.all, 'Tümü'),
                (_Filter.owner, 'Malikler'),
                (_Filter.tenant, 'Kiracılar'),
                (_Filter.debtor, 'Borçlular'),
                (_Filter.noApp, 'Uygulamayı kullanmayan'),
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
    final debt = showDebt ? ledgerFor(ref.watch(ledgersProvider), r.unitId).totalDue : 0;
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
                if (!r.active) const Pill('Pasif', color: AppColors.grey),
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
            IconButton(tooltip: 'Ara', icon: const Icon(Icons.call, color: AppColors.navy), onPressed: () => callPhone(context, r.phone)),
          ]),
        ]),
      ),
    );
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
  late bool _active = widget.existing?.active ?? true;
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
            if (e != null)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Aktif (dairede oturuyor)'),
                subtitle: const Text('Taşınan kişiyi silmek yerine pasif yapın'),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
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
    final ok = await guarded(context, () async {
      await repo.saveResident(Resident(
        id: e?.id ?? repo.newId('residents'),
        name: _name.text.trim(),
        phone: phoneFromField(_phone.text),
        unitId: _unitId!,
        type: _type,
        active: _active,
        uid: e?.uid,
        note: _note.text.trim(),
        moveInDate: _moveIn,
      ));
      // Bağlı uygulama hesabının erişimini kişinin durumuyla senkron tut
      if (e?.uid != null && (e!.unitId != _unitId || e.active != _active)) {
        await repo.assignUserUnit(e.uid!, _active ? _unitId : null);
      }
    }, success: 'Kişi kaydedildi');
    if (ok && mounted) Navigator.pop(context);
  }
}
