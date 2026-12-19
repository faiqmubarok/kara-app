import 'dart:convert';

import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kara_app/helpers/date_helper.dart';
import 'package:kara_app/models/order.dart';
import 'package:kara_app/models/transaction.dart';
import 'package:kara_app/services/excel_export_service.dart';
import 'package:kara_app/services/finance_service.dart';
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
  }) => AppTransaction(
    id: type.name,
    type: type,
    amount: amount,
    description: description ?? type.label,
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

  test('Excel bisa dibuka ulang dengan tanggal bisnis, nominal numerik dan tanpa pembatalan', () {
    final bytes = ExcelExportService.buildWorkbook(report, []).encode()!;
    final book = Excel.decodeBytes(bytes);
    expect(
      book.tables.keys,
      containsAll([
        'Ringkasan',
        'Rekap Harian',
        'Detail Pesanan',
        'Penjualan Produk',
        'Detail Produk',
        'Pemasukan',
        'Pengeluaran',
        'Penarikan Owner',
        'Tutup Kas',
        'Saldo per Metode',
      ]),
    );
    expect(book['Ringkasan'].cell(CellIndex.indexByString('B11')).value, IntCellValue(13000));
    expect(book['Ringkasan'].cell(CellIndex.indexByString('D19')).value, IntCellValue(-1879000));
    expect(book['Rekap Harian'].cell(CellIndex.indexByString('J3')).value, IntCellValue(85000));
    expect(book['Rekap Harian'].cell(CellIndex.indexByString('O3')).value, IntCellValue(-1879000));
    expect(
      book['Ringkasan'].cell(CellIndex.indexByString('D19')).cellStyle?.numberFormat.formatCode,
      contains('Rp'),
    );
    expect(book['Pengeluaran'].maxRows, 5);
    expect(book['Pengeluaran'].cell(CellIndex.indexByString('F5')).value, IntCellValue(-2052000));
    expect(book['Pemasukan'].cell(CellIndex.indexByString('E4')).value, IntCellValue(103000));
    expect(book['Penarikan Owner'].cell(CellIndex.indexByString('F3')).value, IntCellValue(-15000));
    expect(
      book['Pengeluaran'].cell(CellIndex.indexByString('D2')).value.toString(),
      'QRIS / GoPay',
    );
    expect(
      book['Saldo per Metode'].cell(CellIndex.indexByString('I5')).value,
      IntCellValue(-1954000),
    );
    expect(
      book['Saldo per Metode'].cell(CellIndex.indexByString('I6')).value,
      IntCellValue(-1879000),
    );
    final items = book['Detail Produk'].rows.skip(1);
    expect(items.length, 3);
    expect(items.map((r) => r[1]!.value.toString()), everyElement('#123'));
    final net = items.map((r) => int.parse(r[10]!.value.toString())).reduce((a, b) => a + b);
    expect(net, 25000);
    expect(book['Rekap Harian'].maxRows, 3);
    expect(
      book['Detail Pesanan'].cell(CellIndex.indexByString('A2')).value,
      DateCellValue.fromDateTime(day),
    );
    expect(book['Detail Pesanan'].cell(CellIndex.indexByString('B2')).value.toString(), '05:59');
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
        final isOrder = uri.pathSegments.last == 'orders';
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
    expect(requests, hasLength(6));
    for (final uri in requests) {
      expect(
        uri.queryParametersAll['business_date'],
        unorderedEquals(['gte.2026-12-28', 'lte.2027-01-03']),
      );
    }
    requests.clear();
    final withHistory = await FinanceService.reportFor(result);
    expect(withHistory.total.opening, 1003 * 99);
    expect(requests, hasLength(6));
    for (final uri in requests) {
      expect(uri.queryParametersAll['business_date'], ['lte.2026-12-27']);
      if (uri.pathSegments.last == 'orders') {
        expect(uri.queryParameters['status'], 'eq.completed');
      } else {
        expect(uri.queryParameters['deleted_at'], 'is.null');
      }
    }
    expect(await TransactionService.previousMonthWithActivity(from), DateTime(2026, 10, 3));
  });
}
