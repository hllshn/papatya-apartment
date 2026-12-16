import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/contact.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';

// ------------------------------------------------------------------ yardımcılar

void showSnack(BuildContext context, String msg, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg), backgroundColor: error ? AppColors.red : null));
}

/// Hata yakalayıp kullanıcıya gösterir. Başarılıysa true döner.
Future<bool> guarded(BuildContext context, Future<void> Function() action, {String? success}) async {
  try {
    await action();
    if (success != null && context.mounted) showSnack(context, success);
    return true;
  } catch (e) {
    if (context.mounted) showSnack(context, 'İşlem başarısız: ${e.toString().replaceFirst('Exception: ', '')}', error: true);
    return false;
  }
}

Future<bool> confirm(BuildContext context, String title, String message, {String ok = 'Sil', bool danger = true}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: AppColors.red, minimumSize: const Size(0, 40)) : FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: () => Navigator.pop(c, true),
          child: Text(ok),
        ),
      ],
    ),
  );
  return r ?? false;
}

Future<T?> showAppSheet<T>(BuildContext context, Widget child) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (c) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(c).viewInsets.bottom),
        child: child,
      ),
    );

// ------------------------------------------------------------------ yerleşim

/// Web/tablet'te içeriği okunabilir genişlikte ortalar.
class Constrained extends StatelessWidget {
  const Constrained({super.key, required this.child, this.maxWidth = 720});
  final Widget child;
  final double maxWidth;
  @override
  Widget build(BuildContext context) =>
      Align(alignment: Alignment.topCenter, child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth), child: child));
}

class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap, this.color, this.borderColor});
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) => Material(
        color: color ?? Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            padding: padding,
            decoration: borderColor == null
                ? null
                : BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: borderColor!, width: 1.2)),
            child: child,
          ),
        ),
      );
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action, this.onAction, this.icon, this.color});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
        child: Row(children: [
          if (icon != null) ...[Icon(icon, color: color ?? AppColors.text, size: 22), const SizedBox(width: 8)],
          Expanded(
            child: Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: color ?? AppColors.text)),
          ),
          if (action != null)
            TextButton.icon(
              onPressed: onAction,
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.arrow_forward, size: 18),
              label: Text(action!, style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
        ]),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.text, this.action});
  final IconData icon;
  final String text;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
        child: Column(children: [
          Icon(icon, size: 52, color: AppColors.grey),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted, fontSize: 15)),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ]),
      );
}

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.color = AppColors.navy, this.bg, this.icon, this.outlined = false});
  final String text;
  final Color color;
  final Color? bg;
  final IconData? icon;
  final bool outlined;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: bg ?? color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
          border: outlined ? Border.all(color: color.withValues(alpha: 0.5)) : null,
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 14, color: color), const SizedBox(width: 4)],
          Flexible(
            child: Text(text,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 13)),
          ),
        ]),
      );
}

class CircleIcon extends StatelessWidget {
  const CircleIcon(this.icon, {super.key, required this.color, this.size = 46});
  final IconData icon;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
        child: Icon(icon, color: color, size: size * 0.5),
      );
}

/// Panel'deki küçük istatistik kartı (ör. "Geciken Alacak 7.500 ₺")
class StatCard extends StatelessWidget {
  const StatCard({super.key, required this.icon, required this.label, required this.value, required this.color, this.highlight = false, this.onTap});
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final bool highlight;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => AppCard(
        onTap: onTap,
        color: highlight ? AppColors.redSoft : Colors.white,
        borderColor: highlight ? AppColors.red.withValues(alpha: 0.35) : null,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        child: Row(children: [
          CircleIcon(icon, color: color, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.text)),
              ),
            ]),
          ),
        ]),
      );
}

/// "‹ Ekim 2026 ›" ay seçici
class MonthNavigator extends StatelessWidget {
  const MonthNavigator({super.key, required this.month, required this.onChanged, this.subtitle, this.yearOnly = false});
  final DateTime month;
  final ValueChanged<DateTime> onChanged;
  final String? subtitle;
  final bool yearOnly;
  @override
  Widget build(BuildContext context) => Row(children: [
        IconButton(
          icon: const Icon(Icons.chevron_left, color: AppColors.navy),
          onPressed: () => onChanged(yearOnly ? DateTime(month.year - 1) : addMonths(month, -1)),
        ),
        Expanded(
          child: Column(children: [
            Text(yearOnly ? '${month.year}' : monthLabel(month),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.text)),
            if (subtitle != null) Text(subtitle!, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
          ]),
        ),
        IconButton(
          icon: const Icon(Icons.chevron_right, color: AppColors.navy),
          onPressed: () => onChanged(yearOnly ? DateTime(month.year + 1) : addMonths(month, 1)),
        ),
      ]);
}

/// Gelir/gider satırı (Kasa ve Panel)
class TxTile extends StatelessWidget {
  const TxTile({
    super.key,
    required this.title,
    this.subtitle,
    required this.amount,
    required this.date,
    this.badge,
    this.hasAttachment = false,
    this.onTap,
    this.onDelete,
  });
  final String title;
  final String? subtitle;
  final int amount; // pozitif gelir, negatif gider
  final DateTime date;
  final String? badge;
  final bool hasAttachment;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final income = amount >= 0;
    final color = income ? AppColors.green : AppColors.red;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
        child: Row(children: [
          CircleIcon(income ? Icons.arrow_downward : Icons.arrow_upward, color: color, size: 48),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              if (subtitle != null && subtitle!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted)),
                ),
              const SizedBox(height: 4),
              Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.calendar_today_outlined, size: 13, color: AppColors.grey),
                  const SizedBox(width: 4),
                  Text(fmtDate(date), style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                ]),
                if (badge != null) Pill(badge!, color: AppColors.navy),
                if (hasAttachment) const Icon(Icons.attach_file, size: 16, color: AppColors.blue),
              ]),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(formatTL(amount, showSign: true), style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 16)),
            if (onDelete != null)
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.delete_outline, color: AppColors.red),
                onPressed: onDelete,
              ),
          ]),
        ]),
      ),
    );
  }
}

/// IBAN kartı — tek dokunuşla kopyalama
class IbanCard extends ConsumerWidget {
  const IbanCard({super.key, this.compact = false, this.unitNo});
  final bool compact;
  final int? unitNo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsValueProvider);
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const CircleIcon(Icons.account_balance, color: AppColors.blue, size: 42),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Aidat Ödeme Hesabı', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              Text(s.bankName, style: const TextStyle(color: AppColors.muted)),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        if (!compact) ...[
          const Text('Alıcı', style: TextStyle(color: AppColors.muted, fontSize: 12)),
          SelectableText(s.accountName, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
        ],
        const Text('IBAN', style: TextStyle(color: AppColors.muted, fontSize: 12)),
        SelectableText(s.ibanGrouped, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, letterSpacing: 0.5)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              icon: const Icon(Icons.copy, size: 18),
              label: const Text('IBAN Kopyala'),
              onPressed: () => copyText(context, s.iban.replaceAll(' ', ''), message: 'IBAN kopyalandı'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
              icon: const Icon(Icons.person_outline, size: 18),
              label: const Text('Alıcı Adı'),
              onPressed: () => copyText(context, s.accountName, message: 'Alıcı adı kopyalandı'),
            ),
          ),
        ]),
        if (unitNo != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: InkWell(
              onTap: () => copyText(context, 'Daire $unitNo aidat', message: 'Açıklama kopyalandı'),
              child: Row(children: [
                const Icon(Icons.info_outline, size: 16, color: AppColors.muted),
                const SizedBox(width: 6),
                Expanded(child: Text('Açıklamaya "Daire $unitNo aidat" yazınız', style: const TextStyle(color: AppColors.muted, fontSize: 13))),
                const Icon(Icons.copy, size: 14, color: AppColors.muted),
              ]),
            ),
          ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ form alanları

/// Telefon alanının denetleyicisi: seçili ülke + yerel haneler. [phone] kayıt biçimini verir.
class PhoneController extends TextEditingController {
  PhoneController(String stored) {
    final (c, d) = splitPhone(stored);
    country = c;
    text = formatLocal(c, d);
  }
  late PhoneCountry country;

  /// Kayıt biçimi: TR "05534922220", DE "+4915123456789", NL "+31612345678" (boşsa "")
  String get phone => storePhone(country, text);

  void setCountry(PhoneCountry c) {
    country = c;
    text = formatLocal(c, text);
  }
}

/// Cep telefonu: ülke seçimi (🇹🇷 +90, 🇩🇪 +49, 🇳🇱 +31) + ülkeye göre biçimlenen numara.
/// "+49…" gibi ülke kodlu yapıştırılan numarada ülke kendiliğinden seçilir.
class PhoneField extends StatefulWidget {
  const PhoneField({super.key, required this.controller, this.label = 'Cep Telefonu', this.required = true, this.helperText});
  final PhoneController controller;
  final String label;
  final bool required;
  final String? helperText;

  @override
  State<PhoneField> createState() => _PhoneFieldState();
}

class _PhoneFieldState extends State<PhoneField> {
  PhoneController get c => widget.controller;

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: c,
        keyboardType: TextInputType.phone,
        inputFormatters: [_PhoneFormatter(c, () => setState(() {}))],
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: c.country.hint,
          helperText: widget.helperText,
          prefixIcon: DropdownButtonHideUnderline(
            child: DropdownButton<PhoneCountry>(
              value: c.country,
              padding: const EdgeInsets.only(left: 12, right: 4),
              borderRadius: BorderRadius.circular(12),
              selectedItemBuilder: (_) => [
                for (final k in phoneCountries)
                  Center(child: Text('${k.flag} +${k.dial}', style: const TextStyle(color: AppColors.text, fontWeight: FontWeight.w600))),
              ],
              items: [
                for (final k in phoneCountries) DropdownMenuItem(value: k, child: Text('${k.flag}  ${k.name}  +${k.dial}')),
              ],
              onChanged: (k) {
                if (k != null) setState(() => c.setCountry(k));
              },
            ),
          ),
        ),
        validator: (v) {
          final d = (v ?? '').replaceAll(RegExp(r'\D'), '');
          final k = c.country;
          if (d.isEmpty) return widget.required ? 'Telefon numarası girin' : null;
          if (d.length < k.minLen || d.length > k.maxLen) {
            final n = k.minLen == k.maxLen ? '${k.minLen}' : '${k.minLen}-${k.maxLen}';
            return '$n haneli numara girin (ör. ${k.hint})';
          }
          return null;
        },
      );
}

/// Sadece rakam, ülkenin hane sınırı ve grupları; baştaki 0 atılır, ülke kodlu girişte ülke değişir.
class _PhoneFormatter extends TextInputFormatter {
  _PhoneFormatter(this.c, this.onCountry);
  final PhoneController c;
  final VoidCallback onCountry;
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final (k, d) = splitPhone(newValue.text, fallback: c.country);
    if (k != c.country) {
      c.country = k;
      WidgetsBinding.instance.addPostFrameCallback((_) => onCountry());
    }
    final f = formatLocal(k, d);
    return TextEditingValue(text: f, selection: TextSelection.collapsed(offset: f.length));
  }
}

class MoneyField extends StatelessWidget {
  const MoneyField({super.key, required this.controller, this.label = 'Tutar (₺)', this.autofocus = false});
  final TextEditingController controller;
  final String label;
  final bool autofocus;
  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        autofocus: autofocus,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
        decoration: InputDecoration(labelText: label, suffixText: '₺', prefixIcon: const Icon(Icons.payments_outlined)),
        validator: (v) {
          final k = parseTL(v ?? '');
          if (k == null || k <= 0) return 'Geçerli bir tutar girin';
          return null;
        },
      );
}

class DateField extends StatelessWidget {
  const DateField({super.key, required this.value, required this.onChanged, this.label = 'Tarih'});
  final DateTime value;
  final ValueChanged<DateTime> onChanged;
  final String label;
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () async {
          final d = await showDatePicker(
            context: context,
            initialDate: value,
            firstDate: DateTime(2020),
            lastDate: DateTime(2100),
            locale: const Locale('tr', 'TR'),
          );
          if (d != null) onChanged(d);
        },
        child: InputDecorator(
          decoration: InputDecoration(labelText: label, prefixIcon: const Icon(Icons.event_outlined)),
          child: Text(fmtDate(value)),
        ),
      );
}

class SheetScaffold extends StatelessWidget {
  const SheetScaffold({super.key, required this.title, required this.children, this.subtitle, this.icon, this.iconColor});
  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color? iconColor;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Constrained(
        maxWidth: 640,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              if (icon != null) ...[CircleIcon(icon!, color: iconColor ?? AppColors.navy, size: 46), const SizedBox(width: 12)],
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  if (subtitle != null) Text(subtitle!, style: const TextStyle(color: AppColors.muted)),
                ]),
              ),
              IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
            ]),
            const SizedBox(height: 16),
            ...children,
          ]),
        ),
      );
}

/// Kayıtlı sakin adlarını daire bazında birleştirir: "Ayşe Demir, Can Yılmaz"
String residentNames(List<Resident> all, String unitId) =>
    all.where((r) => r.unitId == unitId && r.active).map((r) => r.name).join(', ');

Resident? primaryResident(List<Resident> all, String unitId) {
  final list = all.where((r) => r.unitId == unitId && r.active).toList()
    ..sort((a, b) => a.type == b.type ? 0 : (a.type == ResidentType.tenant ? -1 : 1));
  return list.isEmpty ? null : list.first; // kiracı varsa önce kiracı (oturan kişi)
}

/// Ödemenin hangi kaleme sayılacağı: Aidat / Demirbaş & Ek Ödeme
class TargetSelector extends StatelessWidget {
  const TargetSelector({super.key, required this.value, required this.onChanged, this.label = 'Ödeme ne için?'});
  final PaymentTarget value;
  final ValueChanged<PaymentTarget> onChanged;
  final String label;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
        const SizedBox(height: 4),
        Wrap(spacing: 6, children: [
          for (final t in PaymentTarget.values)
            ChoiceChip(
              label: Text(t.label),
              avatar: Icon(t == PaymentTarget.dues ? Icons.calendar_month_outlined : Icons.construction_outlined, size: 16),
              selected: value == t,
              onSelected: (_) => onChanged(t),
            ),
        ]),
      ]);
}
