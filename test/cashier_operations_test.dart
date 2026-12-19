import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kara_app/helpers/date_helper.dart';
import 'package:kara_app/models/cart_item.dart';
import 'package:kara_app/models/product.dart';
import 'package:kara_app/models/product_badge.dart';
import 'package:kara_app/models/promo.dart';
import 'package:kara_app/providers/cart_provider.dart';
import 'package:kara_app/providers/session_provider.dart';
import 'package:kara_app/screens/orders/orders_screen.dart';
import 'package:kara_app/screens/payment/payment_screen.dart';
import 'package:kara_app/screens/products/product_form_screen.dart';
import 'package:kara_app/screens/products/products_screen.dart';
import 'package:kara_app/screens/promos/promo_form_screen.dart';
import 'package:kara_app/screens/promos/promos_screen.dart';
import 'package:kara_app/screens/transactions/transactions_screen.dart';
import 'package:kara_app/screens/transactions/widgets/period_bar.dart';
import 'package:kara_app/screens/transactions/widgets/transaction_input_sheet.dart';
import 'package:kara_app/screens/transactions/widgets/tutup_kas_sheet.dart';
import 'package:kara_app/widgets/app_button.dart';
import 'package:kara_app/widgets/app_sheet_frame.dart';
import 'package:kara_app/widgets/app_skeleton.dart';
import 'package:kara_app/widgets/product_item_card.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Storage extends Fake implements GotrueAsyncStorage {
  @override
  Future<void> removeItem({required String key}) async {}
}

void main() {
  final day = todayBusinessDate();
  final lastMonth = DateTime(day.year, day.month, 0);
  final previousDate = lastMonth.toIso8601String().split('T').first;
  var ownerHistory = false;
  final date = day.toIso8601String().split('T').first;
  final requests = <http.Request>[];
  final pending = <String, Completer<void>>{};
  var closed = false;
  var status = 'processing';
  final badgeTime = DateTime.utc(2026, 12, 19, 5);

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
        final gate = pending.remove(request.url.pathSegments.last);
        if (gate != null) await gate.future;
        http.Response json(Object data) => http.Response.bytes(
          utf8.encode(jsonEncode(data)),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
        switch (request.url.pathSegments.last) {
          case 'promos':
            return json([]);
          case 'categories':
            return json([
              {'id': 'coffee', 'name': 'Coffee', 'order': 0},
              {'id': 'tea', 'name': 'Tea', 'order': 1},
            ]);
          case 'get_product_badges':
            return json({'as_of': badgeTime.toIso8601String(), 'best_seller_id': 'Matcha'});
          case 'products':
            if (request.method == 'PATCH') {
              return json({'id': 'kopi', ...jsonDecode(request.body) as Map<String, dynamic>});
            }
            return json([
              for (final (name, category, days) in [
                ('Brownie', null, 1),
                ('Oolong', 'tea', 2),
                ('Mocha', 'coffee', 3),
                ('Espresso', 'coffee', 4),
                ('Matcha', 'tea', 5),
                ('Cappuccino', 'coffee', 40),
                ('americano', 'coffee', 50),
              ])
                {
                  'id': name,
                  'name': name,
                  'category_id': category,
                  'description': category == null ? 'Kue' : 'Minuman',
                  'price': 25000,
                  'created_at': badgeTime.subtract(Duration(days: days)).toIso8601String(),
                },
            ]);
          case 'transactions':
            if (!ownerHistory) throw StateError('Kasir tidak perlu membaca transaksi owner');
            if (request.method == 'POST') {
              return json({
                ...jsonDecode(request.body) as Map<String, dynamic>,
                'id': 'new',
                'created_at': date,
                'updated_at': date,
              });
            }
            if (request.url.queryParameters['select'] == 'business_date') {
              return json([
                {'business_date': previousDate},
              ]);
            }
            return json([
              if (request.url.queryParametersAll['business_date']!.contains('lte.$previousDate'))
                {
                  'id': 'expense',
                  'transaction_type': 'expense',
                  'description': 'Belanja susu',
                  'amount': 45000,
                  'payment_method': 'cash',
                  'business_date': previousDate,
                  'transaction_date': previousDate,
                  'created_at': previousDate,
                  'updated_at': previousDate,
                },
            ]);
          case 'orders':
            if (ownerHistory) return json([]);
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
            if (ownerHistory) {
              return json({
                'business_date': previousDate,
                'is_today': false,
                'is_finalized': false,
                'previous_unclosed': false,
                'completed_count': 0,
                'processing_count': 0,
                'cancelled_count': 0,
                'cash_sales': 0,
                'qris_sales': 0,
                'opening_cash': 100000,
                'expected_cash': 100000,
                'products': [],
              });
            }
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
    pending.clear();
    ownerHistory = false;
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

  Future<void> scrollTo(WidgetTester tester, String text) async {
    await tester.dragUntilVisible(
      find.text(text),
      find.byType(ListView).last,
      const Offset(0, -180),
    );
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

  testWidgets('Kasir berpindah hari dan laporan tetap dapat dibuka saat filter kosong', (
    tester,
  ) async {
    await screen(tester, const OrdersScreen());
    await tester.tap(find.byTooltip('Hari sebelumnya'));
    await tester.pumpAndSettle();
    final yesterday = DateTime(day.year, day.month, day.day - 1).toIso8601String().split('T').first;
    expect(
      requests.last.url.queryParametersAll['business_date'],
      unorderedEquals(['gte.$yesterday', 'lte.$yesterday']),
    );
    expect(find.text('Kemarin'), findsOneWidget);
    await tap(tester, 'Hari ini');
    await tap(tester, 'Dibatalkan');
    expect(find.text('Tidak ada pesanan dibatalkan'), findsOneWidget);
    await tap(tester, 'Laporan');
    expect(jsonDecode(requests.last.body)['p_date'], date);
    expect(find.text('Rp 1.000.000'), findsOneWidget);
    expect(find.text('Ekspor PDF'), findsNothing);
    expect(find.byTooltip('Ekspor Excel'), findsNothing);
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

  testWidgets('Keuangan mengikuti data periode dan mempertahankan statistik saat refresh', (
    tester,
  ) async {
    ownerHistory = true;
    final stats = pending['transactions'] = Completer<void>();
    await tester.pumpWidget(const MaterialApp(home: TransactionsScreen()));
    await tester.pump();
    expect(find.bySemanticsLabel('Memuat transaksi'), findsOneWidget);
    await tester.tap(find.text('Keuangan'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.bySemanticsLabel('Memuat statistik'), findsOneWidget);
    expect(find.text('Gagal memuat posisi uang'), findsNothing);
    stats.complete();
    await tester.pumpAndSettle();
    expect(find.text('Statistik Periode'), findsOneWidget);

    final refresh = pending['transactions'] = Completer<void>();
    final done = tester.widget<RefreshIndicator>(find.byType(RefreshIndicator)).onRefresh();
    await tester.pump();
    expect(find.text('Statistik Periode'), findsOneWidget);
    expect(find.byType(AppSkeleton), findsNothing);
    refresh.complete();
    await done;
    await tester.pumpAndSettle();
    expect(find.text('Statistik Periode'), findsOneWidget);
  });

  testWidgets('Filter bulan bersama, ekspor khusus Keuangan dan saldo bulan kosong', (
    tester,
  ) async {
    ownerHistory = true;
    await screen(tester, const TransactionsScreen(), scale: 1.2);
    expect(find.text('Belum ada transaksi bulan ini'), findsOneWidget);
    await tap(tester, 'Lihat ${monthLabel(lastMonth.year, lastMonth.month)}');
    expect(find.text('Belanja susu'), findsNothing);
    await tap(tester, formatBusinessDate(lastMonth));
    expect(find.text('Belanja susu'), findsOneWidget);
    expect(find.byIcon(Icons.download_rounded), findsNothing);
    await tap(tester, 'Keuangan');
    expect(find.byType(TransactionDateField), findsOneWidget);
    expect(find.byIcon(Icons.download_rounded), findsOneWidget);
    expect(
      find.byTooltip('Ekspor PDF • ${monthLabel(lastMonth.year, lastMonth.month)}'),
      findsOneWidget,
    );
    expect(find.byTooltip('Ekspor Excel'), findsNothing);
    expect(find.text('Statistik Periode'), findsOneWidget);
    expect(find.text('Detail Pesanan'), findsNothing);
    await scrollTo(tester, 'Pengeluaran Terbesar');
    expect(find.text('Pengeluaran Terbesar'), findsOneWidget);
    expect(find.text('Belanja susu'), findsOneWidget);
    await scrollTo(tester, 'Posisi Uang Saat Ini');
    expect(find.text('Posisi Uang Saat Ini'), findsOneWidget);
    expect(requests.last.url.queryParametersAll['business_date'], ['lte.$date']);
    await tap(tester, monthLabel(lastMonth.year, lastMonth.month));
    await tap(tester, 'Kembali ke bulan ini');
    await scrollTo(tester, 'Belum ada pengeluaran');
    expect(find.text('Belum ada pengeluaran'), findsOneWidget);
    await scrollTo(tester, 'Total uang');
    expect(find.text('Rekapitulasi Saldo'), findsNothing);
    expect(find.text('-Rp 45.000'), findsWidgets);
    await tap(tester, 'Transaksi');
    expect(find.text('Belum ada transaksi bulan ini'), findsOneWidget);
  });

  testWidgets('Laporan harian ringkas, riwayat saldo hanya diperlukan saat ekspor', (tester) async {
    ownerHistory = true;
    await screen(tester, const TransactionsScreen(), scale: 1);
    await tap(tester, 'Lihat ${monthLabel(lastMonth.year, lastMonth.month)}');
    requests.clear();
    await tap(tester, 'Laporan');
    expect(find.text('Laba Kotor Harian'), findsOneWidget);
    expect(find.text('Rincian Laba'), findsOneWidget);
    await scrollTo(tester, 'Penjualan per Metode Pembayaran');
    expect(find.text('Penjualan per Metode Pembayaran'), findsOneWidget);
    await scrollTo(tester, 'Saldo QRIS Harian');
    expect(find.text('Saldo QRIS Harian'), findsOneWidget);
    await scrollTo(tester, 'Tutup Kas');
    expect(find.text('Ekspor PDF'), findsOneWidget);
    expect(find.byTooltip('Ekspor Excel'), findsNothing);
    expect(find.text('Tutup Kas'), findsOneWidget);
    expect(find.text('Rekapitulasi Saldo'), findsNothing);
    expect(find.text('Belanja susu'), findsNothing);
    expect(requests.where((r) => r.url.queryParameters.containsKey('deleted_at')), isEmpty);
  });

  testWidgets('Menu tambah bisa ditutup tanpa membuka form dan memilih penarikan owner', (
    tester,
  ) async {
    ownerHistory = true;
    await screen(tester, const TransactionsScreen(), scale: 1.4);
    final fab = find.byTooltip('Tambah transaksi');
    Future<void> open() async {
      await tester.tap(fab);
      await tester.pumpAndSettle();
      expect(find.text('Tambah Transaksi'), findsOneWidget);
      expect(find.byType(TransactionInputSheet), findsNothing);
    }

    await open();
    await tester.tapAt(const Offset(12, 30));
    await tester.pumpAndSettle();
    expect(find.text('Pemasukan'), findsNothing);
    await open();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(TransactionInputSheet), findsNothing);
    await open();
    final sheet = tester.element(find.byType(BottomSheet));
    await tap(tester, 'Penarikan Owner');
    expect(tester.element(find.byType(BottomSheet)), same(sheet));
    expect(find.byType(TransactionInputSheet), findsOneWidget);
    expect(find.text('Pengeluaran'), findsNothing);
    expect(find.text('Penarikan Owner'), findsOneWidget);
  });

  testWidgets('Isi cepat bisa diedit dan disimpan ke skema transaksi lama', (tester) async {
    ownerHistory = true;
    await screen(tester, const TransactionsScreen(), scale: 1);
    for (final (label, shortcut, type) in [
      ('Pemasukan', 'Modal Awal', 'income'),
      ('Pengeluaran', 'Bahan Baku', 'expense'),
    ]) {
      await tester.tap(find.byTooltip('Tambah transaksi'));
      await tester.pumpAndSettle();
      await tap(tester, label);
      expect(find.text('Kategori'), findsNothing);
      await tester.enterText(find.byType(TextField).first, '25000');
      final shortcuts = find.descendant(
        of: find.byType(TransactionInputSheet),
        matching: find.byType(ListView),
      );
      await tester.ensureVisible(shortcuts);
      await tester.dragUntilVisible(find.text(shortcut), shortcuts, const Offset(-140, 0));
      await tester.pumpAndSettle();
      await tap(tester, shortcut);
      final description = find.byType(TextField).last;
      expect(tester.widget<TextField>(description).controller!.text, shortcut);
      await tester.enterText(description, '$shortcut toko');
      await tap(tester, 'QRIS / GoPay');
      await tap(tester, 'Simpan');
      final post = requests.lastWhere((r) => r.method == 'POST');
      final body = jsonDecode(post.body);
      expect(body['description'], '$shortcut toko');
      expect(body['transaction_type'], type);
      expect(body['amount'], 25000);
      expect(body['payment_method'], 'qris');
      expect(body.containsKey('category'), isFalse);
    }
    expect(requests.where((r) => r.url.queryParameters['select'] == 'description'), isEmpty);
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

  testWidgets('Harga jual dan HPP tampil dengan titik dan tersimpan sebagai angka', (tester) async {
    Product? saved;
    await screen(
      tester,
      ProductFormScreen(
        product: Product(
          id: 'kopi',
          name: 'Kopi',
          description: 'Susu',
          price: 20000,
          costPrice: 8500,
        ),
        onSaved: (product) => saved = product,
      ),
      scale: 1,
    );
    expect(find.text('20.000'), findsOneWidget);
    expect(find.text('8.500'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(2), '25000');
    await tester.enterText(find.byType(TextField).at(3), 'Rp 12.500');
    await tester.pumpAndSettle();
    expect(find.text('25.000'), findsOneWidget);
    expect(find.text('12.500'), findsOneWidget);
    await tap(tester, 'Simpan Perubahan');
    expect(saved?.price, 25000);
    expect(saved?.costPrice, 12500);
  });

  testWidgets('Diskon rupiah dan persen terpisah, batas pemakaian tetap angka biasa', (
    tester,
  ) async {
    await screen(
      tester,
      PromoFormScreen(
        promo: Promo(
          id: 'promo',
          name: 'Promo',
          discountType: PromoDiscountType.percent,
          discountValue: 10,
          maxDiscount: 25000,
          minSubtotal: 100000,
          maxUsage: 1000,
        ),
        onSaved: (_) {},
      ),
      scale: 1,
    );
    expect(find.text('25.000'), findsOneWidget);
    expect(find.text('100.000'), findsOneWidget);
    expect(find.text('1000'), findsOneWidget);
    await tap(tester, 'Nominal (Rp)');
    await tester.enterText(find.byType(TextField).at(2), '15000');
    await tester.pumpAndSettle();
    expect(find.text('15.000'), findsOneWidget);
    await tap(tester, 'Persen (%)');
    expect(find.text('10'), findsOneWidget);
    expect(find.text('15.000'), findsNothing);
  });

  testWidgets('Pembayaran tunai menghitung kekurangan dan kembalian dari input bertitik', (
    tester,
  ) async {
    final cart = CartProvider();
    cart.add(
      CartItem(
        product: Product(id: 'kopi', name: 'Kopi', description: '', price: 23500),
        quantity: 1,
      ),
    );
    await screen(tester, CartScope(notifier: cart, child: const PaymentScreen()), scale: 1);
    final cash = find.byType(TextField).last;
    await tester.enterText(cash, '20000');
    await tester.pumpAndSettle();
    expect(find.text('20.000'), findsOneWidget);
    expect(find.text('Rp 3.500'), findsOneWidget);
    await tester.enterText(cash, 'Rp 50.000');
    await tester.pumpAndSettle();
    expect(find.text('Rp 26.500'), findsOneWidget);
    await tap(tester, 'Uang Pas');
    expect(find.text('23.500'), findsOneWidget);
    expect(find.text('Kembalian'), findsNothing);
    await tap(tester, 'Rp 30.000');
    expect(find.text('30.000'), findsOneWidget);
    expect(find.text('Rp 6.500'), findsOneWidget);
  });

  testWidgets('Produk langsung tampil sebelum kategori siap dan tetap terlihat saat refresh', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 667);
    addTearDown(tester.view.reset);
    final products = pending['products'] = Completer<void>();
    final categories = pending['categories'] = Completer<void>();
    await tester.pumpWidget(
      SessionScope(
        notifier: SessionNotifier(),
        child: CartScope(
          notifier: CartProvider(),
          child: const MaterialApp(home: ProductsScreen()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(SkeletonList), findsOneWidget);
    expect(find.byType(SkeletonChips), findsOneWidget);
    expect(find.text('Cari produk...'), findsOneWidget);

    products.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.byType(SkeletonList), findsNothing);
    expect(find.byType(ProductItemCard), findsWidgets);
    expect(find.byType(SkeletonChips), findsOneWidget);
    categories.complete();
    await tester.pumpAndSettle();
    expect(find.text('Coffee'), findsOneWidget);

    final refresh = pending['products'] = Completer<void>();
    final done = tester.widget<RefreshIndicator>(find.byType(RefreshIndicator)).onRefresh();
    await tester.pump();
    expect(find.byType(AppSkeleton), findsNothing);
    expect(find.byType(ProductItemCard), findsWidgets);
    refresh.complete();
    await done;
    await tester.pumpAndSettle();
  });

  testWidgets('Skeleton statis mengikuti pengaturan animasi, gagal dan coba lagi', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(667, 375);
    addTearDown(tester.view.reset);
    final promos = pending['promos'] = Completer<void>();
    await tester.pumpWidget(
      SessionScope(
        notifier: SessionNotifier(),
        child: const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: true, textScaler: TextScaler.linear(2)),
            child: PromosScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Memuat promo'), findsOneWidget);
    expect(find.byType(ShaderMask), findsNothing);
    promos.completeError(StateError('Promo tidak tersedia'));
    await tester.pumpAndSettle();
    expect(find.byType(AppSkeleton), findsNothing);
    expect(find.text('Gagal memuat promo'), findsOneWidget);
    await tap(tester, 'Coba Lagi');
    expect(find.text('Belum ada promo'), findsOneWidget);
  });

  testWidgets('Urutan kategori dan badge global konsisten saat memilih tab dan mencari', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 1400);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      SessionScope(
        notifier: SessionNotifier(),
        child: CartScope(
          notifier: CartProvider(),
          child: const MaterialApp(home: ProductsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Iterable<String> names() => tester
        .widgetList<ProductItemCard>(find.byType(ProductItemCard))
        .map((card) => card.product.name);
    const coffee = ['Mocha', 'Espresso', 'americano', 'Cappuccino'];
    const tea = ['Matcha', 'Oolong'];
    expect(names(), [...coffee, ...tea, 'Brownie']);
    expect(find.text('Terlaris'), findsOneWidget);

    await tap(tester, 'Coffee');
    expect(names(), coffee);
    expect(find.text('Terlaris'), findsNothing);
    await tap(tester, 'Tea');
    expect(names(), tea);
    await tester.enterText(find.byType(TextField), 'minuman');
    await tester.pumpAndSettle();
    expect(names(), [...coffee, ...tea]);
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
