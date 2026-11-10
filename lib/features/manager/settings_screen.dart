import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../shared/widgets.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});
  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _form = GlobalKey<FormState>();
  late final s = ref.read(settingsValueProvider);
  late final _bank = TextEditingController(text: s.bankName);
  late final _account = TextEditingController(text: s.accountName);
  late final _iban = TextEditingController(text: s.ibanGrouped);
  late final _dues = TextEditingController(text: formatTL(s.defaultDues, symbol: false));
  late final _term = TextEditingController(text: '${s.paymentTermDays}');
  late final _rate = TextEditingController(text: (s.monthlyInterestRate * 100).toStringAsFixed(s.monthlyInterestRate * 100 % 1 == 0 ? 0 : 2));
  late final _mgrName = TextEditingController(text: s.managerName);
  late final _mgrPhone = TextEditingController(text: phoneToField(s.managerPhone));
  late bool _interest = s.interestEnabled;
  late bool _auto = s.autoDues;
  late bool _reminders = s.autoReminders;
  late bool _mgrExempt = s.managerDuesExempt;

  static bool validIban(String raw) {
    final v = raw.replaceAll(' ', '').toUpperCase();
    if (!RegExp(r'^TR\d{24}$').hasMatch(v)) return false;
    // ISO 13616 mod-97 kontrolü
    final re = v.substring(4) + v.substring(0, 4);
    final digits = re.split('').map((c) => RegExp(r'\d').hasMatch(c) ? c : '${c.codeUnitAt(0) - 55}').join();
    var mod = 0;
    for (final ch in digits.split('')) {
      mod = (mod * 10 + int.parse(ch)) % 97;
    }
    return mod == 1;
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(meProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Ayarlar')),
      body: Constrained(
        maxWidth: 640,
        child: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            const SectionHeader('Banka Hesabı', icon: Icons.account_balance),
            TextFormField(controller: _bank, decoration: const InputDecoration(labelText: 'Banka')),
            const SizedBox(height: 12),
            TextFormField(controller: _account, maxLines: 2, decoration: const InputDecoration(labelText: 'Hesap adı (alıcı)')),
            const SizedBox(height: 12),
            TextFormField(
              controller: _iban,
              decoration: const InputDecoration(labelText: 'IBAN'),
              validator: (v) => validIban(v ?? '') ? null : 'Geçersiz IBAN',
            ),
            const SectionHeader('Aidat ve Gecikme', icon: Icons.receipt_long),
            MoneyField(controller: _dues, label: 'Varsayılan aylık aidat (₺)'),
            const Padding(
              padding: EdgeInsets.only(top: 4, left: 4),
              child: Text('Daireye özel tutar, daire detayından ayarlanabilir.', style: TextStyle(color: AppColors.muted, fontSize: 12)),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _term,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Ödeme süresi (gün)', helperText: 'Aidat ayın 1\'inde kesilir; bu süre sonunda gecikme başlar ve hatırlatma gider.'),
              validator: (v) => (int.tryParse(v ?? '') ?? 0) > 0 ? null : 'Gün sayısı girin',
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Her ay aidatları otomatik oluştur'),
              value: _auto,
              onChanged: (v) => setState(() => _auto = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Yönetici aylık aidattan muaf'),
              subtitle: const Text('Yöneticinin oturduğu daireye aylık aidat yazılmaz (ek ödeme / demirbaş yansır)'),
              value: _mgrExempt,
              onChanged: (v) => setState(() => _mgrExempt = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Otomatik borç hatırlatma bildirimi'),
              subtitle: const Text('Her sabah 10:00: vadeye 3 gün kala, süre dolunca ve sonra haftada bir'),
              value: _reminders,
              onChanged: (v) => setState(() => _reminders = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Gecikme tazminatı (faiz) uygula'),
              subtitle: const Text('Kat Mülkiyeti Kanunu md. 20: aylık %5'),
              value: _interest,
              onChanged: (v) => setState(() => _interest = v),
            ),
            if (_interest)
              TextFormField(
                controller: _rate,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Aylık gecikme oranı (%)', suffixText: '%'),
                validator: (v) {
                  final r = double.tryParse((v ?? '').replaceAll(',', '.'));
                  return r == null || r < 0 || r > 10 ? '0 ile 10 arası girin' : null;
                },
              ),
            const SectionHeader('Yönetici İletişim', icon: Icons.support_agent),
            TextFormField(controller: _mgrName, decoration: const InputDecoration(labelText: 'Yönetici adı')),
            const SizedBox(height: 12),
            PhoneField(controller: _mgrPhone, label: 'Yönetici telefonu', required: false, helperText: 'Sakinler bu numaraya WhatsApp\'tan yazabilir'),
            const SizedBox(height: 24),
            FilledButton.icon(icon: const Icon(Icons.save), label: const Text('Kaydet'), onPressed: _save),
            const SectionHeader('Benim Dairem', icon: Icons.home_outlined),
            const _MyUnitPicker(),
            const SizedBox(height: 24),
            AppCard(
              child: Row(children: [
                const Icon(Icons.account_circle, color: AppColors.navy),
                const SizedBox(width: 12),
                Expanded(child: Text('${me?.name ?? ''}\n${me?.email ?? ''}')),
                TextButton.icon(
                  icon: const Icon(Icons.logout),
                  label: const Text('Çıkış'),
                  onPressed: () {
                    Navigator.of(context).popUntil((r) => r.isFirst);
                    ref.read(repositoryProvider).signOut();
                  },
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final updated = ref.read(settingsValueProvider).copyWith(
          bankName: _bank.text.trim(),
          accountName: _account.text.trim(),
          iban: _iban.text.replaceAll(' ', '').toUpperCase(),
          defaultDues: parseTL(_dues.text),
          paymentTermDays: int.parse(_term.text),
          interestEnabled: _interest,
          monthlyInterestRate: _interest ? double.parse(_rate.text.replaceAll(',', '.')) / 100 : null,
          autoDues: _auto,
          autoReminders: _reminders,
          managerDuesExempt: _mgrExempt,
          managerName: _mgrName.text.trim(),
          managerPhone: phoneFromField(_mgrPhone.text),
        );
    final ok = await guarded(context, () => ref.read(repositoryProvider).saveSettings(updated), success: 'Ayarlar kaydedildi');
    if (ok && mounted) Navigator.pop(context);
  }
}

/// Yöneticinin oturduğu daire (kendi aidatı için)
class _MyUnitPicker extends ConsumerStatefulWidget {
  const _MyUnitPicker();
  @override
  ConsumerState<_MyUnitPicker> createState() => _MyUnitPickerState();
}

class _MyUnitPickerState extends ConsumerState<_MyUnitPicker> {
  String? _unitId;
  ResidentType? _type;

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(meProvider)!;
    final units = ref.watch(unitsProvider).value ?? const [];
    final residents = ref.watch(residentsProvider).value ?? const [];
    final myRes = residents.where((r) => r.id == me.residentId).firstOrNull;
    final unitId = _unitId ?? me.unitId;
    final type = _type ?? myRes?.type ?? me.requestedType;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          me.unitId == null
              ? 'Bir dairede oturuyorsanız seçin; kendi aidatınız da takip edilir.'
              : 'Kayıtlı daireniz: Daire ${units.where((u) => u.id == me.unitId).firstOrNull?.no ?? '-'}',
          style: const TextStyle(color: AppColors.muted),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: unitId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Daire', isDense: true),
          items: [for (final u in units) DropdownMenuItem(value: u.id, child: Text('Daire ${u.no} • ${u.floor}. Kat'))],
          onChanged: (v) => setState(() => _unitId = v),
        ),
        const SizedBox(height: 8),
        SegmentedButton<ResidentType>(
          segments: const [
            ButtonSegment(value: ResidentType.owner, label: Text('Kat Maliki')),
            ButtonSegment(value: ResidentType.tenant, label: Text('Kiracı')),
          ],
          selected: {type},
          onSelectionChanged: (v) => setState(() => _type = v.first),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          icon: const Icon(Icons.link),
          label: const Text('Daireme Bağla'),
          onPressed: unitId == null
              ? null
              : () => guarded(context, () async {
                    final repo = ref.read(repositoryProvider);
                    if (myRes != null) {
                      await repo.saveResident(Resident(
                        id: myRes.id,
                        name: myRes.name,
                        phone: myRes.phone,
                        unitId: unitId,
                        type: type,
                        active: true,
                        uid: me.uid,
                        note: myRes.note,
                        moveInDate: myRes.moveInDate,
                      ));
                      await repo.assignUserUnit(me.uid, unitId);
                      await repo.updateUserContact(me.uid, name: me.name, phone: me.phone, residentType: type);
                    } else {
                      await repo.approveUser(user: me, unitId: unitId, type: type);
                    }
                  }, success: 'Daireniz güncellendi'),
        ),
      ]),
    );
  }
}
