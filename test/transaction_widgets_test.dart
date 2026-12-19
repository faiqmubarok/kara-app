import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kara_app/helpers/thousand_separator_formatter.dart';
import 'package:kara_app/models/timeline_entry.dart';
import 'package:kara_app/models/transaction.dart';
import 'package:kara_app/screens/transactions/widgets/transaction_detail_modal.dart';
import 'package:kara_app/screens/transactions/widgets/transaction_entry_tile.dart';
import 'package:kara_app/screens/transactions/widgets/transaction_input_sheet.dart';
import 'package:kara_app/widgets/app_sheet_frame.dart';

void main() {
  test('Kas awal negatif tidak memiliki titik setelah tanda minus', () {
    expect(ThousandSeparatorFormatter.format('-125000'), '-125.000');
  });

  testWidgets('Metode transaksi baru hanya Tunai dan QRIS / GoPay', (tester) async {
    var method = PaymentMethodTx.cash;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => TransactionMethodPicker(
              selected: method,
              onChanged: (value) => setState(() => method = value),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Bank'), findsNothing);
    await tester.tap(find.text('QRIS / GoPay'));
    await tester.pumpAndSettle();
    expect(method, PaymentMethodTx.qris);
    await tester.tap(find.text('Tunai'));
    await tester.pumpAndSettle();
    expect(method, PaymentMethodTx.cash);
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
