import '../../models/cash.dart';
import '../../models/transaction.dart';
import 'report_data.dart';

class DailyProduct {
  final String name;
  final double? unitPrice;
  int quantity = 0;
  double extras = 0, discount = 0, revenue = 0;

  DailyProduct(this.name, this.unitPrice);
}

/// Rekap berdasarkan snapshot penjualan dan mutasi pada tanggal bisnis laporan.
class DailyReportData extends ReportData {
  final products = <DailyProduct>[];
  final withdrawals = <(String, CashAccount), double>{};
  AppTransaction? largestExpense;

  DailyReportData(super.report) {
    _sales();
    for (final tx in expenses) {
      if (largestExpense == null || tx.amount > largestExpense!.amount) largestExpense = tx;
    }
    for (final tx in stats.activeTransactions.reversed) {
      if (tx.type != TransactionType.ownerWithdrawal) continue;
      final key = (tx.creator, CashAccount.forTransaction(tx));
      withdrawals[key] = (withdrawals[key] ?? 0) + tx.amount;
    }
  }

  void _sales() {
    for (final order in stats.completedOrders) {
      if (order.items.isEmpty) {
        products.add(
          DailyProduct('Produk tidak tercatat', null)
            ..discount = order.discountAmount
            ..revenue = order.total,
        );
      }
    }

    // Harga varian disimpan per unit, sedangkan add-on berlaku untuk satu baris.
    final groups = <(String, String, double), DailyProduct>{};
    for (final sale in stats.soldItems) {
      final item = sale.item;
      final variant = item.variantSummary ?? item.addonSummary;
      final name = [
        item.productName,
        if (variant != null && variant.isNotEmpty) variant,
      ].join(' · ');
      final row = groups.putIfAbsent((
        item.productId,
        name,
        item.unitPrice,
      ), () => DailyProduct(name, item.unitPrice));
      row.quantity += item.quantity;
      row.extras += item.subtotal - item.unitPrice * item.quantity;
      row.discount += item.subtotal - sale.omzet;
      row.revenue += sale.omzet;
    }
    products.addAll(groups.values);
  }
}
