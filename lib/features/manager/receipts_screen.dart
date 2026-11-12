import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/pdf_reports.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../shared/attachments.dart';
import '../shared/widgets.dart';

/// Dekontun bağlı olduğu kayıt türü
enum ReceiptType { expense, payment, income, notice, announcement }

extension ReceiptTypeX on ReceiptType {
  String get label => switch (this) {
        ReceiptType.expense => 'Gider',
        ReceiptType.payment => 'Aidat Tahsilatı',
        ReceiptType.income => 'Gelir',
        ReceiptType.notice => 'Ödeme Bildirimi',
        ReceiptType.announcement => 'Duyuru',
      };
  IconData get icon => switch (this) {
        ReceiptType.expense => Icons.arrow_upward,
        ReceiptType.payment => Icons.arrow_downward,
        ReceiptType.income => Icons.payments_outlined,
        ReceiptType.notice => Icons.upload_file,
        ReceiptType.announcement => Icons.campaign_outlined,
      };
  Color get color => switch (this) {
        ReceiptType.expense => AppColors.red,
        ReceiptType.payment => AppColors.green,
        ReceiptType.income => AppColors.teal,
        ReceiptType.notice => AppColors.orange,
        ReceiptType.announcement => AppColors.blue,
      };
}

/// Arşivde tek satır = tek dosya
class ReceiptEntry {
  final String attachmentId;
  final ReceiptType type;
  final String title;
  final String who; // ödeyen / gönderen / yükleyen
  final int? unitNo;
  final int? amount;
  final DateTime date; // kaydın tarihi (ödeme/gider tarihi)
  final String? status; // bildirim durumu
  final String recordKey; // aynı kayda bağlı birden çok dosya tutarı tek sayılsın

  const ReceiptEntry({
    required this.attachmentId,
    required this.recordKey,
    required this.type,
    required this.title,
    required this.who,
    this.unitNo,
    this.amount,
    required this.date,
    this.status,
  });

  String get searchText => '$title $who ${unitNo != null ? 'daire $unitNo' : ''} ${type.label}'.toLowerCase();
}

final receiptEntriesProvider = Provider<List<ReceiptEntry>>((ref) {
  final s = ref.watch(settingsValueProvider);
  final units = {for (final u in ref.watch(unitsProvider).value ?? const <Unit>[]) u.id: u.no};
  final out = <ReceiptEntry>[];
  for (final p in ref.watch(paymentsProvider).value ?? const <Payment>[]) {
    for (final a in p.attachmentIds) {
      out.add(ReceiptEntry(
        attachmentId: a,
        recordKey: 'p_${p.id}',
        type: ReceiptType.payment,
        title: p.note.isEmpty ? '${p.method.label} ödeme' : p.note,
        who: p.payerName.isEmpty ? '-' : p.payerName,
        unitNo: units[p.unitId],
        amount: p.amount,
        date: p.date,
      ));
    }
  }
  for (final e in ref.watch(expensesProvider).value ?? const <Expense>[]) {
    for (final a in e.attachmentIds) {
      out.add(ReceiptEntry(
        attachmentId: a,
        recordKey: 'e_${e.id}',
        type: ReceiptType.expense,
        title: '${e.title} (${e.frequency.label.toLowerCase()} · ${e.category})',
        who: s.managerName,
        amount: e.amount,
        date: e.date,
      ));
    }
  }
  for (final i in ref.watch(incomesProvider).value ?? const <Income>[]) {
    for (final a in i.attachmentIds) {
      out.add(ReceiptEntry(attachmentId: a, recordKey: 'i_${i.id}', type: ReceiptType.income, title: i.title, who: s.managerName, amount: i.amount, date: i.date));
    }
  }
  // Onaylanan bildirimin dekontu ödemeye taşınır; çift görünmesin diye sadece bekleyen/reddedilenler
  for (final n in ref.watch(noticesProvider).value ?? const <PaymentNotice>[]) {
    if (n.status == NoticeStatus.approved) continue;
    for (final a in n.attachmentIds) {
      out.add(ReceiptEntry(
        attachmentId: a,
        recordKey: 'n_${n.id}',
        type: ReceiptType.notice,
        title: n.note.isEmpty ? 'Ödeme bildirimi' : n.note,
        who: n.senderName,
        unitNo: units[n.unitId],
        amount: n.amount,
        date: n.date,
        status: n.status == NoticeStatus.pending ? 'Onay bekliyor' : 'Reddedildi',
      ));
    }
  }
  for (final an in ref.watch(announcementsProvider).value ?? const <Announcement>[]) {
    for (final a in an.attachmentIds) {
      out.add(ReceiptEntry(attachmentId: a, recordKey: 'a_${an.id}', type: ReceiptType.announcement, title: an.title, who: s.managerName, date: an.createdAt));
    }
  }
  out.sort((a, b) => b.date.compareTo(a.date));
  return out;
});

/// Dosya bilgisi (ad, tür, yüklenme zamanı) — tembel yüklenir ve önbelleğe alınır
final attachmentInfoProvider = FutureProvider.family<Attachment?, String>((ref, id) => ref.watch(repositoryProvider).attachmentInfo(id));

class ReceiptsScreen extends ConsumerStatefulWidget {
  const ReceiptsScreen({super.key});
  @override
  ConsumerState<ReceiptsScreen> createState() => _ReceiptsScreenState();
}

class _ReceiptsScreenState extends ConsumerState<ReceiptsScreen> {
  String _q = '';
  ReceiptType? _type;
  int? _year = DateTime.now().year;
  final _selected = <String>{};
  bool _busy = false;

  List<ReceiptEntry> _filtered(List<ReceiptEntry> all) => all.where((e) {
        if (_type != null && e.type != _type) return false;
        if (_year != null && e.date.year != _year) return false;
        if (_q.isNotEmpty && !e.searchText.contains(_q)) return false;
        return true;
      }).toList();

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(receiptEntriesProvider);
    final list = _filtered(all);
    final years = {...all.map((e) => e.date.year), DateTime.now().year}.toList()..sort((a, b) => b.compareTo(a));
    final total = _uniqueTotal(list);
    final selecting = _selected.isNotEmpty;

    // aylara göre grupla
    final groups = <String, List<ReceiptEntry>>{};
    for (final e in list) {
      (groups[monthLabel(e.date)] ??= []).add(e);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(selecting ? '${_selected.length} dekont seçildi' : 'Dekont Arşivi'),
        leading: selecting ? IconButton(icon: const Icon(Icons.close), onPressed: () => setState(_selected.clear)) : null,
        actions: [
          if (selecting)
            IconButton(
              tooltip: 'Görünenlerin tümünü seç',
              icon: const Icon(Icons.select_all),
              onPressed: () => setState(() => _selected.addAll(list.map((e) => e.attachmentId))),
            )
          else
            IconButton(
              tooltip: 'Dökümü PDF olarak paylaş',
              icon: const Icon(Icons.picture_as_pdf),
              onPressed: list.isEmpty ? null : () => _sharePdf(list),
            ),
        ],
      ),
      bottomNavigationBar: selecting
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: FilledButton.icon(
                  icon: _busy
                      ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.ios_share),
                  label: Text('${_selected.length} dekontu paylaş'),
                  onPressed: _busy ? null : () => _shareFiles(all.where((e) => _selected.contains(e.attachmentId)).toList()),
                ),
              ),
            )
          : null,
      body: Constrained(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 40), children: [
          AppCard(
            child: Row(children: [
              const CircleIcon(Icons.folder_copy_outlined, color: AppColors.navy),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${list.length} belge', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  Text('Toplam tutar ${formatTL(total)}', style: const TextStyle(color: AppColors.muted)),
                ]),
              ),
              DropdownButton<int?>(
                value: _year,
                underline: const SizedBox(),
                items: [
                  const DropdownMenuItem(value: null, child: Text('Tüm yıllar')),
                  for (final y in years) DropdownMenuItem(value: y, child: Text('$y')),
                ],
                onChanged: (v) => setState(() => _year = v),
              ),
            ]),
          ),
          const SizedBox(height: 12),
          TextField(
            decoration: const InputDecoration(hintText: 'Kişi, daire veya açıklama ara', prefixIcon: Icon(Icons.search)),
            onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(label: const Text('Tümü'), selected: _type == null, onSelected: (_) => setState(() => _type = null)),
              ),
              for (final t in ReceiptType.values)
                if (all.any((e) => e.type == t))
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      avatar: Icon(t.icon, size: 16, color: t.color),
                      label: Text(t.label),
                      selected: _type == t,
                      onSelected: (_) => setState(() => _type = t),
                    ),
                  ),
            ]),
          ),
          if (!selecting && list.isNotEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Açmak için dokunun, paylaşmak üzere seçmek için basılı tutun.',
                  style: TextStyle(color: AppColors.muted, fontSize: 12)),
            ),
          if (list.isEmpty)
            const EmptyState(
              icon: Icons.receipt_long_outlined,
              text: 'Dekont bulunamadı.\nGider, ödeme veya gelir eklerken "Dekont / Resim Ekle" ile yüklenen belgeler burada toplanır.',
            ),
          for (final g in groups.entries) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
              child: Text('${g.key} · ${g.value.length} belge',
                  style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.muted)),
            ),
            for (final e in g.value)
              _ReceiptTile(
                entry: e,
                selected: _selected.contains(e.attachmentId),
                selecting: selecting,
                onTap: () {
                  if (selecting) {
                    setState(() => _selected.contains(e.attachmentId) ? _selected.remove(e.attachmentId) : _selected.add(e.attachmentId));
                  } else {
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => AttachmentViewer(id: e.attachmentId)));
                  }
                },
                onLongPress: () => setState(() => _selected.add(e.attachmentId)),
              ),
          ],
        ]),
      ),
    );
  }

  /// Bir kayda birden çok dosya bağlıysa tutar bir kez sayılır
  static int _uniqueTotal(List<ReceiptEntry> list) {
    final seen = <String>{};
    var t = 0;
    for (final e in list) {
      if (seen.add(e.recordKey)) t += e.amount ?? 0;
    }
    return t;
  }

  String _fileName(ReceiptEntry e, Attachment? info) {
    final ext = (info?.name.contains('.') ?? false) ? info!.name.split('.').last : (info?.isPdf ?? false ? 'pdf' : 'jpg');
    final who = e.who.replaceAll(RegExp(r'[^A-Za-zÇĞİÖŞÜçğıöşü0-9]+'), '_');
    final d = '${e.date.year}-${e.date.month.toString().padLeft(2, '0')}-${e.date.day.toString().padLeft(2, '0')}';
    return '${d}_${e.unitNo != null ? 'Daire${e.unitNo}_' : ''}${e.type.label.replaceAll(' ', '')}_$who.$ext';
  }

  Future<void> _shareFiles(List<ReceiptEntry> entries) async {
    if (entries.length > 20 &&
        !await confirm(context, 'Çok sayıda dosya', '${entries.length} dosya paylaşılacak. Bu işlem biraz sürebilir.',
            ok: 'Devam', danger: false)) {
      return;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    final repo = ref.read(repositoryProvider);
    final ok = await guarded(context, () async {
      final files = <XFile>[];
      final names = <String>[];
      for (final e in entries) {
        final info = await repo.attachmentInfo(e.attachmentId);
        final bytes = await repo.downloadAttachment(e.attachmentId);
        final name = _fileName(e, info);
        files.add(XFile.fromData(bytes, mimeType: info?.mime, name: name));
        names.add(name);
      }
      await SharePlus.instance.share(ShareParams(
        files: files,
        fileNameOverrides: names,
        subject: '${ref.read(settingsValueProvider).buildingName} dekontları',
      ));
    });
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) _selected.clear();
    });
  }

  Future<void> _sharePdf(List<ReceiptEntry> list) async {
    final repo = ref.read(repositoryProvider);
    await guarded(context, () async {
      final infos = <String, Attachment?>{};
      for (final e in list) {
        infos[e.attachmentId] = await repo.attachmentInfo(e.attachmentId);
      }
      final rows = [
        for (final e in list)
          ReceiptRow(
            date: e.date,
            type: e.type.label,
            title: e.status == null ? e.title : '${e.title} (${e.status})',
            who: e.who,
            unitNo: e.unitNo,
            amount: e.amount,
            fileName: infos[e.attachmentId]?.name ?? '-',
            uploadedAt: infos[e.attachmentId]?.createdAt,
          ),
      ];
      final period = _year == null ? 'Tüm yıllar' : '$_year${_type == null ? '' : ' · ${_type!.label}'}';
      final bytes = await buildReceiptsPdf(ref.read(settingsValueProvider), rows, period, total: _uniqueTotal(list));
      await sharePdf(bytes, 'papatya-dekont-dokumu-${_year ?? 'tum'}.pdf');
    });
  }
}

class _ReceiptTile extends ConsumerWidget {
  const _ReceiptTile({required this.entry, required this.selected, required this.selecting, required this.onTap, required this.onLongPress});
  final ReceiptEntry entry;
  final bool selected;
  final bool selecting;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = entry;
    final info = ref.watch(attachmentInfoProvider(e.attachmentId)).value;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? AppColors.blueSoft : Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              if (selecting)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Icon(selected ? Icons.check_circle : Icons.radio_button_unchecked,
                      color: selected ? AppColors.blue : AppColors.grey),
                ),
              Stack(clipBehavior: Clip.none, children: [
                CircleIcon(e.type.icon, color: e.type.color, size: 44),
                Positioned(
                  right: -4,
                  bottom: -4,
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                    child: Icon(info?.isPdf ?? false ? Icons.picture_as_pdf : Icons.image, size: 15,
                        color: info?.isPdf ?? false ? AppColors.red : AppColors.blue),
                  ),
                ),
              ]),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(
                    [e.type.label, if (e.unitNo != null) 'Daire ${e.unitNo}', e.who].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                  Text(
                    'Tarih ${fmtDate(e.date)}${info?.createdAt != null ? ' · yüklendi ${fmtDateTime(info!.createdAt!)}' : ''}',
                    style: const TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                  if (e.status != null)
                    Padding(padding: const EdgeInsets.only(top: 4), child: Pill(e.status!, color: AppColors.orange)),
                ]),
              ),
              if (e.amount != null)
                Text(formatTL(e.amount!), style: TextStyle(fontWeight: FontWeight.w800, color: e.type.color)),
            ]),
          ),
        ),
      ),
    );
  }
}
