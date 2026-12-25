import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:kara_app/services/receipt_service.dart';
import 'package:kara_app/models/cash.dart';
import 'package:kara_app/models/order.dart';
import 'package:kara_app/models/transaction.dart';
import 'package:kara_app/services/finance_service.dart';
import 'package:kara_app/services/pdf_export_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Foto nota potret tetap dapat dibuka dan sesuai batas bucket', () {
    final original = image.Image(width: 1000, height: 1900);
    image.fill(original, color: image.ColorRgb8(255, 255, 255));
    for (var y = 50; y < 1800; y += 36) {
      image.drawString(
        original,
        'Kara Coffee  -  Belanja Rp 80.000',
        font: image.arial24,
        x: 40,
        y: y,
      );
    }
    final bytes = ReceiptService.compress(image.encodePng(original));
    expect(bytes.length, lessThanOrEqualTo(200000));
    final result = image.decodeJpg(bytes)!;
    expect(result.height, greaterThan(result.width));
    expect(result.width, greaterThanOrEqualTo(600));
  });
  test(
    'Saldo laporan mencakup transfer terkonfirmasi, biaya sekali dan penarikan per owner',
    () async {
      final day = DateTime(2026, 12, 24);
      CashTransfer transfer(String from, String to, int amount, {int fee = 0}) =>
          CashTransfer.fromJson({
            'id': '$from-$to',
            'kind': 'transfer',
            'actor': 'owner_a',
            'created_by': 'a',
            'source': from,
            'destination': to,
            'amount': amount,
            'fee': fee,
            'business_date': '2026-12-24',
            'created_at': '2026-12-24T08:00:00Z',
          });
      final stats = PeriodStats(
        from: day,
        to: day,
        orders: [
          for (final m in PaymentMethodType.values)
            Order(
              id: m.name,
              orderNumber: m.name,
              status: OrderStatus.completed,
              createdAt: day,
              businessDate: day,
              items: [],
              subtotal: m == PaymentMethodType.cash ? 500000 : 300000,
              total: m == PaymentMethodType.cash ? 500000 : 300000,
              paymentMethod: m,
            ),
        ],
        transactions: [
          for (final (type, value) in [
            (TransactionType.expense, 80000.0),
            (TransactionType.ownerWithdrawal, 100000.0),
            (TransactionType.expense, 2000.0),
          ])
            AppTransaction(
              id: '$value',
              type: type,
              description: type.label,
              amount: value,
              paymentMethod: PaymentMethodTx.cash,
              actor: 'owner_a',
              feeFor: value == 2000 ? 'business_cash-gopay' : null,
              category: value == 80000 ? 'Bahan Baku' : null,
              createdAt: day,
              updatedAt: day,
              businessDate: day,
              transactionDate: day,
            ),
        ],
        transfers: [
          transfer('cashier_cash', 'business_cash', 400000),
          transfer('business_cash', 'gopay', 150000, fee: 2000),
        ],
      );
      final report = FinancialReport(
        stats,
        {PaymentMethodTx.cash: 200000},
        pockets: {
          CashAccount.cashier: 220000,
          CashAccount.business: 148000,
          CashAccount.gopay: 450000,
        },
      );
      expect(stats.revenue, 800000);
      expect(report.total.expenses, 82000);
      expect(report.total.closing, 818000);
      expect(report.closing[PaymentMethodTx.qris], 450000);
      expect(report.closing[PaymentMethodTx.cash], 368000);
      expect(stats.withdrawalsByOwner, {'owner_a': 100000});
      expect(report.byDay.single.total.closing, 818000);
      expect(stats.weeks.single.flow.incoming, 800000);
      expect(stats.weeks.single.flow.outgoing, 182000);
      expect(stats.profit.operating, 2000);
      expect(stats.netProfit, 798000);
      expect(await PdfExportService.buildPdf(report), isNotEmpty);
    },
  );
}
