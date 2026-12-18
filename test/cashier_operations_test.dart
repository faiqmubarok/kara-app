import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kara_app/helpers/date_helper.dart';
import 'package:kara_app/models/product.dart';
import 'package:kara_app/models/product_badge.dart';
import 'package:kara_app/screens/orders/orders_screen.dart';
import 'package:kara_app/screens/transactions/widgets/tutup_kas_sheet.dart';
import 'package:kara_app/widgets/app_button.dart';
import 'package:kara_app/widgets/app_sheet_frame.dart';
import 'package:kara_app/widgets/product_item_card.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Storage extends Fake implements GotrueAsyncStorage {
  @override
  Future<void> removeItem({required String key}) async {}
}

void main() {
  final day = todayBusinessDate();
  final date = day.toIso8601String().split('T').first;
  final requests = <http.Request>[];
  var closed = false;
  var status = 'processing';

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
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
        requests.add(request);
        http.Response json(Object data) => http.Response.bytes(
          utf8.encode(jsonEncode(data)),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
        switch (request.url.pathSegments.last) {
          case 'orders':
            if (request.method == 'PATCH') status = jsonDecode(request.body)['status'];
            final order = {
              'id': 'abc',
              'order_number': '#20261217-0001',
              'customer_name': 'Siska',
              'status': status,
              'items': [],
              'subtotal': 25000,
              'total': 25000,
              'payment_method': 'cash',
              'business_date': date,
              'created_at': businessDayEnd(day)
                  .subtract(const Duration(minutes: 1))
                  .toIso8601String(),
            };
            if (request.method == 'PATCH') return json(order);
            final filter = request.url.queryParameters['status'];
            return json([if (filter == null || filter == 'eq.$status') order]);
          case 'get_cashier_daily_summary':
            return json({
              'business_date': date,
              'is_today': true,
              'is_finalized': closed,
              'previous_unclosed': false,
              'completed_count': 4,
              'processing_count': 0,
              'cancelled_count': 1,
              'cash_sales': 750000,
              'qris_sales': 250000,
              'opening_cash': 100000,
              'expected_cash': 850000,
              'products': [
                {'name': 'Kopi', 'qty': 8},
              ],
            });
          case 'daily_cash_records':
            return json([]);
          case 'finalize_daily_cash':
            return http.Response('', 204, request: request);
          default:
            throw StateError('Permintaan tak terduga: ${request.url.path}');
        }
      }),
    );
  });
  tearDownAll(() => Supabase.instance.dispose());
  setUp(() {
    requests.clear();
    closed = false;
    status = 'processing';
  });

  Future<void> screen(WidgetTester tester, Widget child, {double scale = 1.4}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: child,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    final label = find.text(text).last;
    await tester.ensureVisible(label);
    await tester.tap(label);
    await tester.pumpAndSettle();
  }

  testWidgets('Filter, tanggal bisnis, detail baca saja, konfirmasi dan pembaruan pesanan', (
    tester,
  ) async {
    await screen(tester, const OrdersScreen());
    expect(find.text(formatBusinessDate(day)), findsOneWidget);
    await tap(tester, 'Siska');
    expect(
      find.descendant(of: find.byType(AppSheetFrame), matching: find.text('Batalkan')),
      findsNothing,
    );
    await tester.tap(find.byTooltip('Tutup'));
    await tester.pumpAndSettle();
    await tap(tester, 'Batalkan');
    await tap(tester, 'Kembali');
    expect(requests.where((r) => r.method == 'PATCH'), isEmpty);
    await tap(tester, 'Selesai');
    await tap(tester, 'Ya, Selesai');
    expect(requests.where((r) => r.method == 'PATCH'), hasLength(1));
    expect(find.text('Batalkan'), findsNothing);
    await tap(tester, 'Diproses');
    expect(find.text('Tidak ada pesanan diproses'), findsOneWidget);
    await tap(tester, 'Tampilkan semua');
    expect(find.text('Siska'), findsOneWidget);
  });

  testWidgets('Cek kas sementara, nominal kosong, kurang, pas, lebih dan tutup di perangkat lain', (
    tester,
  ) async {
    await screen(tester, const OrdersScreen());
    await tap(tester, 'Laporan');
    expect(find.text('Rp 1.000.000'), findsOneWidget);
    expect(find.text('HPP'), findsNothing);
    await tap(tester, 'Cek Kas');
    expect(find.text('Uang kurang'), findsNothing);
    for (final (input, result) in [
      ('830000', 'Uang kurang'),
      ('850000', 'Kas sesuai'),
      ('860000', 'Uang lebih'),
    ]) {
      await tester.enterText(find.byType(TextField), input);
      await tester.pumpAndSettle();
      expect(find.text(result), findsOneWidget);
    }
    closed = true;
    await tap(tester, 'Tutup');
    expect(find.text('Cek Kas'), findsNothing);
    expect(
      requests.map((r) => r.url.pathSegments.last),
      everyElement(isIn(['orders', 'get_cashier_daily_summary'])),
    );
  });

  testWidgets('Owner mengubah float, verifikasi setoran bersih dan parameter finalisasi', (
    tester,
  ) async {
    var finalized = false;
    await screen(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => AppSheetFrame.show<void>(
              context,
              (_) => TutupKasSheet(businessDate: day, onFinalized: () => finalized = true),
            ),
            child: const Text('Buka'),
          ),
        ),
      ),
    );
    await tap(tester, 'Buka');
    expect(find.text('100.000'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), '830000');
    await tester.enterText(find.byType(TextField).at(1), '150000');
    await tester.pumpAndSettle();
    await tap(tester, 'Finalisasi Tutup Kas');
    expect(find.text('Rp 680.000'), findsWidgets);
    await tap(tester, 'Ya, Finalisasi');
    expect(finalized, isTrue);
    expect(jsonDecode(requests.last.body), {
      'p_date': date,
      'p_actual': 830000,
      'p_float': 150000,
      'p_expected': 850000,
      'p_notes': '',
    });
  });

  testWidgets('Dua badge tetap terbaca di layar sempit, edit tidak mengulang periode 30 hari', (
    tester,
  ) async {
    final created = DateTime.utc(2026, 1, 1);
    final now = created.add(const Duration(days: 30)).subtract(const Duration(seconds: 1));
    final product = Product(
      id: 'kopi',
      createdAt: created,
      name: 'Kopi',
      description: 'Susu',
      price: 25000,
    );
    product.name = 'Kopi susu gula aren ukuran ekstra besar';
    final ranking = ProductRanking(asOf: now, bestSellerId: 'kopi');
    final badges = ranking.badgesFor(product, now);
    expect(ranking.nextRefresh([product], now), const Duration(seconds: 1));
    expect(ranking.badgesFor(product, now.add(const Duration(seconds: 1))), [
      ProductBadge.bestSeller,
    ]);
    await screen(
      tester,
      Scaffold(
        body: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: ProductItemCard(
            product: product,
            badges: badges,
            trailing: AppIconButton(icon: Icons.add, size: AppButtonSize.md, onPressed: () {}),
          ),
        ),
      ),
      scale: 2,
    );
    expect(find.text('Terlaris'), findsOneWidget);
    expect(find.text('Terbaru'), findsOneWidget);
    expect(find.text('Rp 25.000'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
