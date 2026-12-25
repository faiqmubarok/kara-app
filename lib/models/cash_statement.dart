import 'cash.dart';
import 'cash_movement.dart';
import 'transaction.dart';

class MonthlyMovements {
  final Map<CashAccount, double> balances, opening;
  final List<CashMovement> history;

  MonthlyMovements.fromJson(Map<String, dynamic> data)
    : balances = CashAccount.balances(data['balances']),
      opening = CashAccount.balances(data['opening']),
      history = [for (final row in data['history']) CashMovement.fromJson(row)];

  // Membuka / menutup satu hari tidak perlu menghitung ulang seluruh bulan.
  final _statements = <CashAccount?, CashStatement>{};
  CashStatement statement(CashAccount? filter) =>
      _statements.putIfAbsent(filter, () => CashStatement(this, filter));
}

/// Saldo saat ini tetap mengikuti hari ini, rekap mengikuti bulan dan kantong.
class CashStatement {
  final double balance, opening;
  late final List<CashDay> days;
  double incoming = 0, outgoing = 0;

  CashStatement(MonthlyMovements data, CashAccount? filter)
    : balance = _total(data.balances, filter),
      opening = _total(data.opening, filter) {
    final groups = <DateTime, List<CashMovement>>{};
    for (final movement in data.history) {
      if (filter != null && movement.account != filter && movement.destination != filter) continue;
      (groups[movement.businessDate] ??= []).add(movement);
    }
    // Hitung dari awal bulan, tampilkan tanggal terbaru di atas.
    final dates = groups.keys.toList()..sort();
    final chronological = <CashDay>[];
    for (final date in dates) {
      final day = CashDay._(date, closing, groups[date]!, filter);
      incoming += day.incoming;
      outgoing += day.outgoing;
      chronological.add(day);
    }
    days = chronological.reversed.toList();
  }

  static double _total(Map<CashAccount, double> values, CashAccount? filter) =>
      filter == null ? values.values.fold(0.0, (sum, v) => sum + v) : values[filter]!;

  double get closing => opening + incoming - outgoing;
}

class CashDay {
  final DateTime date;
  final double opening;
  final sales = <PaymentMethodTx, ({int count, double total})>{};
  final details = <CashMovement>[];
  double incoming = 0, outgoing = 0;

  CashDay._(this.date, this.opening, List<CashMovement> movements, CashAccount? filter) {
    for (final movement in movements) {
      final amount = movement.effect(filter);
      if (amount > 0) {
        incoming += amount;
      } else {
        outgoing -= amount;
      }
      if (movement.isSale) {
        final method = movement.account.method;
        final previous = sales[method] ?? (count: 0, total: 0.0);
        sales[method] = (count: previous.count + 1, total: previous.total + amount);
      } else {
        details.add(movement);
      }
    }
  }

  double get change => incoming - outgoing;
  double get closing => opening + change;
}
