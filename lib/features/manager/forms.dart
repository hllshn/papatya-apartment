import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../shared/attachments.dart';
import '../shared/widgets.dart';

/// Daire seçimi (formlarda)
class UnitDropdown extends ConsumerWidget {
  const UnitDropdown({super.key, required this.value, required this.onChanged});
  final String? value;
  final ValueChanged<String?> onChanged;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final units = ref.watch(unitsProvider).value ?? const [];
    final residents = ref.watch(residentsProvider).value ?? const [];
    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Daire', prefixIcon: Icon(Icons.door_front_door_outlined)),
      items: [
        for (final u in units)
          DropdownMenuItem(
            value: u.id,
            child: Text('Daire ${u.no}  ${residentNames(residents, u.id)}', overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: onChanged,
      validator: (v) => v == null ? 'Daire seçin' : null,
    );
  }
}

// ======================================================================== Ödeme Al

/// Malik / Kiracı / Ortak seçimi (borcun sorumlusu veya ödemeyi yapan taraf)
class PartySelector extends StatelessWidget {
  const PartySelector({super.key, required this.value, required this.onChanged, this.label = 'Taraf'});
  final ResidentType? value;
  final ValueChanged<ResidentType?> onChanged;
  final String label;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
        const SizedBox(height: 4),
        Wrap(spacing: 6, children: [
          for (final p in const <ResidentType?>[ResidentType.owner, ResidentType.tenant, null])
            ChoiceChip(
              label: Text(partyLabel(p)),
              avatar: Icon(p == ResidentType.owner ? Icons.key_outlined : (p == ResidentType.tenant ? Icons.home_outlined : Icons.groups_outlined), size: 16),
              selected: value == p,
              onSelected: (_) => onChanged(p),
            ),
        ]),
      ]);
}

/// Dairede bu tarafa ait aktif kişi (ödeyen adını doldurmak için)
Resident? residentOfParty(List<Resident> all, String unitId, ResidentType? party) {
  if (party == null) return primaryResident(all, unitId);
  return all.where((r) => r.unitId == unitId && r.active && r.type == party).firstOrNull;
}

Future<void> showPaymentSheet(BuildContext context, {String? unitId, int? suggestedAmount, ResidentType? party, bool partyGiven = false, String? note}) =>
    showAppSheet(context, PaymentForm(unitId: unitId, suggestedAmount: suggestedAmount, party: party, partyGiven: partyGiven, note: note));

class PaymentForm extends ConsumerStatefulWidget {
  const PaymentForm({super.key, this.unitId, this.suggestedAmount, this.party, this.partyGiven = false, this.note});
  final String? unitId;
  final int? suggestedAmount;
  final ResidentType? party;
  final bool partyGiven; // true → party (null olsa bile = ortak) bilinçli seçildi
  final String? note;
  @override
  ConsumerState<PaymentForm> createState() => _PaymentFormState();
}

class _PaymentFormState extends ConsumerState<PaymentForm> {
  final _form = GlobalKey<FormState>();
  late String? _unitId = widget.unitId;
  late final _amount = TextEditingController(
      text: widget.suggestedAmount != null && widget.suggestedAmount! > 0 ? formatTL(widget.suggestedAmount!, symbol: false) : '');
  late final _note = TextEditingController(text: widget.note ?? '');
  final _payer = TextEditingController();
  DateTime _date = DateTime.now();
  PaymentMethod _method = PaymentMethod.bank;
  List<AttachmentDraft> _files = [];
  bool _busy = false;
  ResidentType? _party;

  @override
  void initState() {
    super.initState();
    if (_unitId != null) {
      _party = widget.partyGiven ? widget.party : _guessParty(_unitId!);
      _fillPayer(_unitId!);
    }
  }

  /// Borcu olan tek taraf varsa onu seç; yoksa kiracı borçluysa kiracı; yoksa ortak
  ResidentType? _guessParty(String unitId) {
    final l = ledgerFor(ref.read(ledgersProvider), unitId);
    final debtors = l.byParty.entries.where((e) => e.value.hasDebt).map((e) => e.key).toList();
    if (debtors.length == 1) return debtors.single;
    if (debtors.contains(ResidentType.tenant)) return ResidentType.tenant;
    if (debtors.contains(ResidentType.owner)) return ResidentType.owner;
    return null;
  }

  void _fillPayer(String unitId, {bool force = false}) {
    final r = residentOfParty(ref.read(residentsProvider).value ?? const [], unitId, _party);
    if (r != null && (force || _payer.text.isEmpty)) _payer.text = r.name;
  }

  void _setParty(ResidentType? p) => setState(() {
        _party = p;
        if (_unitId == null) return;
        _fillPayer(_unitId!, force: true);
        final d = ledgerFor(ref.read(ledgersProvider), _unitId!).party(p).totalDue;
        if (d > 0) _amount.text = formatTL(d, symbol: false);
      });

  @override
  Widget build(BuildContext context) {
    final ledgers = ref.watch(ledgersProvider);
    final due = _unitId == null ? null : ledgerFor(ledgers, _unitId!).party(_party);
    return SheetScaffold(
      title: 'Ödeme Al',
      subtitle: 'Aidat / borç tahsilatı',
      icon: Icons.add_card,
      iconColor: AppColors.green,
      children: [
        Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            UnitDropdown(
              value: _unitId,
              onChanged: (v) => setState(() {
                _unitId = v;
                if (v != null) {
                  _payer.clear();
                  _party = _guessParty(v);
                  _fillPayer(v);
                  final d = ledgerFor(ref.read(ledgersProvider), v).party(_party).totalDue;
                  if (d > 0) _amount.text = formatTL(d, symbol: false);
                }
              }),
            ),
            if (_unitId != null) ...[
              const SizedBox(height: 12),
              PartySelector(value: _party, onChanged: _setParty, label: 'Ödeyen taraf'),
            ],
            if (due != null && due.totalDue > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '${partyLabel(_party)} borcu: ${formatTL(due.totalDue)}'
                  '${due.interestDue > 0 ? ' (faiz ${formatTL(due.interestDue)} dahil)' : ''}',
                  style: const TextStyle(color: AppColors.red, fontWeight: FontWeight.w600),
                ),
              ),
            const SizedBox(height: 12),
            MoneyField(controller: _amount),
            const SizedBox(height: 12),
            TextFormField(controller: _payer, decoration: const InputDecoration(labelText: 'Ödeyen', prefixIcon: Icon(Icons.person_outline))),
            const SizedBox(height: 12),
            DateField(value: _date, onChanged: (d) => setState(() => _date = d)),
            const SizedBox(height: 12),
            SegmentedButton<PaymentMethod>(
              segments: [for (final m in PaymentMethod.values) ButtonSegment(value: m, label: Text(m == PaymentMethod.waiver ? 'Borç Silme' : m.label))],
              selected: {_method},
              onSelectionChanged: (v) => setState(() => _method = v.first),
            ),
            if (_unitId != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Ödeme yalnızca ${partyLabel(_party).toLowerCase()} borçlarına sayılır (en eski borçtan başlayarak).',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ),
            if (_method == PaymentMethod.waiver)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text('Borç silme/indirim, dairenin borcunu düşer ama kasaya gelir olarak yazılmaz.',
                    style: TextStyle(color: AppColors.muted, fontSize: 12)),
              ),
            const SizedBox(height: 12),
            TextFormField(controller: _note, decoration: const InputDecoration(labelText: 'Not (isteğe bağlı)', prefixIcon: Icon(Icons.notes))),
            const SizedBox(height: 12),
            AttachmentPickerField(drafts: _files, onChanged: (v) => setState(() => _files = v)),
            const SizedBox(height: 20),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppColors.green),
              icon: _busy ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.check),
              label: const Text('Ödemeyi Kaydet'),
              onPressed: _busy ? null : _save,
            ),
          ]),
        ),
      ],
    );
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final repo = ref.read(repositoryProvider);
    final ok = await guarded(context, () async {
      final ids = await uploadDrafts(repo, _files, unitId: _unitId);
      await repo.addPayment(Payment(
        id: repo.newId('payments'),
        unitId: _unitId!,
        amount: parseTL(_amount.text)!,
        date: _date,
        method: _method,
        payerName: _payer.text.trim(),
        note: _note.text.trim(),
        attachmentIds: ids,
        party: _party,
      ));
    }, success: 'Ödeme kaydedildi');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context);
  }
}

// ======================================================================== Borç Ekle (tek veya çok daire)

Future<void> showChargeSheet(BuildContext context, {String? unitId, bool split = false, String? title}) =>
    showAppSheet(context, ChargeForm(unitId: unitId, split: split, initialTitle: title));

/// Tek daireye borç ekleme veya seçili dairelere "Ek Ödeme / Gider Paylaştır".
class ChargeForm extends ConsumerStatefulWidget {
  const ChargeForm({super.key, this.unitId, this.split = false, this.initialTitle});
  final String? unitId;
  final bool split; // true → toplam tutar dairelere bölünür
  final String? initialTitle;
  @override
  ConsumerState<ChargeForm> createState() => _ChargeFormState();
}

class _ChargeFormState extends ConsumerState<ChargeForm> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.initialTitle ?? '');
  final _amount = TextEditingController();
  late ChargeKind _kind = widget.unitId == null ? ChargeKind.extra : ChargeKind.other;
  late bool _split = widget.split;
  late final Set<String> _selected = {if (widget.unitId != null) widget.unitId!};
  DateTime _issue = DateTime.now();
  late DateTime _due = DateTime.now().add(Duration(days: ref.read(settingsValueProvider).paymentTermDays));
  bool _interestFree = false;
  bool _busy = false;
  ResidentType? _party = ResidentType.owner; // demirbaş / ek ödemeler genelde malikin

  @override
  void initState() {
    super.initState();
    if (widget.unitId == null) {
      _selected.addAll((ref.read(unitsProvider).value ?? const []).map((u) => u.id));
    }
  }

  int? get _perUnit {
    final total = parseTL(_amount.text);
    if (total == null || _selected.isEmpty) return null;
    return _split ? (total / _selected.length).round() : total;
  }

  @override
  Widget build(BuildContext context) {
    final units = ref.watch(unitsProvider).value ?? const [];
    final single = widget.unitId != null;
    return SheetScaffold(
      title: single ? 'Borç Ekle' : (_split ? 'Gider Paylaştır' : 'Ek Ödeme'),
      subtitle: single ? null : 'Seçili dairelere borç olarak yansıtılır',
      icon: Icons.request_quote_outlined,
      iconColor: AppColors.orange,
      children: [
        Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextFormField(
              controller: _title,
              decoration: const InputDecoration(labelText: 'Açıklama', hintText: 'ör. Çatı tamiri payı', prefixIcon: Icon(Icons.edit_note)),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Açıklama girin' : null,
            ),
            const SizedBox(height: 12),
            if (!single) ...[
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Daire başı tutar')),
                  ButtonSegment(value: true, label: Text('Toplamı böl')),
                ],
                selected: {_split},
                onSelectionChanged: (v) => setState(() => _split = v.first),
              ),
              const SizedBox(height: 12),
            ],
            MoneyField(controller: _amount, label: _split ? 'Toplam tutar (₺)' : 'Tutar (₺)'),
            if (!single)
              ValueListenableBuilder(
                valueListenable: _amount,
                builder: (_, _, _) => Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    _perUnit == null ? '' : '${_selected.length} daire × ${formatTL(_perUnit!)} = ${formatTL(_perUnit! * _selected.length)}',
                    style: const TextStyle(color: AppColors.navy, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            if (single)
              DropdownButtonFormField<ChargeKind>(
                initialValue: _kind,
                decoration: const InputDecoration(labelText: 'Tür', prefixIcon: Icon(Icons.category_outlined)),
                items: [for (final k in ChargeKind.values) DropdownMenuItem(value: k, child: Text(k.label))],
                onChanged: (v) => setState(() => _kind = v ?? _kind),
              ),
            if (single) const SizedBox(height: 12),
            Row(children: [
              Expanded(child: DateField(label: 'Borç tarihi', value: _issue, onChanged: (d) => setState(() => _issue = d))),
              const SizedBox(width: 8),
              Expanded(child: DateField(label: 'Son ödeme', value: _due, onChanged: (d) => setState(() => _due = d))),
            ]),
            const SizedBox(height: 12),
            PartySelector(value: _party, onChanged: (p) => setState(() => _party = p), label: 'Borçlu'),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                switch (_party) {
                  ResidentType.owner => 'Kat malikinin borcu olarak yazılır (demirbaş, tadilat, ek ödeme...).',
                  ResidentType.tenant => 'Kiracının borcu olarak yazılır (aidat, işletme giderleri...).',
                  null => 'Daire geneli (ortak): malik ve kiracı ikisi de görür.',
                },
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Gecikme faizi uygulanmasın'),
              value: _interestFree,
              onChanged: (v) => setState(() => _interestFree = v),
            ),
            if (!single) ...[
              Row(children: [
                const Expanded(child: Text('Daireler', style: TextStyle(fontWeight: FontWeight.w700))),
                TextButton(onPressed: () => setState(() => _selected.addAll(units.map((u) => u.id))), child: const Text('Tümü')),
                TextButton(onPressed: () => setState(_selected.clear), child: const Text('Hiçbiri')),
              ]),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final u in units)
                  FilterChip(
                    label: Text('${u.no}'),
                    selected: _selected.contains(u.id),
                    onSelected: (v) => setState(() => v ? _selected.add(u.id) : _selected.remove(u.id)),
                  ),
              ]),
            ],
            const SizedBox(height: 20),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppColors.orange),
              icon: const Icon(Icons.check),
              label: Text(single ? 'Borcu Ekle' : 'Dairelere Yansıt'),
              onPressed: _busy ? null : _save,
            ),
          ]),
        ),
      ],
    );
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_selected.isEmpty) {
      showSnack(context, 'En az bir daire seçin', error: true);
      return;
    }
    if (_due.isBefore(_issue)) {
      showSnack(context, 'Son ödeme tarihi borç tarihinden önce olamaz', error: true);
      return;
    }
    setState(() => _busy = true);
    final repo = ref.read(repositoryProvider);
    final per = _perUnit!;
    final ok = await guarded(context, () => repo.addCharges([
          for (final id in _selected)
            Charge(
              id: repo.newId('charges'),
              unitId: id,
              kind: widget.unitId == null ? ChargeKind.extra : _kind,
              title: _title.text.trim(),
              amount: per,
              issueDate: _issue,
              dueDate: _due,
              interestFree: _interestFree,
              party: _party,
              createdAt: DateTime.now(),
            ),
        ]), success: '${_selected.length} daireye borç eklendi');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context);
  }
}

// ======================================================================== Gider

Future<void> showExpenseSheet(BuildContext context, {Expense? existing}) => showAppSheet(context, ExpenseForm(existing: existing));

class ExpenseForm extends ConsumerStatefulWidget {
  const ExpenseForm({super.key, this.existing});
  final Expense? existing;
  @override
  ConsumerState<ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends ConsumerState<ExpenseForm> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  late final _amount = TextEditingController(text: widget.existing == null ? '' : formatTL(widget.existing!.amount, symbol: false));
  late final _note = TextEditingController(text: widget.existing?.note ?? '');
  late String _category = widget.existing?.category ?? expenseCategories.first;
  late ExpenseFrequency _freq = widget.existing?.frequency ?? ExpenseFrequency.monthly;
  late DateTime _date = widget.existing?.date ?? DateTime.now();
  List<AttachmentDraft> _files = [];
  bool _busy = false;

  @override
  Widget build(BuildContext context) => SheetScaffold(
        title: widget.existing == null ? 'Gider Ekle' : 'Gideri Düzenle',
        subtitle: 'Tüm kat malikleri giderleri ve dekontları görebilir',
        icon: Icons.remove_circle_outline,
        iconColor: AppColors.red,
        children: [
          Form(
            key: _form,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SegmentedButton<ExpenseFrequency>(
                segments: const [
                  ButtonSegment(value: ExpenseFrequency.monthly, label: Text('Aylık Gider'), icon: Icon(Icons.calendar_view_month)),
                  ButtonSegment(value: ExpenseFrequency.yearly, label: Text('Yıllık Gider'), icon: Icon(Icons.calendar_today)),
                ],
                selected: {_freq},
                onSelectionChanged: (v) => setState(() => _freq = v.first),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 12),
                child: Text(
                  _freq == ExpenseFrequency.monthly
                      ? 'Düzenli aylık giderler: elektrik, su, temizlik, asansör bakımı...'
                      : 'Yıllık / dönemsel giderler: sigorta, boya, büyük tamirat, yıllık muayene...',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ),
              TextFormField(
                controller: _title,
                decoration: const InputDecoration(labelText: 'Açıklama', prefixIcon: Icon(Icons.edit_note)),
                validator: (v) => (v ?? '').trim().isEmpty ? 'Açıklama girin' : null,
              ),
              const SizedBox(height: 12),
              MoneyField(controller: _amount),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: const InputDecoration(labelText: 'Kategori', prefixIcon: Icon(Icons.category_outlined)),
                items: [for (final c in expenseCategories) DropdownMenuItem(value: c, child: Text(c))],
                onChanged: (v) => setState(() => _category = v ?? _category),
              ),
              const SizedBox(height: 12),
              DateField(value: _date, onChanged: (d) => setState(() => _date = d)),
              const SizedBox(height: 12),
              TextFormField(controller: _note, maxLines: 2, decoration: const InputDecoration(labelText: 'Not (isteğe bağlı)', prefixIcon: Icon(Icons.notes))),
              const SizedBox(height: 12),
              if (widget.existing?.attachmentIds.isNotEmpty ?? false) ...[
                AttachmentList(ids: widget.existing!.attachmentIds),
                const SizedBox(height: 8),
              ],
              AttachmentPickerField(drafts: _files, onChanged: (v) => setState(() => _files = v)),
              const SizedBox(height: 20),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.red),
                icon: _busy ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.check),
                label: const Text('Gideri Kaydet'),
                onPressed: _busy ? null : _save,
              ),
            ]),
          ),
        ],
      );

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final repo = ref.read(repositoryProvider);
    final ok = await guarded(context, () async {
      final ids = await uploadDrafts(repo, _files); // unitId null → herkese açık dekont
      await repo.saveExpense(Expense(
        id: widget.existing?.id ?? repo.newId('expenses'),
        title: _title.text.trim(),
        category: _category,
        amount: parseTL(_amount.text)!,
        date: _date,
        frequency: _freq,
        note: _note.text.trim(),
        attachmentIds: [...?widget.existing?.attachmentIds, ...ids],
        createdAt: widget.existing?.createdAt,
      ));
    }, success: 'Gider kaydedildi');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context);
  }
}

// ======================================================================== Gelir

Future<void> showIncomeSheet(BuildContext context) => showAppSheet(context, const IncomeForm());

class IncomeForm extends ConsumerStatefulWidget {
  const IncomeForm({super.key});
  @override
  ConsumerState<IncomeForm> createState() => _IncomeFormState();
}

class _IncomeFormState extends ConsumerState<IncomeForm> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  DateTime _date = DateTime.now();
  List<AttachmentDraft> _files = [];
  bool _busy = false;

  @override
  Widget build(BuildContext context) => SheetScaffold(
        title: 'Gelir Ekle',
        subtitle: 'Aidat dışı gelirler (devir, kira, faiz geliri...). Aidat tahsilatı için "Ödeme Al" kullanın.',
        icon: Icons.add_circle_outline,
        iconColor: AppColors.green,
        children: [
          Form(
            key: _form,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextFormField(
                controller: _title,
                decoration: const InputDecoration(labelText: 'Açıklama', prefixIcon: Icon(Icons.edit_note)),
                validator: (v) => (v ?? '').trim().isEmpty ? 'Açıklama girin' : null,
              ),
              const SizedBox(height: 12),
              MoneyField(controller: _amount),
              const SizedBox(height: 12),
              DateField(value: _date, onChanged: (d) => setState(() => _date = d)),
              const SizedBox(height: 12),
              TextFormField(controller: _note, decoration: const InputDecoration(labelText: 'Not', prefixIcon: Icon(Icons.notes))),
              const SizedBox(height: 12),
              AttachmentPickerField(drafts: _files, onChanged: (v) => setState(() => _files = v)),
              const SizedBox(height: 20),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.green),
                icon: const Icon(Icons.check),
                label: const Text('Geliri Kaydet'),
                onPressed: _busy ? null : _save,
              ),
            ]),
          ),
        ],
      );

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final repo = ref.read(repositoryProvider);
    final ok = await guarded(context, () async {
      final ids = await uploadDrafts(repo, _files);
      await repo.saveIncome(Income(
        id: repo.newId('incomes'),
        title: _title.text.trim(),
        amount: parseTL(_amount.text)!,
        date: _date,
        note: _note.text.trim(),
        attachmentIds: ids,
      ));
    }, success: 'Gelir kaydedildi');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context);
  }
}
