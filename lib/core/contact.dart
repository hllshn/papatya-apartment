import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// Türkiye numarasını uluslararası biçime çevirir: "0532 111 22 33" → "905321112233"
String? normalizeTrPhone(String raw) {
  var d = raw.replaceAll(RegExp(r'\D'), '');
  if (d.isEmpty) return null;
  if (d.startsWith('00')) d = d.substring(2);
  if (d.startsWith('0')) d = '90${d.substring(1)}';
  if (d.length == 10 && d.startsWith('5')) d = '90$d';
  return d.length >= 11 ? d : null;
}

/// Ekranda gösterim: "0532 111 22 33"
String displayPhone(String raw) {
  final n = normalizeTrPhone(raw);
  if (n == null || !n.startsWith('90') || n.length != 12) return raw;
  final l = n.substring(2);
  return '0${l.substring(0, 3)} ${l.substring(3, 6)} ${l.substring(6, 8)} ${l.substring(8)}';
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
  final n = normalizeTrPhone(phone);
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
  final n = normalizeTrPhone(phone);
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
