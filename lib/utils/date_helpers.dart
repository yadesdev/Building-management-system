/// Date parsing and calculation helpers for lease agreements and rent payments.
class DateHelpers {
  /// Parse an ISO-8601 `YYYY-MM-DD` string into a local date-only [DateTime].
  static DateTime? parseDate(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    final parsed = DateTime.tryParse(trimmed);
    if (parsed == null) return null;
    return DateTime(parsed.year, parsed.month, parsed.day);
  }

  /// Format a [DateTime] as `YYYY-MM-DD`.
  static String formatDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Today as a date-only [DateTime] (midnight).
  static DateTime today([DateTime? override]) {
    final now = override ?? DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  /// Add [months] calendar months to [date], clamping to the last day of the target month.
  static DateTime addMonths(DateTime date, int months) {
    final totalMonths = (date.year * 12 + (date.month - 1)) + months;
    final targetYear = totalMonths ~/ 12;
    final targetMonth = (totalMonths % 12) + 1;
    final daysInTargetMonth = DateTime(targetYear, targetMonth + 1, 0).day;
    final targetDay =
        date.day <= daysInTargetMonth ? date.day : daysInTargetMonth;
    return DateTime(targetYear, targetMonth, targetDay);
  }
}
