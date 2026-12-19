import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kara_app/helpers/date_helper.dart';
import 'package:kara_app/models/cashier_daily_summary.dart';
import 'package:kara_app/models/daily_cash_record.dart';
import 'package:kara_app/models/order.dart';
import 'package:kara_app/models/transaction.dart';
import 'package:kara_app/services/business_query.dart';
import 'package:kara_app/services/finance_service.dart';
import 'package:kara_app/services/pdf_export_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final day = DateTime(2026, 12, 7);
  final month = DateTime(2026, 12);
  final end = DateTime(2026, 12, 31);
  const menu = [
    'Gula Aren Coffee',
    'Butterscotch Salted Latte',
    'Kopi Susu Pandan',
    'Es Kopi Hitam',
    'Caramel Macchiato',
    'Matcha Latte',
    'Kara Chocolate',
    'Mie Kara Spesial',
    'Kopi Susu Oat dengan Krim Vanilla dan Double Espresso',
  ];

  Order order(int i, DateTime date, {int qty = 1, int product = 0}) {
    final price = 20000.0 * qty;
    final cost = product == 1 ? 4000.0 : 8000.0;
    return Order(
      id: '$i',
      orderNumber: '#$i',
      customerName: ['Fauzan', 'Ricky', 'Dafa'][i % 3],
      status: OrderStatus.completed,
      createdAt: businessDayStart(date).add(Duration(hours: 4, minutes: i * 3 % 720)),
      businessDate: date,
      subtotal: price,
      total: price,
      paymentMethod: i % 3 == 0 ? PaymentMethodType.cash : PaymentMethodType.qris,
      items: [
        OrderItem(
          productId: '$product',
          productName: menu[product],
          quantity: qty,
          unitPrice: 20000,
          unitCost: cost,
          subtotal: price,
          costTotal: cost * qty,
        ),
      ],
    );
  }

  AppTransaction expense(String description, double amount) => AppTransaction(
    id: description,
    type: TransactionType.expense,
    amount: amount,
    description: description,
    paymentMethod: PaymentMethodTx.cash,
    transactionDate: day,
    businessDate: day,
    createdAt: day,
    updatedAt: day,
  );

  DailyCashRecord closing(DateTime date, {double difference = 0, double cash = 20000}) =>
      DailyCashRecord(
        id: dateKey(date),
        businessDate: date,
        openingCash: 100000,
        closingCashExpected: 100000 + cash,
        closingCashActual: 100000 + cash + difference,
        floatCash: 100000,
        cashDeposited: cash + difference,
        cashVariance: difference,
        isFinalized: true,
        createdAt: date,
        updatedAt: date,
      );

  CashierDailySummary drawer(PeriodStats stats, {bool closed = false}) =>
      CashierDailySummary.fromJson({
        'business_date': dateKey(day),
        'is_today': false,
        'is_finalized': closed,
        'previous_unclosed': false,
        'completed_count': stats.orderCount,
        'processing_count': 0,
        'cancelled_count': 0,
        'cash_sales': stats.sales(PaymentMethodType.cash),
        'qris_sales': stats.sales(PaymentMethodType.qris),
        'opening_cash': 100000,
        'expected_cash': 100000 + stats.sales(PaymentMethodType.cash),
        'products': [],
      });

  Future<int> render(
    String name,
    FinancialReport report,
    List<DailyCashRecord> records, {
    CashierDailySummary? summary,
  }) async {
    final bytes = await PdfExportService.buildPdf(report, records, drawer: summary);
    final contents = latin1.decode(bytes);
    expect(contents, startsWith('%PDF-'));
    expect(contents.trimRight(), endsWith('%%EOF'));
    if (const bool.fromEnvironment('KARA_PDF_PREVIEW')) {
      final file = File('build/reports/$name.pdf');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes);
    }
    return RegExp(r'/Type\s*/Page\b').allMatches(contents).length;
  }

  test('Harian mengikuti simulasi, kas laci tidak dikurangi belanja owner', () async {
    final stats = PeriodStats(
      from: day,
      to: day,
      orders: [order(2, day, product: 1), order(1, day, qty: 2), order(0, day)],
      transactions: [expense('Pembelian susu', 30000), expense('Parkir', 5000)],
    );
    final report = FinancialReport(stats, {});
    final summary = drawer(stats, closed: true);
    expect(stats.grossProfit, 52000);
    expect(report.total.change, 45000);
    expect(summary.expectedCash, 120000);
    expect(await render('Simulasi_Harian', report, [closing(day)], summary: summary), 2);
  });

  test('Bulanan menghitung hari unik, selisih dua arah dan hari tanpa tutup kas', () async {
    final stats = PeriodStats(
      from: month,
      to: end,
      orders: [
        for (var i = 0; i < 480; i++)
          order(i, DateTime(2026, 12, i % 31 + 1), product: i % menu.length, qty: i % 3 + 1),
      ],
      transactions: [
        expense('Bahan baku', 3400000),
        expense('Bahan baku', 3400000),
        expense('Sewa tempat', 1500000),
        expense('Listrik', 500000),
        expense('Gas', 300000),
      ],
    );
    final records = [
      for (final d in stats.byDay.where((d) => d.from != end))
        closing(
          d.from,
          cash: d.sales(PaymentMethodType.cash),
          difference: d.from.day == 12
              ? -10000
              : d.from.day == 16
              ? 5000
              : 0,
        ),
    ];
    final cash = CashClosingSummary(stats, records);
    expect(cash.activeDays, hasLength(31));
    expect(cash.unclosedDays, {end});
    expect(cash.variance, -5000);
    expect(cash.discrepancies, hasLength(2));
    expect(stats.averageOrder, 40000);
    expect(stats.countFor(PaymentMethodType.cash), 160);
    final report = FinancialReport(stats, {PaymentMethodTx.cash: 7000000});
    expect(await render('Simulasi_Bulanan', report, records), inInclusiveRange(2, 3));
  });

  test('Harian ramai dapat berlanjut di banyak halaman sebelum tutup kas', () async {
    final stats = PeriodStats(
      from: day,
      to: day,
      orders: [for (var i = 0; i < 150; i++) order(i, day, product: i % menu.length)],
      transactions: [expense('Belanja ' * 300, 50000)],
    );
    expect(
      await render('Harian_Ramai', FinancialReport(stats, {}), [], summary: drawer(stats)),
      greaterThan(4),
    );
  });

  test('Bulan kosong tanpa tutup kas membawa saldo sebelumnya', () async {
    final stats = PeriodStats(from: month, to: end, orders: [], transactions: []);
    final report = FinancialReport(stats, {PaymentMethodTx.bank: -45000});
    expect(CashClosingSummary(stats, []).deposits, isNull);
    expect(stats.averageOrder, isNull);
    expect(await render('Bulanan_Kosong', report, []), 2);
  });
}
