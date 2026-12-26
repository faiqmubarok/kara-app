import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kara_app/helpers/date_helper.dart';
import 'package:kara_app/models/cart_item.dart';
import 'package:kara_app/models/order.dart';
import 'package:kara_app/models/product.dart';
import 'package:kara_app/models/promo.dart';
import 'package:kara_app/models/transaction.dart';
import 'package:kara_app/services/finance_service.dart';
import 'package:kara_app/services/order_service.dart';
import 'package:kara_app/services/reports/daily_report_data.dart';
import 'package:kara_app/services/transaction_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Storage extends Fake implements GotrueAsyncStorage {
  @override
  Future<void> removeItem({required String key}) async {}
}

void main() {
  final from = DateTime(2026, 12, 28);
  final to = DateTime(2027, 1, 3);
  final stamp = DateTime.utc(2026, 12, 31, 22, 59);
  final day = getBusinessDate(stamp);
  final order = Order(
    id: 'order',
    orderNumber: '#123',
    status: OrderStatus.completed,
    createdAt: stamp,
    subtotal: 30000,
    discountAmount: 5000,
    total: 25000,
    paymentMethod: PaymentMethodType.cash,
    items: [
      for (final name in ['Latte', 'Teh', 'Roti'])
        OrderItem(
          productId: name,
          productName: name,
          quantity: 1,
          unitPrice: 10000,
          unitCost: 4000,
          subtotal: 10000,
          costTotal: 4000,
        ),
    ],
  );

  AppTransaction movement(
    TransactionType type,
    double amount, {
    bool cancelled = false,
    String? description,
    String? category,
  }) => AppTransaction(
    id: type.name,
    type: type,
    amount: amount,
    description: description ?? type.label,
    category: category,
    paymentMethod: PaymentMethodTx.qris,
    transactionDate: to,
    businessDate: to,
    createdAt: to,
    updatedAt: to,
    deletedAt: cancelled ? to : null,
  );

  final stats = PeriodStats(
    from: from,
    to: to,
    orders: [order],
    transactions: [
      movement(TransactionType.income, 100000, description: 'Modal Awal'),
      movement(TransactionType.income, 3000, description: 'Sponsor'),
      movement(TransactionType.expense, 50000, description: 'Bahan Baku'),
      movement(TransactionType.expense, 2000, description: 'Listrik'),
      movement(TransactionType.expense, 2000000, description: 'Peralatan'),
      movement(TransactionType.ownerWithdrawal, 15000),
      movement(TransactionType.expense, 999999, cancelled: true),
    ],
  );

  test('Periode lintas tahun dan batas 06.00 WIB', () {
    expect(day, DateTime(2026, 12, 31));
    expect(getBusinessDate(stamp.add(const Duration(minutes: 1))), DateTime(2027));
  });

  final report = FinancialReport(stats, {PaymentMethodTx.cash: 50000, PaymentMethodTx.qris: 10000});

  test('Saldo per metode dibawa lintas tahun tanpa mengurangi HPP atau membaca deskripsi', () {
    expect(stats.grossProfit, 13000);
    expect(report.total.expenses, 2052000);
    expect(report.total.income, 103000);
    expect(report.balances[PaymentMethodTx.cash]!.closing, 75000);
    expect(report.balances[PaymentMethodTx.qris]!.closing, -1954000);
    expect(report.total.closing, -1879000);
    expect(report.byDay.map((d) => d.total.opening), [60000, 85000]);
    expect(report.byDay.last.total.closing, report.total.closing);
    expect(stats.salesByProduct.map((p) => p.omzet).reduce((a, b) => a + b), 25000);
    expect(stats.salesByProduct.map((p) => p.profit).reduce((a, b) => a + b), 13000);
    final legacy = DailyReportData(report);
    expect(legacy.estimatedDiscount, isTrue);
    expect(legacy.products.map((p) => p.discount), [1667, 1666, 1667]);
    expect(legacy.expenses, hasLength(3));
    expect(legacy.largestExpense?.amount, 2000000);
  });

  test('Checkout menyimpan pembulatan promo hanya pada produk dan kategori yang sesuai', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final items = [
      for (final id in ['latte', 'teh', 'kopi'])
        CartItem(
          quantity: 1,
          product: Product(
            id: id,
            name: id,
            description: '',
            price: 10000,
            categoryId: id == 'kopi' ? 'coffee' : null,
          ),
          selectedAddOns: [
            if (id == 'latte')
              SelectedAddOn(
                addOn: AddOn(id: 'milk', name: 'Susu', price: 5000),
              ),
          ],
        ),
    ];
    final promo = Promo(
      id: 'p',
      name: 'Hemat',
      discountType: PromoDiscountType.fixed,
      discountValue: 5001,
      scope: const PromoScope(productIds: ['latte'], categoryIds: ['coffee']),
    );
    final discount = promo.calculate(items, 35000);
    await Supabase.initialize(
      url: 'https://test.invalid',
      publishableKey: 'sb_publishable_test',
      authOptions: FlutterAuthClientOptions(
        persistSession: false,
        autoRefreshToken: false,
        detectSessionInUri: false,
        pkceAsyncStorage: _Storage(),
      ),
      httpClient: MockClient((request) async {
        expect(request.url.pathSegments.last, 'create_pos_order');
        final payload = jsonDecode(request.body)['p_order'] as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            ...payload,
            'id': 'saved',
            'status': 'completed',
            'created_at': stamp.toIso8601String(),
          }),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(() => Supabase.instance.dispose());
    final saved = await OrderService.createOrder(
      cartItems: items,
      subtotal: 35000,
      discountAmount: discount,
      total: 35000 - discount,
      paymentMethod: PaymentMethodType.qris,
      promo: promo,
    );
    expect(saved.items.map((item) => item.discountAmount), [3001, 0, 2000]);
    promo.scope = const PromoScope();
    final period = PeriodStats(from: day, to: day, orders: [saved], transactions: []);
    final data = DailyReportData(FinancialReport.fromPockets(period, {}));
    expect(data.estimatedDiscount, isFalse);
    expect(data.products.first.extras, 5000);
    expect(data.products.map((p) => p.revenue), [11999, 10000, 8000]);
    expect(period.revenue, 29999);
    expect(period.profit.missingCost, isTrue);
  });

  test('Pengeluaran tanpa modal boleh minus, saldo lama bank tetap dibawa di bulan kosong', () {
    final purchases = PeriodStats(
      from: to,
      to: to,
      orders: [],
      transactions: [movement(TransactionType.expense, 50000)],
    );
    expect(FinancialReport(purchases, {}).total.closing, -50000);
    final empty = PeriodStats(
      from: DateTime(2027, 2),
      to: DateTime(2027, 2, 28),
      orders: [],
      transactions: [],
    );
    final gap = FinancialReport(empty, {PaymentMethodTx.qris: -50000, PaymentMethodTx.bank: 10000});
    expect(gap.balances[PaymentMethodTx.bank]!.closing, 10000);
    expect(gap.total.closing, -40000);
    expect(gap.total.change, 0);
  });

  test('Laba memakai kategori; bahan, aset, penarikan dan modal hanya memengaruhi kas', () {
    final period = PeriodStats(
      from: from,
      to: to,
      orders: [order],
      transactions: [
        movement(TransactionType.income, 100000, category: 'Modal'),
        movement(TransactionType.income, 3000, category: 'Sponsor'),
        movement(TransactionType.expense, 50000, category: 'Bahan Baku', description: 'Susu'),
        movement(TransactionType.expense, 2000, category: 'Listrik'),
        movement(TransactionType.expense, 1000, category: 'Pajak'),
        movement(TransactionType.expense, 2000000, category: 'Pembelian Aset'),
        movement(TransactionType.ownerWithdrawal, 15000),
        movement(TransactionType.expense, 999999, cancelled: true),
      ],
    );
    expect(period.profit.estimated, isFalse);
    expect(period.profit.operating, 2000);
    expect(period.netProfit, 13000);
    expect(period.flow.outgoing, 2068000);
    expect(stats.profit.estimated, isTrue);
    expect(stats.profit.pendingCount, 5);
    expect(stats.netProfit, 13000 - 2052000);
  });

  test('Pembanding memakai bulan penuh setelah tutup dan tanggal setara saat berjalan', () {
    final endOfApril = DateTime(2026, 4, 30);
    expect(FinanceService.previousMonthRange(endOfApril, DateTime(2026, 5)), (
      from: DateTime(2026, 3),
      to: DateTime(2026, 3, 31),
    ));
    expect(FinanceService.previousMonthRange(endOfApril, endOfApril).to, DateTime(2026, 3, 30));

    final january = DateTime(2026, 1, 7);
    expect(FinanceService.previousMonthRange(january, january), (
      from: DateTime(2025, 12),
      to: DateTime(2025, 12, 7),
    ));
    final march = DateTime(2024, 3, 30);
    expect(FinanceService.previousMonthRange(march, march).to, DateTime(2024, 2, 29));
  });

  test('Arus mingguan mencakup minggu kosong, akhir periode pendek, dan hari tanpa penjualan', () {
    final period = PeriodStats(
      from: DateTime(2026, 12, 19),
      to: to,
      orders: [order],
      transactions: [
        movement(TransactionType.expense, 8000),
        movement(TransactionType.ownerWithdrawal, 2000),
      ],
    );
    expect(period.weeks.map((w) => w.flow.change), [0, 25000, -10000]);
    expect(period.weeks.last.to, to);
    expect(period.weeks.last.orderCount, 0);
    expect(period.weeks.last.from, DateTime(2027, 1, 2));
  });

  test('Rentang persis di kedua tabel, halaman ketiga, dan riwayat tanpa pesanan', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final requests = <Uri>[];
    await Supabase.initialize(
      url: 'https://test.invalid',
      publishableKey: 'sb_publishable_test',
      authOptions: FlutterAuthClientOptions(
        persistSession: false,
        autoRefreshToken: false,
        detectSessionInUri: false,
        pkceAsyncStorage: _Storage(),
      ),
      httpClient: MockClient((request) async {
        final uri = request.url;
        requests.add(uri);
        if (uri.pathSegments.last == 'cash_balances') {
          final through = jsonDecode(request.body)['p_date'];
          return http.Response(
            jsonEncode({
              'business_cash': through == '2026-12-27' ? 1003 * 99 : 1003 * 99 + 100200 - 1003,
            }),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        if (uri.pathSegments.last == 'cash_transfers') {
          return http.Response(
            '[]',
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        final isOrder = uri.pathSegments.last == 'pos_orders';
        final offset = int.parse(uri.queryParameters['offset'] ?? '0');
        final limit = int.parse(uri.queryParameters['limit']!);
        final data = uri.queryParameters['select'] == 'business_date'
            ? [
                if (!isOrder) {'business_date': '2026-10-03'},
              ]
            : [
                for (var i = offset; i < offset + limit && i < 1003; i++)
                  if (isOrder)
                    {
                      'id': '$i',
                      'order_number': '#$i',
                      'status': i == 0 ? 'cancelled' : 'completed',
                      'business_date': '2026-12-31',
                      'created_at': stamp.toIso8601String(),
                      'subtotal': 100,
                      'total': 100,
                    }
                  else
                    {
                      'id': '$i',
                      'transaction_date': '2026-12-31',
                      'business_date': '2026-12-31',
                      'created_at': stamp.toIso8601String(),
                      'updated_at': stamp.toIso8601String(),
                      'transaction_type': 'expense',
                      'description': 'Listrik',
                      'amount': 1,
                      'payment_method': 'cash',
                    },
              ];
        return http.Response.bytes(
          utf8.encode(jsonEncode(data)),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(() => Supabase.instance.dispose());
    final result = await FinanceService.getPeriodStats(from, to);
    expect(result.revenue, 100200);
    expect(result.amountFor(TransactionType.expense), 1003);
    expect(requests, hasLength(7));
    for (final uri in requests) {
      expect(
        uri.queryParametersAll['business_date'],
        unorderedEquals(['gte.2026-12-28', 'lte.2027-01-03']),
      );
    }
    requests.clear();
    final withHistory = await FinanceService.reportFor(result);
    expect(withHistory.total.opening, 1003 * 99);
    expect(requests, hasLength(2));
    expect(requests.every((uri) => uri.pathSegments.last == 'cash_balances'), isTrue);
    expect(await TransactionService.previousMonthWithActivity(from), DateTime(2026, 10, 3));
  });
}
