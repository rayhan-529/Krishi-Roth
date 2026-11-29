/// Numbers, money and dates in the chosen language (mirrors frontend/src/utils/format.js).
/// Bengali uses Bengali digits (১২৩) and Bangladeshi grouping (১,২৩,৪৫৬).
/// All dates/times from the API are Bangladesh time (UTC+06:00).
library;

const _bnDigits = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];

double? toNum(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  if (value is bool) return value ? 1 : 0;
  return double.tryParse(value.toString());
}

int toInt(dynamic value) => toNum(value)?.round() ?? 0;

bool toBool(dynamic value) => value == true || value == 1 || value == '1' || value == 'true';

String digits(String text, String lang) {
  if (lang == 'en') return text;
  final buffer = StringBuffer();
  for (final unit in text.codeUnits) {
    buffer.write(unit >= 48 && unit <= 57 ? _bnDigits[unit - 48] : String.fromCharCode(unit));
  }
  return buffer.toString();
}

/// 1234567.5 -> "12,34,567.5" (South Asian grouping), in Bengali digits for bn.
String fmtNum(dynamic value, String lang, {int maxFraction = 2}) {
  final n = toNum(value);
  if (n == null || n.isNaN) return '—';
  final negative = n < 0;
  final fixed = n.abs().toStringAsFixed(maxFraction);
  var intPart = fixed;
  var frac = '';
  if (fixed.contains('.')) {
    final parts = fixed.split('.');
    intPart = parts[0];
    frac = parts[1].replaceAll(RegExp(r'0+$'), '');
  }
  String grouped;
  if (intPart.length <= 3) {
    grouped = intPart;
  } else {
    final last3 = intPart.substring(intPart.length - 3);
    var rest = intPart.substring(0, intPart.length - 3);
    final groups = <String>[];
    while (rest.length > 2) {
      groups.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) groups.insert(0, rest);
    grouped = '${groups.join(',')},$last3';
  }
  return digits('${negative ? '-' : ''}$grouped${frac.isEmpty ? '' : '.$frac'}', lang);
}

String money(dynamic value, String lang) {
  if (value == null || value == '') return '—';
  return '৳ ${fmtNum(value, lang)}';
}

/// Parses "YYYY-MM-DD", "YYYY-MM-DD HH:MM:SS" (Bangladesh time) or an ISO string.
DateTime? parseDate(dynamic value) {
  if (value == null || value == '') return null;
  if (value is DateTime) return value;
  final text = value.toString();
  if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text)) return DateTime.tryParse('${text}T00:00:00+06:00');
  if (RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}').hasMatch(text)) return DateTime.tryParse('${text.replaceFirst(' ', 'T')}+06:00');
  return DateTime.tryParse(text);
}

/// The instant as Bangladesh wall-clock time.
DateTime _bd(DateTime d) => d.toUtc().add(const Duration(hours: 6));

const _monthsBn = ['জানু', 'ফেব্রু', 'মার্চ', 'এপ্রিল', 'মে', 'জুন', 'জুলাই', 'আগস্ট', 'সেপ্টে', 'অক্টো', 'নভে', 'ডিসে'];
const _monthsEn = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String monthName(int month, String lang) => (lang == 'en' ? _monthsEn : _monthsBn)[month - 1];

String date(dynamic value, String lang) {
  final p = parseDate(value);
  if (p == null) return '—';
  final d = _bd(p);
  return digits('${d.day} ${monthName(d.month, lang)} ${d.year}', lang);
}

String dateTime(dynamic value, String lang) {
  final p = parseDate(value);
  if (p == null) return '—';
  final d = _bd(p);
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  final ampm = d.hour < 12 ? (lang == 'en' ? 'am' : 'AM') : (lang == 'en' ? 'pm' : 'PM');
  return digits('${d.day} ${monthName(d.month, lang)} ${d.year}, $h:$m $ampm', lang);
}

/// "5 minutes ago" style text.
String timeAgo(dynamic value, String lang) {
  final d = parseDate(value);
  if (d == null) return '';
  final seconds = DateTime.now().difference(d).inSeconds;
  final en = lang == 'en';
  String fmt(int n, String bn, String enUnit) => en ? '$n $enUnit${n == 1 ? '' : 's'} ago' : '${digits('$n', lang)} $bn আগে';
  if (seconds < 60) return en ? 'just now' : 'এইমাত্র';
  final minutes = seconds ~/ 60;
  if (minutes < 60) return fmt(minutes, 'মিনিট', 'minute');
  final hours = minutes ~/ 60;
  if (hours < 24) return fmt(hours, 'ঘণ্টা', 'hour');
  final days = hours ~/ 24;
  if (days < 30) return fmt(days, 'দিন', 'day');
  final months = days ~/ 30;
  if (months < 12) return fmt(months, 'মাস', 'month');
  return fmt(months ~/ 12, 'বছর', 'year');
}

String ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Today's date in Bangladesh as YYYY-MM-DD.
String todayBD([int offsetDays = 0]) => ymd(DateTime.now().toUtc().add(Duration(hours: 6, days: offsetDays)));

/// "2026-06" -> "জুন" / "Jun".
String monthLabel(dynamic month, String lang) {
  final parts = (month?.toString() ?? '').split('-');
  if (parts.length < 2) return month?.toString() ?? '';
  final m = int.tryParse(parts[1]);
  return m == null ? month.toString() : monthName(m, lang);
}

/// Picks the Bengali or English column: pick(row, 'crop', lang) -> row['crop_bn'] / row['crop_en'].
String pick(Map<String, dynamic>? row, String prefix, String lang) {
  if (row == null) return '';
  String? s(dynamic v) => (v == null || v.toString().isEmpty) ? null : v.toString();
  final bn = s(row['${prefix}_bn']);
  final en = s(row['${prefix}_en']);
  return (lang == 'en' ? en : bn) ?? bn ?? en ?? '';
}
