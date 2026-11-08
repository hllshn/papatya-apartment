/// Para tutarları uygulama genelinde **kuruş (int)** olarak tutulur.
/// Böylece kayan nokta yuvarlama hataları oluşmaz.
library;

import 'package:intl/intl.dart';

final _intFmt = NumberFormat.decimalPattern('tr_TR');
final _decFmt = NumberFormat('#,##0.00', 'tr_TR');

/// 350000 -> "3.500 ₺", 350050 -> "3.500,50 ₺"
String formatTL(int kurus, {bool showSign = false, bool symbol = true}) {
  final negative = kurus < 0;
  final abs = kurus.abs();
  final body = abs % 100 == 0 ? _intFmt.format(abs ~/ 100) : _decFmt.format(abs / 100);
  final sign = negative ? '-' : (showSign && kurus > 0 ? '+' : '');
  return symbol ? '$sign$body ₺' : '$sign$body';
}

/// WhatsApp / rapor metinlerinde kullanılan biçim: "3.500 TL"
String formatTLText(int kurus) => '${formatTL(kurus, symbol: false)} TL';

/// Kullanıcı girişini kuruşa çevirir.
/// Kabul edilen biçimler: "3500", "3.500", "3.500,50", "3500,5", "3500.50"
int? parseTL(String input) {
  var s = input.trim().replaceAll(' ', '').replaceAll('₺', '').replaceAll(RegExp(r'TL$', caseSensitive: false), '');
  if (s.isEmpty) return null;
  if (s.contains(',')) {
    s = s.replaceAll('.', '').replaceAll(',', '.');
  } else if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(s)) {
    s = s.replaceAll('.', '');
  }
  final v = double.tryParse(s);
  if (v == null || v.isNaN || v.isInfinite) return null;
  return (v * 100).round();
}
