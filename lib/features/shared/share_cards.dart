/// WhatsApp'ta paylaşılan görsel kartlar (aidat raporu, duyuru).
/// Kart 360 mantıksal piksel genişliğindedir, 3x çözünürlükte (1080 px) PNG olarak paylaşılır.
library;

import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/contact.dart';
import '../../core/dates.dart';
import '../../core/messages.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import 'widgets.dart';

const cardWidth = 360.0;

// ------------------------------------------------------------------ PNG + paylaşım

/// [RepaintBoundary] içindeki kartı PNG'ye çevirir.
Future<Uint8List> captureCard(GlobalKey key, {double pixelRatio = 3}) async {
  final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: pixelRatio);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

/// Kartı resim olarak paylaşır (WhatsApp seçilir); [caption] resmin altına metin olarak gider.
Future<void> shareCardImage(GlobalKey key, {required String fileName, String? caption}) async {
  final png = await captureCard(key);
  await SharePlus.instance.share(ShareParams(
    files: [XFile.fromData(png, mimeType: 'image/png', name: fileName)],
    fileNameOverrides: [fileName],
    text: caption,
  ));
}

// ------------------------------------------------------------------ ortak parçalar

class _CardShell extends StatelessWidget {
  const _CardShell({required this.header, required this.children, required this.footer});
  final Widget header;
  final List<Widget> children;
  final String footer;

  @override
  Widget build(BuildContext context) => MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.noScaling),
        child: DefaultTextStyle(
          style: const TextStyle(fontFamily: 'NotoSans', color: AppColors.text, fontSize: 12, height: 1.3),
          child: Container(
            width: cardWidth,
            decoration: const BoxDecoration(color: Color(0xFFF6F7FB)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              header,
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Row(children: [
                  const Icon(Icons.local_florist, size: 13, color: Color(0xFFF2B53A)),
                  const SizedBox(width: 5),
                  Expanded(child: Text(footer, style: const TextStyle(fontSize: 10, color: AppColors.muted))),
                ]),
              ),
            ]),
          ),
        ),
      );
}

/// Lacivert başlık: logo, apartman adı, başlık ve alt başlık
class _Header extends StatelessWidget {
  const _Header({required this.building, required this.title, required this.subtitle, this.accent});
  final String building, title, subtitle;
  final Color? accent;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [accent ?? AppColors.navy, Color.lerp(accent ?? AppColors.navy, Colors.black, 0.25)!],
          ),
        ),
        child: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.asset('assets/brand/app_logo.png', width: 48, height: 48),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(building.toUpperCase(),
                  style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1.4)),
              const SizedBox(height: 2),
              Text(title, style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w700, height: 1.15)),
              const SizedBox(height: 2),
              Text(subtitle, style: const TextStyle(color: Color(0xDDFFFFFF), fontSize: 11.5)),
            ]),
          ),
        ]),
      );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.color = Colors.white, this.padding = const EdgeInsets.all(12)});
  final Widget child;
  final Color color;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: padding,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: child,
      );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.icon, this.text, this.color);
  final IconData icon;
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Text(text, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: color)),
        ]),
      );
}

/// Banka bilgisi paneli
class _BankPanel extends StatelessWidget {
  const _BankPanel(this.s, this.note);
  final AppSettings s;
  final String note;
  @override
  Widget build(BuildContext context) => _Panel(
        color: AppColors.blueSoft,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.account_balance, size: 20, color: AppColors.blue),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.bankName, style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(s.accountName, style: const TextStyle(color: AppColors.muted, fontSize: 11)),
              const SizedBox(height: 4),
              Text(s.ibanGrouped, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, letterSpacing: 0.3)),
              const SizedBox(height: 2),
              Text(note, style: const TextStyle(color: AppColors.muted, fontSize: 10.5)),
            ]),
          ),
        ]),
      );
}

// ------------------------------------------------------------------ aidat raporu

class DuesReportCard extends StatelessWidget {
  const DuesReportCard(
      {super.key, required this.settings, required this.period, required this.rows, required this.date, this.otherDebts = const []});
  final AppSettings settings;
  final String period;
  final List<DuesCardRow> rows;
  final List<OtherDebtRow> otherDebts; // açık demirbaş / ek ödeme borçları
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final charged = rows.where((r) => r.hasCharge).toList();
    final paidThisMonth = charged.where((r) => r.isPaid).length;
    final waiting = charged.length - paidThisMonth;
    final clean = charged.where((r) => !r.hasDebt).toList();
    final debtors = rows.where((r) => r.hasDebt).toList();
    final total = charged.fold<int>(0, (a, r) => a + r.amount);
    final collected = charged.fold<int>(0, (a, r) => a + r.paid.clamp(0, r.amount));
    final anyInterest = debtors.any((r) => r.interest > 0) || otherDebts.any((o) => o.interest > 0);
    final ratio = total == 0 ? 0.0 : collected / total;

    return _CardShell(
      header: _Header(building: settings.buildingName, title: '${periodLabel(period)} Aidatı', subtitle: 'Aidat durum raporu'),
      footer: '${settings.buildingName} Yönetimi  ·  ${fmtDate(date)}',
      children: [
        // özet
        _Panel(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              _Stat('$paidThisMonth', 'Bu ay ödedi', AppColors.green),
              _Stat('$waiting', 'Bekleniyor', waiting == 0 ? AppColors.green : AppColors.red),
              _Stat('%${(ratio * 100).round()}', 'Toplandı', AppColors.navy),
            ]),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 9,
                backgroundColor: AppColors.redSoft,
                valueColor: const AlwaysStoppedAnimation(AppColors.green),
              ),
            ),
            const SizedBox(height: 6),
            Row(children: [
              Text(formatTL(collected), style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.green)),
              const Spacer(),
              Text('/ ${formatTL(total)}', style: const TextStyle(color: AppColors.muted)),
            ]),
          ]),
        ),
        // aidat borcu olanlar (bu ay + geçmiş aylar + gecikme faizi)
        if (debtors.isNotEmpty)
          _Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const _SectionTitle(Icons.schedule, 'Aidat borcu olanlar', AppColors.red),
              for (final r in debtors) _DebtorRow(r, period),
              _TotalLine(debtors.fold<int>(0, (a, r) => a + r.totalDue), AppColors.red,
                  interest: debtors.fold<int>(0, (a, r) => a + r.interest)),
            ]),
          )
        else
          const _Panel(
            color: AppColors.greenSoft,
            child: Row(children: [
              Icon(Icons.celebration, color: AppColors.green, size: 20),
              SizedBox(width: 10),
              Expanded(child: Text('Aidat borcu olan daire yok, teşekkürler!', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.green))),
            ]),
          ),
        // borcu olmayanlar
        if (clean.isNotEmpty)
          _Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const _SectionTitle(Icons.check_circle, 'Borcu olmayanlar', AppColors.green),
              Wrap(spacing: 6, runSpacing: 6, children: [for (final r in clean) _PaidChip(r)]),
            ]),
          ),
        // demirbaş / ek ödeme borçları
        if (otherDebts.isNotEmpty)
          _Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const _SectionTitle(Icons.handyman, 'Demirbaş / ek ödeme borçları', AppColors.orange),
              for (final o in otherDebts) _OtherDebtRow(o),
              _TotalLine(otherDebts.fold<int>(0, (a, o) => a + o.amount), AppColors.orange,
                  interest: otherDebts.fold<int>(0, (a, o) => a + o.interest)),
            ]),
          ),
        if (anyInterest)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
            child: Row(children: [
              const Icon(Icons.info_outline, size: 13, color: AppColors.muted),
              const SizedBox(width: 5),
              Expanded(child: Text(interestNote(settings), style: const TextStyle(fontSize: 10, color: AppColors.muted))),
            ]),
          ),
        if (debtors.isNotEmpty || otherDebts.isNotEmpty)
          _BankPanel(settings, otherDebts.isEmpty ? 'Açıklamaya daire numaranızı yazınız' : 'Açıklamaya daire no ve "aidat" ya da "demirbaş" yazınız'),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label, this.color);
  final String value, label;
  final Color color;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(children: [
          Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: color, height: 1.1)),
          Text(label, style: const TextStyle(fontSize: 10.5, color: AppColors.muted)),
        ]),
      );
}

class _UnitBadge extends StatelessWidget {
  const _UnitBadge(this.no, this.color, this.bg);
  final int no;
  final Color color, bg;
  @override
  Widget build(BuildContext context) => Container(
        width: 30,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(7)),
        child: Text('$no', style: TextStyle(fontWeight: FontWeight.w700, color: color, fontSize: 12)),
      );
}

class _DebtorRow extends StatelessWidget {
  const _DebtorRow(this.r, this.period);
  final DuesCardRow r;
  final String period;
  @override
  Widget build(BuildContext context) {
    final d = duesDetail(r, period, formatTL);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _UnitBadge(r.unitNo, AppColors.red, AppColors.redSoft),
        const SizedBox(width: 9),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r.name.isEmpty ? 'Daire ${r.unitNo}' : r.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600)),
            if (d.parts.isNotEmpty) Text(d.parts.join(' · '), style: const TextStyle(fontSize: 10, color: AppColors.muted)),
            if (d.interest != null)
              Text(d.interest!, style: const TextStyle(fontSize: 10, color: AppColors.red, fontWeight: FontWeight.w600)),
          ]),
        ),
        const SizedBox(width: 8),
        Text(formatTL(r.totalDue), style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.red)),
      ]),
    );
  }
}

/// Bölüm sonu toplamı (faiz varsa "faiz dahil")
class _TotalLine extends StatelessWidget {
  const _TotalLine(this.total, this.color, {this.interest = 0});
  final int total, interest;
  final Color color;
  @override
  Widget build(BuildContext context) => Column(children: [
        const SizedBox(height: 6),
        Container(height: 1, color: AppColors.border),
        const SizedBox(height: 6),
        Row(children: [
          Text(interest > 0 ? 'Toplam (${formatTL(interest)} faiz dahil)' : 'Toplam', style: const TextStyle(color: AppColors.muted)),
          const Spacer(),
          Text(formatTL(total), style: TextStyle(fontWeight: FontWeight.w700, color: color)),
        ]),
      ]);
}

class _OtherDebtRow extends StatelessWidget {
  const _OtherDebtRow(this.o);
  final OtherDebtRow o;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _UnitBadge(o.unitNo, AppColors.orange, AppColors.orangeSoft),
          const SizedBox(width: 9),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(o.name.isEmpty ? 'Daire ${o.unitNo}' : o.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              if (o.titles.isNotEmpty)
                Text(o.titles.join(' · '), maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10, color: AppColors.muted)),
              if (otherInterestDetail(o, formatTL) case final i?)
                Text(i, style: const TextStyle(fontSize: 10, color: AppColors.red, fontWeight: FontWeight.w600)),
            ]),
          ),
          const SizedBox(width: 8),
          Text(formatTL(o.amount), style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.orange)),
        ]),
      );
}

class _PaidChip extends StatelessWidget {
  const _PaidChip(this.r);
  final DuesCardRow r;
  @override
  Widget build(BuildContext context) => Container(
        width: (cardWidth - 28 - 24 - 2 - 6) / 2 - 0.5, // dış boşluk, panel iç boşluğu, kenarlık, ara
        padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
        decoration: BoxDecoration(color: AppColors.greenSoft, borderRadius: BorderRadius.circular(9)),
        child: Row(children: [
          _UnitBadge(r.unitNo, Colors.white, AppColors.green),
          const SizedBox(width: 7),
          Expanded(
            child: Text(r.name.isEmpty ? 'Daire ${r.unitNo}' : r.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF1E6B33))),
          ),
        ]),
      );
}

// ------------------------------------------------------------------ duyuru

/// Duyurunun türünü tahmin eder (ikon + renk): önce başlığa, bulamazsa metne bakar
(IconData, Color) announcementStyle(String title, String body) => _styleOf(title) ?? _styleOf(body) ?? (Icons.campaign, AppColors.navy);

(IconData, Color)? _styleOf(String text) {
  final t = text.toLowerCase();
  if (t.contains('acil') || t.contains('yangın') || t.contains('gaz') || t.contains('baskın')) return (Icons.warning_amber_rounded, AppColors.red);
  if (t.contains('toplantı')) return (Icons.groups, AppColors.navy);
  if (RegExp(r'\bsu\b').hasMatch(t)) return (Icons.water_drop, AppColors.blue);
  if (t.contains('elektrik')) return (Icons.bolt, AppColors.orange);
  if (t.contains('internet')) return (Icons.wifi, AppColors.teal);
  if (t.contains('asansör')) return (Icons.elevator, AppColors.purple);
  if (t.contains('temizlik')) return (Icons.cleaning_services, AppColors.teal);
  if (t.contains('aidat') || t.contains('ödeme')) return (Icons.payments, AppColors.green);
  return null;
}

class AnnouncementCard extends StatelessWidget {
  const AnnouncementCard({super.key, required this.settings, required this.title, required this.body, required this.date, this.heading});
  final AppSettings settings;
  final String title, body;
  final String? heading; // başlık şeridindeki yazı (varsayılan "Duyuru")
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = announcementStyle(title, body);
    final urgent = color == AppColors.red;
    return _CardShell(
      header: _Header(
        building: settings.buildingName,
        title: heading ?? (urgent ? 'Acil Duyuru' : 'Duyuru'),
        subtitle: fmtDate(date),
        accent: urgent ? const Color(0xFFC62828) : null,
      ),
      footer: settings.managerName.trim().isEmpty
          ? '${settings.buildingName} Yönetimi'
          : '${settings.managerName}  ·  ${settings.buildingName} Yönetimi',
      children: [
        _Panel(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(title.isEmpty ? 'Duyuru' : title,
                    style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, height: 1.2)),
              ),
            ]),
            const SizedBox(height: 12),
            Container(height: 1, color: AppColors.border),
            const SizedBox(height: 12),
            Text(_stripMarkup(body), style: const TextStyle(fontSize: 13.5, height: 1.5)),
          ]),
        ),
      ],
    );
  }
}

/// WhatsApp biçim işaretlerini (*kalın*, _italik_) ve baştaki emojiyi karttan temizler
String _stripMarkup(String s) => s
    .replaceAll(RegExp(r'[*_~]'), '')
    .replaceFirst(RegExp(r'^[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}\u{FE0F}\s]+', unicode: true), '')
    .trim();

// ------------------------------------------------------------------ paylaşım ekranı

/// Kart önizlemesi + "Görsel olarak paylaş" (ana) ve metin paylaşım seçenekleri
class CardShareSheet extends StatefulWidget {
  const CardShareSheet({super.key, required this.card, required this.text, required this.fileName, this.caption, this.title = 'Paylaş'});
  final Widget card;
  final String text; // metin olarak paylaşım için
  final String fileName;
  final String? caption; // resmin altına giden metin (ör. IBAN)
  final String title;

  @override
  State<CardShareSheet> createState() => _CardShareSheetState();
}

class _CardShareSheetState extends State<CardShareSheet> {
  final _key = GlobalKey();
  bool _busy = false;

  Future<void> _shareImage() async {
    setState(() => _busy = true);
    try {
      await shareCardImage(_key, fileName: widget.fileName, caption: widget.caption);
    } catch (_) {
      if (mounted) showSnack(context, 'Görsel paylaşılamadı, metin olarak paylaşabilirsiniz', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SheetScaffold(
        title: widget.title,
        subtitle: 'WhatsApp grubunda paylaşılacak kart',
        icon: Icons.image_outlined,
        iconColor: AppColors.whatsapp,
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: cardWidth),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 12, offset: Offset(0, 4))],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: FittedBox(child: RepaintBoundary(key: _key, child: widget.card)),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.whatsapp),
            icon: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.image),
            label: const Text('Görsel Olarak Paylaş'),
            onPressed: _busy ? null : _shareImage,
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.chat_outlined),
                label: const Text('Metin Olarak'),
                onPressed: () => shareToWhatsApp(context, widget.text),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(icon: const Icon(Icons.copy), label: const Text('Metni Kopyala'), onPressed: () => copyText(context, widget.text)),
            ),
          ]),
        ],
      );
}
