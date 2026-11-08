import 'package:intl/intl.dart';

const trMonths = [
  'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran',
  'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık',
];
const trMonthsShort = ['O', 'Ş', 'M', 'N', 'M', 'H', 'T', 'A', 'E', 'E', 'K', 'A'];

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// İki tarih arasındaki tam gün farkı (saat/yaz saati etkilenmez).
int daysBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// "2026-10" biçiminde dönem anahtarı
String periodKey(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';

DateTime periodStart(String key) {
  final p = key.split('-');
  return DateTime(int.parse(p[0]), int.parse(p[1]));
}

String periodLabel(String key) {
  final d = periodStart(key);
  return '${trMonths[d.month - 1]} ${d.year}';
}

String monthLabel(DateTime d) => '${trMonths[d.month - 1]} ${d.year}';

String fmtDate(DateTime d) => DateFormat('d MMM yyyy', 'tr_TR').format(d);
String fmtDateShort(DateTime d) => DateFormat('dd.MM.yyyy', 'tr_TR').format(d);
String fmtDateTime(DateTime d) => DateFormat('d MMM yyyy HH:mm', 'tr_TR').format(d);

DateTime addMonths(DateTime d, int n) => DateTime(d.year, d.month + n);

bool sameMonth(DateTime a, DateTime b) => a.year == b.year && a.month == b.month;
