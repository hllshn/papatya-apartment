import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/contact.dart';
import '../../core/dates.dart';
import '../../core/messages.dart';
import '../../core/money.dart';
import '../../core/pdf_reports.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../shared/share_cards.dart';
import '../shared/widgets.dart';

// ======================================================================== Duyuru

Future<void> showAnnouncementSheet(BuildContext context, {List<MessageTemplate> templates = announcementTemplates, String title = 'Duyuru Gönder'}) =>
    showAppSheet(context, AnnouncementSheet(templates: templates, title: title));

class AnnouncementSheet extends ConsumerStatefulWidget {
  const AnnouncementSheet({super.key, required this.templates, required this.title});
  final List<MessageTemplate> templates;
  final String title;
  @override
  ConsumerState<AnnouncementSheet> createState() => _AnnouncementSheetState();
}

class _AnnouncementSheetState extends ConsumerState<AnnouncementSheet> {
  late MessageTemplate _tpl = widget.templates.first;
  late final _title = TextEditingController(text: _tpl.title);
  late final _body = TextEditingController(text: _tpl.body);
  bool _publish = true;

  @override
  Widget build(BuildContext context) => SheetScaffold(
        title: widget.title,
        icon: Icons.campaign_outlined,
        iconColor: AppColors.blue,
        children: [
          DropdownButtonFormField<MessageTemplate>(
            initialValue: _tpl,
            decoration: const InputDecoration(labelText: 'Duyuru Şablonu'),
            items: [for (final t in widget.templates) DropdownMenuItem(value: t, child: Text(t.title))],
            onChanged: (t) => setState(() {
              _tpl = t!;
              _title.text = t.body.isEmpty ? '' : t.title;
              _body.text = t.body;
            }),
          ),
          const SizedBox(height: 12),
          TextField(controller: _title, decoration: const InputDecoration(labelText: 'Başlık')),
          const SizedBox(height: 12),
          TextField(
            controller: _body,
            minLines: 4,
            maxLines: 10,
            decoration: const InputDecoration(labelText: 'Mesaj İçeriği', alignLabelWithHint: true),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Uygulamada da yayınla'),
            subtitle: const Text('Tüm sakinler "Duyurular" bölümünde görür'),
            value: _publish,
            onChanged: (v) => setState(() => _publish = v),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.green),
            icon: const Icon(Icons.share),
            label: const Text('WhatsApp Grubunda Paylaş'),
            onPressed: () async {
              if (!await _save() || !context.mounted) return;
              final sheet = CardShareSheet(
                title: 'Duyuru',
                card: AnnouncementCard(
                    settings: ref.read(settingsValueProvider), title: _title.text.trim(), body: _body.text.trim(), date: DateTime.now()),
                text: _text,
                fileName: 'papatya-duyuru.png',
              );
              final navCtx = (Navigator.of(context)..pop()).context;
              if (navCtx.mounted) showAppSheet(navCtx, sheet);
            },
          ),
          if (_publish) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.publish),
              label: const Text('Sadece Uygulamada Yayınla'),
              onPressed: () async {
                if (await _save() && context.mounted) Navigator.pop(context);
              },
            ),
          ],
        ],
      );

  String get _text => _title.text.trim().isEmpty ? _body.text.trim() : '*${_title.text.trim()}*\n\n${_body.text.trim()}';

  Future<bool> _save() async {
    if (_body.text.trim().isEmpty) {
      showSnack(context, 'Mesaj içeriği boş olamaz', error: true);
      return false;
    }
    if (!_publish) return true;
    final repo = ref.read(repositoryProvider);
    return guarded(
      context,
      () => repo.saveAnnouncement(Announcement(
        id: repo.newId('announcements'),
        title: _title.text.trim().isEmpty ? 'Duyuru' : _title.text.trim(),
        body: _body.text.trim(),
        createdAt: DateTime.now(),
      )),
      success: 'Duyuru yayınlandı',
    );
  }
}

// ======================================================================== Oylama

Future<void> showPollSheet(BuildContext context) => showAppSheet(context, const PollSheet());

class PollSheet extends ConsumerStatefulWidget {
  const PollSheet({super.key});
  @override
  ConsumerState<PollSheet> createState() => _PollSheetState();
}

class _PollSheetState extends ConsumerState<PollSheet> {
  final _q = TextEditingController();
  final _options = [TextEditingController(text: 'Evet'), TextEditingController(text: 'Hayır')];

  @override
  Widget build(BuildContext context) => SheetScaffold(
        title: 'Oylama Başlat',
        subtitle: 'Her daire bir oy kullanır',
        icon: Icons.how_to_vote_outlined,
        iconColor: AppColors.purple,
        children: [
          TextField(controller: _q, maxLines: 2, decoration: const InputDecoration(labelText: 'Soru')),
          const SizedBox(height: 12),
          for (var i = 0; i < _options.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextField(
                controller: _options[i],
                decoration: InputDecoration(
                  labelText: 'Seçenek ${i + 1}',
                  suffixIcon: _options.length > 2
                      ? IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _options.removeAt(i)))
                      : null,
                ),
              ),
            ),
          if (_options.length < 6)
            TextButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Seçenek ekle'),
              onPressed: () => setState(() => _options.add(TextEditingController())),
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.purple),
            icon: const Icon(Icons.check),
            label: const Text('Oylamayı Yayınla'),
            onPressed: () async {
              final opts = _options.map((c) => c.text.trim()).where((t) => t.isNotEmpty).toList();
              if (_q.text.trim().isEmpty || opts.length < 2) {
                showSnack(context, 'Soru ve en az 2 seçenek girin', error: true);
                return;
              }
              final repo = ref.read(repositoryProvider);
              final ok = await guarded(
                context,
                () => repo.savePoll(Poll(id: repo.newId('polls'), question: _q.text.trim(), options: opts, createdAt: DateTime.now())),
                success: 'Oylama yayınlandı',
              );
              if (ok && context.mounted) {
                final s = ref.read(settingsValueProvider);
                Navigator.pop(context);
                await shareToWhatsApp(context,
                    '🗳️ *${s.buildingName} Oylama*\n\n${_q.text.trim()}\n\n${opts.map((o) => '• $o').join('\n')}\n\nOyunuzu uygulamadaki "Duyurular" bölümünden kullanabilirsiniz.');
              }
            },
          ),
        ],
      );
}

// ======================================================================== Aylık / Yıllık Özet (PDF)

Future<void> showSummarySheet(BuildContext context, {required bool yearly}) => showAppSheet(context, SummarySheet(yearly: yearly));

class SummarySheet extends ConsumerStatefulWidget {
  const SummarySheet({super.key, required this.yearly});
  final bool yearly;
  @override
  ConsumerState<SummarySheet> createState() => _SummarySheetState();
}

class _SummarySheetState extends ConsumerState<SummarySheet> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  late bool _yearly = widget.yearly;
  bool _busy = false;

  ReportData _data() {
    final residents = ref.read(residentsProvider).value ?? const [];
    return ReportData(
      settings: ref.read(settingsValueProvider),
      units: ref.read(unitsProvider).value ?? const [],
      ledgers: ref.read(ledgersProvider),
      payments: ref.read(paymentsProvider).value ?? const [],
      incomes: ref.read(incomesProvider).value ?? const [],
      expenses: ref.read(expensesProvider).value ?? const [],
      nameOf: (id) => residentNames(residents, id),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(ledgersProvider);
    final d = _data();
    final m = monthSummary(d, _month);
    bool inY(DateTime x) => x.year == _month.year;
    final yi = d.incomeIn(inY), ye = d.expenseIn(inY);
    return SheetScaffold(
      title: _yearly ? 'Yıl Sonu Özeti' : 'Aylık Faaliyet Özeti',
      icon: _yearly ? Icons.bar_chart : Icons.description_outlined,
      children: [
        SegmentedButton<bool>(
          segments: const [ButtonSegment(value: false, label: Text('Aylık')), ButtonSegment(value: true, label: Text('Yıllık'))],
          selected: {_yearly},
          onSelectionChanged: (v) => setState(() => _yearly = v.first),
        ),
        const SizedBox(height: 8),
        MonthNavigator(month: _month, yearOnly: _yearly, onChanged: (v) => setState(() => _month = v)),
        const SizedBox(height: 8),
        AppCard(
          child: Column(children: [
            Row(children: [
              _Num(formatTL(_yearly ? yi : m.income, showSign: true), 'Gelir', AppColors.green),
              _Num(formatTL(-(_yearly ? ye : m.expense)), 'Gider', AppColors.red),
              _Num(formatTL(_yearly ? yi - ye : m.net), 'Net', AppColors.navy),
            ]),
            if (!_yearly) ...[
              const Divider(height: 28),
              Row(children: [
                _Num(formatTL(m.collected), 'Tahsilat', AppColors.blue),
                _Num(formatTL(m.outstanding), 'Borç', AppColors.orange),
                _Num('${m.paidCount}/${m.totalCount}', 'Ödeme', AppColors.green),
              ]),
            ],
          ]),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: AppColors.blue),
          icon: _busy ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.picture_as_pdf),
          label: const Text('Özeti PDF Olarak Paylaş'),
          onPressed: _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  await guarded(context, () async {
                    final bytes = _yearly ? await buildYearlyPdf(d, _month.year) : await buildMonthlyPdf(d, _month);
                    await sharePdf(bytes, _yearly ? 'papatya-yil-sonu-${_month.year}.pdf' : 'papatya-${periodKey(_month)}-ozet.pdf');
                  });
                  if (mounted) setState(() => _busy = false);
                },
        ),
      ],
    );
  }
}

class _Num extends StatelessWidget {
  const _Num(this.value, this.label, this.color);
  final String value, label;
  final Color color;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(children: [
          FittedBox(child: Text(value, style: TextStyle(color: color, fontSize: 19, fontWeight: FontWeight.w800))),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(color: AppColors.muted)),
        ]),
      );
}

// ======================================================================== Toplantı daveti

Future<void> showMeetingSheet(BuildContext context) => showAppSheet(context, const MeetingSheet());

class MeetingSheet extends ConsumerStatefulWidget {
  const MeetingSheet({super.key});
  @override
  ConsumerState<MeetingSheet> createState() => _MeetingSheetState();
}

class _MeetingSheetState extends ConsumerState<MeetingSheet> {
  DateTime _when = DateTime.now().add(const Duration(days: 7)).copyWith(hour: 20, minute: 0);
  final _place = TextEditingController(text: 'Apartman girişi');
  final _agenda = TextEditingController(text: '1. Açılış ve yoklama\n2. Yönetim faaliyet raporu\n3. Aidat ve bütçe\n4. Dilek ve temenniler');

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsValueProvider);
    return SheetScaffold(
      title: 'Toplantı Daveti',
      icon: Icons.groups_outlined,
      iconColor: AppColors.navy,
      children: [
        Row(children: [
          Expanded(child: DateField(value: _when, onChanged: (d) => setState(() => _when = d.copyWith(hour: _when.hour, minute: _when.minute)))),
          const SizedBox(width: 8),
          Expanded(
            child: InkWell(
              onTap: () async {
                final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_when));
                if (t != null) setState(() => _when = _when.copyWith(hour: t.hour, minute: t.minute));
              },
              child: InputDecorator(
                decoration: const InputDecoration(labelText: 'Saat', prefixIcon: Icon(Icons.schedule)),
                child: Text('${_when.hour.toString().padLeft(2, '0')}:${_when.minute.toString().padLeft(2, '0')}'),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        TextField(controller: _place, decoration: const InputDecoration(labelText: 'Yer', prefixIcon: Icon(Icons.place_outlined))),
        const SizedBox(height: 12),
        TextField(controller: _agenda, minLines: 4, maxLines: 8, decoration: const InputDecoration(labelText: 'Gündem', alignLabelWithHint: true)),
        const SizedBox(height: 16),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: AppColors.green),
          icon: const Icon(Icons.share),
          label: const Text('Duyur ve WhatsApp\'ta Paylaş'),
          onPressed: () async {
            final text = meetingInviteText(s, _when, _place.text.trim(), _agenda.text.trim());
            final repo = ref.read(repositoryProvider);
            await guarded(context, () => repo.saveAnnouncement(Announcement(
                  id: repo.newId('announcements'),
                  title: 'Kat Malikleri Toplantısı',
                  body: text.replaceAll('*', ''),
                  createdAt: DateTime.now(),
                )));
            if (!context.mounted) return;
            final sheet = CardShareSheet(
              title: 'Toplantı Daveti',
              card: AnnouncementCard(
                settings: s,
                title: 'Kat Malikleri Toplantısı',
                heading: 'Toplantı Daveti',
                body: 'Tarih: ${fmtDateTime(_when)}\nYer: ${_place.text.trim()}\n\nGündem:\n${_agenda.text.trim()}\n\n'
                    'Katılımınız önemlidir. Katılamayacak malikler vekâletname ile temsil edilebilir.',
                date: DateTime.now(),
              ),
              text: text,
              fileName: 'papatya-toplanti.png',
            );
            final navCtx = (Navigator.of(context)..pop()).context;
            if (navCtx.mounted) showAppSheet(navCtx, sheet);
          },
        ),
      ],
    );
  }
}

// ======================================================================== Hoşgeldin & Veda

Future<void> showWelcomeSheet(BuildContext context) => showAppSheet(context, const WelcomeSheet());

class WelcomeSheet extends ConsumerStatefulWidget {
  const WelcomeSheet({super.key});
  @override
  ConsumerState<WelcomeSheet> createState() => _WelcomeSheetState();
}

class _WelcomeSheetState extends ConsumerState<WelcomeSheet> {
  bool _welcome = true;
  final _name = TextEditingController();
  int _unit = 1;

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsValueProvider);
    final text = _welcome ? welcomeText(s, _name.text.trim(), _unit) : farewellText(s, _name.text.trim(), _unit);
    return SheetScaffold(
      title: 'Hoşgeldin & Veda',
      icon: Icons.handshake_outlined,
      iconColor: AppColors.green,
      children: [
        SegmentedButton<bool>(
          segments: const [ButtonSegment(value: true, label: Text('Hoş geldin')), ButtonSegment(value: false, label: Text('Veda'))],
          selected: {_welcome},
          onSelectionChanged: (v) => setState(() => _welcome = v.first),
        ),
        const SizedBox(height: 12),
        TextField(controller: _name, decoration: const InputDecoration(labelText: 'Komşunun adı'), onChanged: (_) => setState(() {})),
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          initialValue: _unit,
          decoration: const InputDecoration(labelText: 'Daire'),
          items: [for (var i = 1; i <= s.unitCount; i++) DropdownMenuItem(value: i, child: Text('Daire $i'))],
          onChanged: (v) => setState(() => _unit = v ?? 1),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: const Color(0xFFE3F2FD), borderRadius: BorderRadius.circular(14)),
          child: Text(text),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            icon: const Icon(Icons.edit_note),
            label: Text(_welcome ? 'Hoş geldin metnini düzenle' : 'Veda metnini düzenle'),
            onPressed: () => showAppSheet(context, TemplateEditorSheet(welcome: _welcome)),
          ),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: AppColors.green),
          icon: const Icon(Icons.share),
          label: const Text('WhatsApp Grubunda Paylaş'),
          onPressed: () => shareToWhatsApp(context, text),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.campaign_outlined),
          label: const Text('Uygulamada Duyuru Olarak Yayınla'),
          onPressed: () async {
            final repo = ref.read(repositoryProvider);
            await guarded(
              context,
              () => repo.saveAnnouncement(Announcement(
                id: repo.newId('announcements'),
                title: _welcome ? 'Aramıza Hoş Geldiniz' : 'Güle Güle Komşumuz',
                body: text,
                createdAt: DateTime.now(),
              )),
              success: 'Duyuru yayınlandı',
            );
          },
        ),
      ],
    );
  }
}

/// Hoş geldin / veda şablonu düzenleyici — ayarlara kaydedilir, tüm yöneticiler için geçerlidir.
class TemplateEditorSheet extends ConsumerStatefulWidget {
  const TemplateEditorSheet({super.key, required this.welcome});
  final bool welcome;
  @override
  ConsumerState<TemplateEditorSheet> createState() => _TemplateEditorSheetState();
}

class _TemplateEditorSheetState extends ConsumerState<TemplateEditorSheet> {
  late final _c = TextEditingController(text: () {
    final s = ref.read(settingsValueProvider);
    final t = widget.welcome ? s.welcomeTemplate : s.farewellTemplate;
    return t.trim().isEmpty ? (widget.welcome ? defaultWelcomeTemplate : defaultFarewellTemplate) : t;
  }());

  void _insert(String field) {
    final sel = _c.selection;
    final start = sel.isValid ? sel.start : _c.text.length;
    final end = sel.isValid ? sel.end : _c.text.length;
    _c.text = _c.text.replaceRange(start, end, field);
    _c.selection = TextSelection.collapsed(offset: start + field.length);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsValueProvider);
    return SheetScaffold(
      title: widget.welcome ? 'Hoş Geldin Metni' : 'Veda Metni',
      subtitle: 'Süslü parantezli alanlar paylaşırken otomatik doldurulur',
      icon: Icons.edit_note,
      iconColor: AppColors.green,
      children: [
        TextField(
          controller: _c,
          minLines: 6,
          maxLines: 14,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(labelText: 'Metin', alignLabelWithHint: true),
        ),
        const SizedBox(height: 8),
        const Text('Alan ekle (imlecin olduğu yere):', style: TextStyle(color: AppColors.muted, fontSize: 13)),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final e in templateFields.entries)
            ActionChip(label: Text('${e.key}  ${e.value}', style: const TextStyle(fontSize: 12)), onPressed: () => _insert(e.key)),
        ]),
        const SizedBox(height: 12),
        const Text('Önizleme', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: const Color(0xFFE3F2FD), borderRadius: BorderRadius.circular(14)),
          child: Text(fillTemplate(_c.text, s, 'Ayşe Yılmaz', 7)),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          icon: const Icon(Icons.save),
          label: const Text('Kaydet'),
          onPressed: () async {
            final repo = ref.read(repositoryProvider);
            final updated = widget.welcome ? s.copyWith(welcomeTemplate: _c.text) : s.copyWith(farewellTemplate: _c.text);
            final ok = await guarded(context, () => repo.saveSettings(updated), success: 'Metin kaydedildi');
            if (ok && context.mounted) Navigator.pop(context);
          },
        ),
        const SizedBox(height: 8),
        TextButton.icon(
          icon: const Icon(Icons.restore),
          label: const Text('Varsayılan metne dön'),
          onPressed: () => setState(() => _c.text = widget.welcome ? defaultWelcomeTemplate : defaultFarewellTemplate),
        ),
      ],
    );
  }
}

/// Acil durum: şablonlu, kırmızı temalı duyuru
Future<void> showEmergencySheet(BuildContext context) =>
    showAnnouncementSheet(context, templates: emergencyTemplates, title: 'Acil Durum Bildirimi');

/// Bekleyen görev ekleme
Future<void> addTaskDialog(BuildContext context, WidgetRef ref) async {
  final c = TextEditingController();
  final t = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Yeni görev'),
      content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(hintText: 'ör. Çatı oluğu temizlenecek')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Ekle')),
      ],
    ),
  );
  if (t == null || t.isEmpty || !context.mounted) return;
  final repo = ref.read(repositoryProvider);
  await guarded(context, () => repo.saveTask(TodoTask(id: repo.newId('tasks'), title: t, createdAt: DateTime.now())));
}
