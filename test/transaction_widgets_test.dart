import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kara_app/helpers/thousand_separator_formatter.dart';
import 'package:kara_app/models/timeline_entry.dart';
import 'package:kara_app/models/transaction.dart';
import 'package:kara_app/models/cash.dart';
import 'package:kara_app/screens/transactions/widgets/financial_report_sections.dart';
import 'package:kara_app/services/finance_service.dart';
import 'package:kara_app/screens/transactions/widgets/transaction_detail_modal.dart';
import 'package:kara_app/screens/transactions/widgets/transaction_entry_tile.dart';
import 'package:kara_app/screens/transactions/widgets/transaction_fab.dart';
import 'package:kara_app/screens/transactions/widgets/transaction_input_sheet.dart';
import 'package:kara_app/widgets/app_sheet_frame.dart';

void main() {
  testWidgets('Peringkat qty tidak mengubah urutan omzet dan detail bisa dibuka', (tester) async {
    final products = [
      for (var i = 1; i <= 4; i++)
        ProductSalesSummary(name: 'Kopi $i', qty: i, omzet: 100000 - i * 1000, hpp: 10000),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: ProductSalesSection(products: products)),
        ),
      ),
    );
    expect(products.first.name, 'Kopi 1');
    expect(find.text('Kopi 1'), findsNothing);
    expect(
      tester.getTopLeft(find.text('Kopi 4')).dy,
      lessThan(tester.getTopLeft(find.text('Kopi 3')).dy),
    );
    expect(find.text('4 terjual'), findsOneWidget);
    expect(find.text('Rp 96.000'), findsOneWidget);
    await tester.tap(find.text('Kopi 4'));
    await tester.pumpAndSettle();
    expect(find.text('HPP Rp 10.000'), findsOneWidget);
    await tester.tap(find.textContaining('Lihat semua'));
    await tester.pumpAndSettle();
    expect(find.text('Kopi 1'), findsOneWidget);
  });

  testWidgets('Pilihan transaksi tetap terjangkau saat rotasi dan teks diperbesar', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 667);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: Scaffold(
          floatingActionButton: TransactionFab(onSaved: (_) => fail('Belum ada transaksi')),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Tambah transaksi'));
    await tester.pumpAndSettle();
    final close = find.byTooltip('Tutup');
    for (final size in [const Size(375, 667), const Size(667, 375), const Size(1024, 768)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      for (final type in TransactionType.values) {
        expect(find.text(type.label).hitTestable(), findsOneWidget);
      }
    }
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(find.byType(TransactionInputSheet), findsNothing);
    expect(find.text('Pemasukan'), findsNothing);

    tester.view.physicalSize = const Size(320, 568);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Tambah transaksi'));
    await tester.pumpAndSettle();
    final owner = find.text('Penarikan Owner');
    await tester.ensureVisible(owner);
    await tester.pumpAndSettle();
    await tester.tap(owner);
    await tester.pumpAndSettle();
    final form = tester.widget<TransactionInputSheet>(find.byType(TransactionInputSheet));
    expect(form.type, TransactionType.ownerWithdrawal);
  });

  test('Kas awal negatif tidak memiliki titik setelah tanda minus', () {
    expect(ThousandSeparatorFormatter.format('-125000'), '-125.000');
  });

  testWidgets('Admin bisa membedakan dua kantong tunai dan GoPay', (tester) async {
    var method = CashAccount.business;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => TransactionAccountPicker(
              selected: method,
              onChanged: (value) => setState(() => method = value),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Bank'), findsNothing);
    await tester.tap(find.text('Kas GoPay'));
    await tester.pumpAndSettle();
    expect(method, CashAccount.gopay);
    await tester.tap(find.text('Kas Kasir'));
    await tester.pumpAndSettle();
    expect(method, CashAccount.cashier);
    await tester.tap(find.text('Kas Tunai'));
    expect(method, CashAccount.business);
  });

  testWidgets('Riwayat Bank tetap terbaca dan kembali dari dialog tidak membatalkan transaksi', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    final date = DateTime(2026, 1, 5);
    final tx = AppTransaction(
      id: 'lama',
      type: TransactionType.ownerWithdrawal,
      amount: 125000,
      description: 'Penarikan pribadi',
      paymentMethod: PaymentMethodTx.bank,
      transactionDate: date,
      businessDate: date,
      createdAt: date,
      updatedAt: date,
    );
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(1.4)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TransactionEntryTile(
              entry: TransactionEntry(tx),
              onTap: () => AppSheetFrame.show<void>(
                context,
                (_) => TransactionDetailModal(tx: tx, onCancelled: () => fail('Dibatalkan')),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Bank'), findsOneWidget);
    await tester.tap(find.text('-Rp 125.000'));
    await tester.pumpAndSettle();
    final sheet = find.byType(TransactionDetailModal);
    expect(find.descendant(of: sheet, matching: find.text('Bank')), findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.text('-Rp 125.000')), findsOneWidget);
    await tester.tap(find.text('Batalkan Transaksi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kembali'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(sheet, findsOneWidget);
  });
}
