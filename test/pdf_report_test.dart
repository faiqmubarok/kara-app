import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kara_app/helpers/date_helper.dart';
import 'package:kara_app/models/cash.dart';
import 'package:kara_app/models/cashier_daily_summary.dart';
import 'package:kara_app/models/order.dart';
import 'package:kara_app/models/transaction.dart';
import 'package:kara_app/services/business_query.dart';
import 'package:kara_app/services/finance_service.dart';
import 'package:kara_app/services/pdf_export_service.dart';
import 'package:kara_app/services/reports/daily_report_data.dart';
import 'package:kara_app/services/reports/monthly_report_data.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final day = DateTime(2026, 12, 24);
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

  Order order(int i, DateTime date, {int qty = 1, int product = 0, double discount = 0}) {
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
      discountAmount: discount,
      promoName: discount > 0 ? 'Hemat 5 Ribu' : null,
      total: price - discount,
      paymentMethod: i % 3 == 0 ? PaymentMethodType.cash : PaymentMethodType.qris,
      items: [
        OrderItem(
          productId: '$product',
          productName: product < menu.length ? menu[product] : 'Kopi spesial $product',
          quantity: qty,
          unitPrice: 20000,
          unitCost: cost,
          subtotal: price,
          discountAmount: discount,
          costTotal: cost * qty,
        ),
      ],
    );
  }

  AppTransaction expense(
    String description,
    double amount, {
    CashAccount account = CashAccount.business,
    String? category,
    String? reviewStatus,
    DateTime? date,
  }) => AppTransaction(
    id: description,
    type: TransactionType.expense,
    amount: amount,
    description: description,
    paymentMethod: account.method,
    accountCode: account.code,
    category: category,
    reviewStatus: reviewStatus,
    transactionDate: date ?? day,
    businessDate: date ?? day,
    createdAt: date ?? day,
    updatedAt: date ?? day,
  );

  CashierDailySummary drawer(FinancialReport report) => CashierDailySummary.fromJson({
    'business_date': dateKey(day),
    'is_today': false,
    'completed_count': report.stats.orderCount,
    'processing_count': 0,
    'cancelled_count': 0,
    'cash_sales': report.stats.sales(PaymentMethodType.cash),
    'qris_sales': report.stats.sales(PaymentMethodType.qris),
    'opening_cash': report.pocketFlows[CashAccount.cashier]!.opening,
    'expected_cash': report.pocketFlows[CashAccount.cashier]!.closing,
    'products': [],
  });

  Future<int> render(String name, FinancialReport report, {CashierDailySummary? summary}) async {
    final bytes = await PdfExportService.buildPdf(report, drawer: summary);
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
    final report = FinancialReport.fromPockets(stats, {
      CashAccount.cashier: 100000,
      CashAccount.business: 50000,
    });
    final summary = drawer(report);
    expect(stats.grossProfit, 52000);
    expect(report.total.change, 45000);
    expect(summary.expectedCash, 120000);
    expect(report.pocketFlows[CashAccount.business]!.closing, 15000);
    expect(await render('Simulasi_Harian', report, summary: summary), inInclusiveRange(2, 3));
  });

  for (final promo in [true, false]) {
    final name = promo ? 'Harian_Dengan_Diskon' : 'Harian_Tanpa_Diskon';
    test('Contoh klien: $name', () async {
      OrderItem item(String product, double price, double cost, int qty, {bool eligible = false}) =>
          OrderItem(
            productId: product,
            productName: product,
            quantity: qty,
            unitPrice: price,
            unitCost: cost,
            subtotal: price * qty,
            costTotal: cost * qty,
            discountAmount: promo && eligible ? 5000 : 0,
          );
      final baskets = [
        [
          item('Butterscotch Latte', 20000, 8000, 2, eligible: true),
          item('Americano', 15000, 6000, 1),
        ],
        [item('Mie Pedas Kara Spesial', 25000, 11000, 2, eligible: true)],
        [item('Mie Pedas Kara Spesial', 25000, 11000, 1)],
        [item('Americano', 15000, 6000, 2)],
        [item('Butterscotch Latte', 20000, 8000, 1)],
        [item('Americano', 15000, 6000, 1)],
        [item('Milky Strawberry', 16000, 7000, 3)],
        [item('Milky Strawberry', 16000, 7000, 2)],
        [item('Mie Pedas Kara Spesial', 25000, 11000, 1)],
      ];
      final orders = <Order>[];
      for (final (i, items) in baskets.indexed) {
        final subtotal = items.fold(0.0, (s, item) => s + item.subtotal);
        final discount = items.fold(0.0, (s, item) => s + item.discountAmount!);
        orders.add(
          Order(
            id: '$i',
            orderNumber: '#$i',
            status: OrderStatus.completed,
            createdAt: businessDayStart(day).add(Duration(hours: i + 2)),
            businessDate: day,
            items: items,
            subtotal: subtotal,
            discountAmount: discount,
            total: subtotal - discount,
            promoName: discount > 0 ? 'Hemat 5 Ribu' : null,
            paymentMethod: i < 4 ? PaymentMethodType.cash : PaymentMethodType.qris,
          ),
        );
      }
      final stats = PeriodStats(
        from: day,
        to: day,
        orders: orders.reversed.toList(),
        transactions: [
          expense('Susu UHT', 40000, account: CashAccount.gopay, category: 'Bahan Baku'),
          expense('Cup + tutup', 24500, account: CashAccount.gopay, category: 'Bahan Baku'),
          expense('Gas', 20000, account: CashAccount.cashier, category: 'Operasional'),
          expense('Es batu', 5000, account: CashAccount.cashier, category: 'Bahan Baku'),
          expense('Telur 1 kg', 30000, account: CashAccount.cashier, category: 'Bahan Baku'),
        ],
      );
      final report = FinancialReport.fromPockets(stats, {
        CashAccount.cashier: 100000,
        CashAccount.business: 200000,
        CashAccount.gopay: 50000,
      });
      final data = DailyReportData(report);
      expect(stats.orderCount, 9);
      expect(stats.itemsSold, 16);
      expect(stats.subtotal, 300000);
      expect(stats.discount, promo ? 10000 : 0);
      expect(stats.revenue, promo ? 290000 : 300000);
      expect(stats.totalCost, 127000);
      expect(stats.grossProfit, promo ? 163000 : 173000);
      expect(stats.grossMargin.toStringAsFixed(2), promo ? '56.21' : '57.67');
      expect(data.estimatedDiscount, isFalse);
      expect(data.products.map((p) => p.revenue).reduce((a, b) => a + b), stats.revenue);
      expect(data.products.map((p) => p.discount).reduce((a, b) => a + b), stats.discount);
      expect(data.products.singleWhere((p) => p.name == 'Americano').revenue, 60000);
      expect(data.bestSeller?.name, 'Milky Strawberry');
      expect(data.largestExpense?.amount, 40000);
      expect(data.promos['Hemat 5 Ribu']?.count, promo ? 2 : null);
      expect(report.total.expenses, 119500);
      expect(report.pocketFlows[CashAccount.cashier]!.closing, promo ? 195000 : 205000);
      expect(data.digital, 125500);
      expect(await render(name, report, summary: drawer(report)), inInclusiveRange(2, 3));
    });
  }

  test('Hari kosong tetap membawa saldo awal termasuk bank lama', () async {
    final stats = PeriodStats(from: day, to: day, orders: [], transactions: []);
    final report = FinancialReport.fromPockets(stats, {
      CashAccount.bank: 50000,
      CashAccount.business: 25000,
    });
    final data = DailyReportData(report);
    expect(data.accounts, contains(CashAccount.bank));
    expect(data.cash + data.digital, 75000);
    expect(report.total.change, 0);
    expect(await render('Harian_Kosong', report, summary: drawer(report)), inInclusiveRange(1, 2));
  });

  CashTransfer transfer(CashAccount source, CashAccount destination, int amount, {int fee = 0}) =>
      CashTransfer.fromJson({
        'id': source.code,
        'source': source.code,
        'destination': destination.code,
        'amount': amount,
        'fee': fee,
        'actor': 'Owner A',
        'notes': fee == 0 ? 'Setoran kasir' : 'Top up GoPay',
        'business_date': dateKey(day),
        'created_at': DateTime.utc(2026, 12, 24, fee == 0 ? 8 : 11, 30).toIso8601String(),
      });
  AppTransaction movement(TransactionType type, double amount, String description) =>
      AppTransaction(
        id: '$amount',
        type: type,
        amount: amount,
        description: description,
        category: type.isCredit ? 'Modal' : null,
        actor: 'Owner B',
        accountCode: CashAccount.business.code,
        paymentMethod: PaymentMethodTx.cash,
        transactionDate: day,
        businessDate: day,
        createdAt: day,
        updatedAt: day,
      );

  test('Rekonsiliasi per kantong memisahkan transfer, biaya, modal dan penarikan owner', () async {
    final stats = PeriodStats(
      from: day,
      to: day,
      orders: [order(0, day, qty: 5), order(1, day, qty: 2)],
      transactions: [
        expense('Biaya pindah kas', 2500, category: 'Biaya Admin'),
        movement(TransactionType.ownerWithdrawal, 10000, 'Pribadi'),
        movement(TransactionType.ownerWithdrawal, 40000, 'Pribadi'),
        movement(TransactionType.income, 20000, 'Tambahan modal'),
      ],
      transfers: [
        transfer(CashAccount.business, CashAccount.gopay, 75000, fee: 2500),
        transfer(CashAccount.cashier, CashAccount.business, 100000),
      ],
    );
    final report = FinancialReport.fromPockets(stats, {
      CashAccount.cashier: 100000,
      CashAccount.business: 200000,
      CashAccount.gopay: 50000,
    });
    final data = DailyReportData(report);
    expect(data.withdrawals[('Owner B', CashAccount.business)], 50000);
    expect(data.incomes.single.amount, 20000);
    expect(data.accounts, CashAccount.active);
    expect(report.pocketFlows[CashAccount.cashier]!.closing, 100000);
    expect(report.pocketFlows[CashAccount.business]!.closing, 192500);
    expect(report.pocketFlows[CashAccount.gopay]!.closing, 165000);
    expect(data.cash + data.digital, report.total.closing);
    expect(report.total.change, 107500);
    expect(stats.grossProfit, 84000);
    expect(await render('Harian_Mutasi', report, summary: drawer(report)), inInclusiveRange(2, 3));
  });

  test('Bulanan menghitung seluruh hari dan penjualan tunai', () async {
    final previous = PeriodStats(
      from: DateTime(2026, 11),
      to: DateTime(2026, 11, 30),
      orders: [for (var i = 0; i < 400; i++) order(i, DateTime(2026, 11, i % 30 + 1), qty: 2)],
      transactions: [
        expense('Sewa tempat', 1500000, category: 'Sewa Tempat', date: DateTime(2026, 11)),
        expense('Susu', 6000000, category: 'Bahan Baku', date: DateTime(2026, 11, 10)),
      ],
    );
    final stats = PeriodStats(
      from: month,
      to: end,
      orders: [
        for (var i = 0; i < 480; i++)
          order(
            i,
            DateTime(2026, 12, i % 31 + 1),
            product: i % menu.length,
            qty: i % 3 + 1,
            discount: i % 10 == 0 ? 5000 : 0,
          ),
      ],
      transactions: [
        expense('Susu UHT', 3400000, category: 'Bahan Baku', date: DateTime(2026, 12, 5)),
        expense('Susu UHT', 3400000, category: 'Bahan Baku', account: CashAccount.gopay),
        expense('Sewa tempat', 1500000, category: 'Sewa Tempat', date: month),
        expense('Listrik', 500000, category: 'Listrik', date: DateTime(2026, 12, 12)),
        expense('Gas', 300000, category: 'Gas', reviewStatus: 'pending_verification'),
        expense('Biaya pindah kas', 2500, category: 'Biaya Admin'),
        movement(TransactionType.income, 500000, 'Tambahan modal'),
        movement(TransactionType.ownerWithdrawal, 50000, 'Pribadi'),
        movement(TransactionType.ownerWithdrawal, 70000, 'Pribadi'),
      ],
      transfers: [
        transfer(CashAccount.cashier, CashAccount.business, 500000),
        transfer(CashAccount.cashier, CashAccount.business, 300000),
        transfer(CashAccount.business, CashAccount.gopay, 100000, fee: 2500),
      ],
    );
    expect(stats.byDay, hasLength(31));
    expect(stats.averageOrder, 39500);
    expect(stats.countFor(PaymentMethodType.cash), 160);
    final report = FinancialReport.fromPockets(stats, {
      CashAccount.business: 7000000,
      CashAccount.cashier: 100000,
      CashAccount.gopay: 200000,
    }, previousMonth: previous);
    final data = MonthlyReportData(report, running: false);
    expect(data.compared.orderCount, 480);
    expect(data.promoCount, 48);
    expect(data.productSales.fold<double>(0, (sum, p) => sum + p.discount), 240000);
    expect(data.transfers[(CashAccount.cashier, CashAccount.business)], (
      count: 2,
      amount: 800000.0,
      fee: 0.0,
    ));
    expect(data.transferFees, 2500);
    expect(data.owners['Owner B'], 120000);
    expect(data.categories['Bahan Baku'], (count: 2, amount: 6800000.0));
    expect(data.byExpense.first.key, 'Bahan Baku');
    expect(data.unverified, 1);
    expect(data.cash + data.digital, 7300000 + 18960000 + 500000 - 9102500 - 120000);
    expect(stats.netProfit, stats.grossProfit - 2302500);
    expect(await render('Simulasi_Bulanan', report), inInclusiveRange(4, 6));
  });

  test('Perbandingan Maret berjalan berhenti di 28 tanpa memotong lampiran', () async {
    final march = PeriodStats(
      from: DateTime(2026, 3),
      to: DateTime(2026, 3, 30),
      orders: [order(1, DateTime(2026, 3, 2)), order(2, DateTime(2026, 3, 30), qty: 3)],
      transactions: [expense('Air', 5000, date: DateTime(2026, 3, 29))],
    );
    final previous = PeriodStats(
      from: DateTime(2026, 2),
      to: DateTime(2026, 2, 28),
      orders: [],
      transactions: [],
    );
    final report = FinancialReport.fromPockets(march, {
      CashAccount.business: 50000,
    }, previousMonth: previous);
    final data = MonthlyReportData(report, running: true);
    expect(data.compared.to, DateTime(2026, 3, 28));
    expect(data.compared.revenue, 20000);
    expect(data.compared.flow.expenses, 0);
    expect(data.days, hasLength(30));
    expect(data.days.first.orderCount, 0);
    expect(data.days[28].flow.expenses, 5000);
    expect(data.days.last.revenue, 60000);
    expect(data.lowestDay?.from.day, 2);
    expect(data.bestDay?.from.day, 30);
    expect(data.averageDaily, 40000);
    expect(await render('Bulanan_Berjalan', report), inInclusiveRange(4, 6));
  });

  test('Harian ramai dapat berlanjut di banyak halaman', () async {
    final stats = PeriodStats(
      from: day,
      to: day,
      orders: [for (var i = 0; i < 150; i++) order(i, day, product: i)],
      transactions: [
        expense('Belanja ' * 300, 50000, reviewStatus: 'needs_correction'),
        expense('Gula', 10000, reviewStatus: 'pending_verification'),
      ],
    );
    final report = FinancialReport.fromPockets(stats, {CashAccount.business: 60000});
    final data = DailyReportData(report);
    expect(data.unverified, 1);
    expect(data.needsCorrection, 1);
    expect(await render('Harian_Ramai', report, summary: drawer(report)), greaterThan(4));
  });

  test('Bulan kosong membawa saldo sebelumnya', () async {
    final stats = PeriodStats(from: month, to: end, orders: [], transactions: []);
    final report = FinancialReport.fromPockets(stats, {CashAccount.bank: -45000});
    expect(report.total.closing, -45000);
    expect(stats.averageOrder, isNull);
    expect(await render('Bulanan_Kosong', report), inInclusiveRange(3, 5));
  });
}
