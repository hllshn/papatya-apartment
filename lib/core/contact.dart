import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// Desteklenen ülkeler. Kayıt biçimi: Türkiye "05534922220" (eski kayıtlarla uyumlu),
/// diğerleri uluslararası "+4915123456789" / "+31612345678".
class PhoneCountry {
  const PhoneCountry(this.dial, this.flag, this.name, this.hint, this.groups, this.minLen, this.maxLen);
  final String dial; // ülke kodu, "+" olmadan
  final String flag;
  final String name;
  final String hint;
  final List<int> groups; // ekranda hane grupları
  final int minLen, maxLen; // ülke kodu ve baştaki 0 olmadan hane sayısı
}

const phoneTR = PhoneCountry('90', '🇹🇷', 'Türkiye', '5xx xxx xx xx', [3, 3, 2, 2], 10, 10);
const phoneDE = PhoneCountry('49', '🇩🇪', 'Almanya', '15x xxxxxxxx', [3, 8], 10, 11);
const phoneNL = PhoneCountry('31', '🇳🇱', 'Hollanda', '6 xxxx xxxx', [1, 4, 4], 9, 9);
const phoneCountries = [phoneTR, phoneDE, phoneNL];

/// Herhangi bir biçimdeki numarayı ülke + yerel hanelere ayırır (baştaki 0 atılır).
/// Ülke kodu yoksa Türkiye sayılır.
(PhoneCountry, String) splitPhone(String raw, {PhoneCountry fallback = phoneTR}) {
  final t = raw.trim();
  var d = t.replaceAll(RegExp(r'\D'), '');
  var intl = t.startsWith('+');
  if (d.startsWith('00')) {
    d = d.substring(2);
    intl = true;
  }
  var c = fallback;
  for (final k in phoneCountries) {
    if (d.startsWith(k.dial) && (intl || d.length > fallback.maxLen)) {
      c = k;
      d = d.substring(k.dial.length);
      break;
    }
  }
  d = d.replaceFirst(RegExp(r'^0+'), '');
  return (c, d);
}

/// Yerel haneleri ülkenin gruplarıyla biçimler: TR "553 492 22 20", DE "151 23456789", NL "6 1234 5678"
String formatLocal(PhoneCountry c, String digits) {
  var d = digits.replaceAll(RegExp(r'\D'), '');
  if (d.length > c.maxLen) d = d.substring(0, c.maxLen);
  final b = StringBuffer();
  var i = 0;
  for (var gi = 0; gi < c.groups.length; gi++) {
    if (i >= d.length) break;
    if (i > 0) b.write(' ');
    final end = gi == c.groups.length - 1 ? d.length : (i + c.groups[gi]).clamp(0, d.length);
    b.write(d.substring(i, end));
    i = end;
  }
  return b.toString();
}

/// Kayıt biçimi (boşsa "")
String storePhone(PhoneCountry c, String local) {
  final d = local.replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp(r'^0+'), '');
  if (d.isEmpty) return '';
  return c == phoneTR ? '0$d' : '+${c.dial}$d';
}

/// Uluslararası biçim (WhatsApp/arama için): "0532 111 22 33" → "905321112233", "+49151…" → "49151…"
String? normalizePhone(String raw) {
  final (c, d) = splitPhone(raw);
  return d.length >= 8 ? '${c.dial}$d' : null;
}

/// Ekranda gösterim: TR "0532 111 22 33", diğerleri "+49 151 23456789"
String displayPhone(String raw) {
  final (c, d) = splitPhone(raw);
  if (d.length < c.minLen || d.length > c.maxLen) return raw;
  return c == phoneTR ? '0${formatLocal(c, d)}' : '+${c.dial} ${formatLocal(c, d)}';
}

Future<void> _open(BuildContext context, Uri uri) async {
  var ok = false;
  try {
    ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    ok = false;
  }
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Uygulama açılamadı')));
  }
}

/// Belirli kişiye WhatsApp mesajı
Future<void> openWhatsApp(BuildContext context, String phone, {String text = ''}) async {
  final n = normalizePhone(phone);
  if (n == null) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Geçerli telefon numarası yok')));
    return;
  }
  await _open(context, Uri.parse('https://wa.me/$n${text.isEmpty ? '' : '?text=${Uri.encodeComponent(text)}'}'));
}

/// Bağlamdan bağımsız WhatsApp paylaşımı (ekrandaki satır kaybolsa da çalışır).
/// Açılamazsa false döner.
Future<bool> launchWhatsAppShare(String text) async {
  try {
    return await launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(text)}'), mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

/// Kişi/grup seçerek WhatsApp'ta paylaş (grup mesajları için)
Future<void> shareToWhatsApp(BuildContext context, String text) =>
    _open(context, Uri.parse('https://wa.me/?text=${Uri.encodeComponent(text)}'));

Future<void> callPhone(BuildContext context, String phone) async {
  final n = normalizePhone(phone);
  if (n == null) return;
  await _open(context, Uri(scheme: 'tel', path: '+$n'));
}

Future<void> shareText(String text, {String? subject}) => SharePlus.instance.share(ShareParams(text: text, subject: subject));

Future<void> copyText(BuildContext context, String text, {String message = 'Kopyalandı'}) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 2)));
  }
}
