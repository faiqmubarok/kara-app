import 'package:flutter/foundation.dart';

/// Semua kalkulasi tanggal bisnis KARA COFFEE memakai zona waktu Asia/Jakarta
/// (UTC+7, WIB). Timestamp disimpan di DB sebagai UTC, dikonversi di sini.
///
/// Cut-off rule: transaksi yang terjadi sebelum jam 06:00 WIB dianggap
/// masuk hari operasional sebelumnya (karena kafe tutup malam dan
/// kasir mungkin masih melayani hingga lewat tengah malam).

const int _wibOffsetHours = 7;
const int _businessDayCutoffHour = 6; // 06:00 WIB

/// Konversi [timestamp] (UTC atau lokal) ke tanggal bisnis WIB.
///
/// - Jam 00:00–05:59 WIB → tanggal kemarin
/// - Jam 06:00–23:59 WIB → tanggal hari ini
DateTime getBusinessDate(DateTime timestamp) {
  final wib = _toWib(timestamp);
  if (wib.hour < _businessDayCutoffHour) {
    // Kurangi 1 hari — gunakan DateTime agar bulan/tahun di-handle otomatis
    return DateTime(wib.year, wib.month, wib.day - 1);
  }
  return DateTime(wib.year, wib.month, wib.day);
}

/// Kembalikan [DateTime] awal hari bisnis dalam WIB (jam 06:00 WIB, as UTC).
/// Berguna untuk query Supabase: `gte('created_at', businessDayStart(...))`.
DateTime businessDayStart(DateTime businessDate) {
  // businessDate adalah tanggal lokal (pure date, tanpa waktu)
  return DateTime.utc(
    businessDate.year,
    businessDate.month,
    businessDate.day,
    _businessDayCutoffHour - _wibOffsetHours, // 06:00 WIB = 23:00 UTC hari-1
  );
}

/// Kembalikan [DateTime] akhir hari bisnis dalam WIB (06:00 WIB hari berikutnya, as UTC).
/// Berguna untuk query Supabase: `lt('created_at', businessDayEnd(...))`.
DateTime businessDayEnd(DateTime businessDate) {
  return businessDayStart(
    DateTime(businessDate.year, businessDate.month, businessDate.day + 1),
  );
}

/// Konversi UTC ke WIB. Kalau timestamp sudah lokal (isUtc == false),
/// kita anggap device di WIB — langsung kembalikan.
DateTime _toWib(DateTime timestamp) {
  if (timestamp.isUtc) {
    return timestamp.add(const Duration(hours: _wibOffsetHours));
  }
  // Supabase kadang return sebagai local; asumsikan WIB di lingkungan prod
  return timestamp;
}

/// Format tanggal bisnis ke string Indonesia: "15 Januari 2025"
String formatBusinessDate(DateTime businessDate) {
  return '${businessDate.day} ${_monthName(businessDate.month)} ${businessDate.year}';
}

/// Format tanggal bisnis pendek: "15 Jan 2025"
String formatBusinessDateShort(DateTime businessDate) {
  return '${businessDate.day} ${_monthNameShort(businessDate.month)} ${businessDate.year}';
}

/// Format waktu dari timestamp UTC/lokal ke WIB: "14:30"
String formatTimeWib(DateTime timestamp) {
  final wib = _toWib(timestamp);
  final h = wib.hour.toString().padLeft(2, '0');
  final m = wib.minute.toString().padLeft(2, '0');
  return '$h:$m';
}

/// Format tanggal + waktu WIB: "15 Jan 2025, 14:30"
String formatDateTimeWib(DateTime timestamp) {
  final wib = _toWib(timestamp);
  final date = formatBusinessDateShort(wib);
  final h = wib.hour.toString().padLeft(2, '0');
  final m = wib.minute.toString().padLeft(2, '0');
  return '$date, $h:$m';
}

/// Kembalikan business date untuk "hari ini" berdasarkan waktu sekarang.
DateTime todayBusinessDate() => getBusinessDate(DateTime.now().toUtc());

/// Daftar (year, month) unik dari list business dates, terbaru dulu.
/// Berguna untuk membangun dropdown pilih bulan.
List<(int year, int month)> uniqueMonthsFromDates(List<DateTime> dates) {
  final seen = <String>{};
  final result = <(int, int)>[];
  for (final d in dates) {
    final key = '${d.year}-${d.month}';
    if (seen.add(key)) result.add((d.year, d.month));
  }
  return result;
}

/// Label bulan Indonesia: "Januari 2025"
String monthLabel(int year, int month) =>
    '${_monthName(month)} $year';

String _monthName(int m) => const [
      '',
      'Januari', 'Februari', 'Maret', 'April',
      'Mei', 'Juni', 'Juli', 'Agustus',
      'September', 'Oktober', 'November', 'Desember',
    ][m];

String _monthNameShort(int m) => const [
      '',
      'Jan', 'Feb', 'Mar', 'Apr',
      'Mei', 'Jun', 'Jul', 'Agu',
      'Sep', 'Okt', 'Nov', 'Des',
    ][m];

// ---------------------------------------------------------------------------
// Unit tests (dijalankan saat debug build via assert)
// ---------------------------------------------------------------------------

void assertDateHelperCorrectness() {
  if (!kDebugMode) return;

  // 02:00 WIB (UTC+7) = 2025-01-16 02:00 WIB → business date = 2025-01-15
  final midnight = DateTime.utc(2025, 1, 15, 19, 0); // 02:00 WIB next day
  assert(
    getBusinessDate(midnight) == DateTime(2025, 1, 15),
    'TC-1 FAIL: transaksi 02:00 WIB harus masuk hari kemarin',
  );

  // 05:59 WIB → business date = hari kemarin
  final almostCutoff = DateTime.utc(2025, 1, 15, 22, 59); // 05:59 WIB
  assert(
    getBusinessDate(almostCutoff) == DateTime(2025, 1, 15),
    'TC-2 FAIL: 05:59 WIB harus masuk hari kemarin',
  );

  // 06:00 WIB → business date = hari ini
  final cutoff = DateTime.utc(2025, 1, 15, 23, 0); // 06:00 WIB
  assert(
    getBusinessDate(cutoff) == DateTime(2025, 1, 16),
    'TC-3 FAIL: 06:00 WIB harus masuk hari ini',
  );

  // 23:59 WIB → business date = hari ini
  final endOfDay = DateTime.utc(2025, 1, 16, 16, 59); // 23:59 WIB
  assert(
    getBusinessDate(endOfDay) == DateTime(2025, 1, 16),
    'TC-4 FAIL: 23:59 WIB harus masuk hari ini',
  );
}
