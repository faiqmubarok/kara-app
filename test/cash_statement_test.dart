import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kara_app/models/cash.dart';
import 'package:kara_app/models/cash_statement.dart';
import 'package:kara_app/models/transaction.dart';
import 'package:kara_app/screens/transactions/widgets/cash_day_card.dart';
import 'package:kara_app/theme/app_theme.dart';

void main() {
  const first = '2026-12-01';
  const last = '2026-12-05';
  const time = '2026-12-05T19:30:00Z'; // 02.30 WIB tanggal 6, masih hari bisnis tanggal 5.
  Map<String, dynamic> row(String date, String account, String description, int amount) => {
    'business_date': date,
    'created_at': date == last ? time : '${date}T05:00:00Z',
    'account': account,
    'description': description,
    'amount': amount,
  };

  final data = MonthlyMovements.fromJson({
    'opening': {'cashier_cash': 100000, 'business_cash': 0, 'gopay': 50000, 'bank': 17500},
    'balances': {'cashier_cash': 9000000, 'business_cash': 0, 'gopay': 0, 'bank': 17500},
    'history': [
      {...row(last, 'cashier_cash', 'Pindah Kas', -200000), 'destination': 'business_cash'},
      row(last, 'cashier_cash', 'Biaya admin', -2500),
      row(last, 'business_cash', 'Penarikan owner', -150000),
      {
        ...row(last, 'cashier_cash', 'Penjualan mesin', 50000),
        'transaction': {
          'id': 'manual',
          'transaction_type': 'income',
          'payment_method': 'cash',
          'description': 'Penjualan mesin',
          'amount': 50000,
          'business_date': last,
          'transaction_date': last,
          'created_at': time,
          'updated_at': time,
        },
      },
      for (var i = 0; i < 100; i++)
        row(last, i.isEven ? 'gopay' : 'cashier_cash', 'Penjualan #$i', i.isEven ? 12000 : 10000),
      row(first, 'cashier_cash', 'Penjualan #101', 30000),
    ],
  });

  test('Saldo berjalan mengikuti hari bisnis termasuk jeda dan saldo Bank lama', () {
    final all = data.statement(null);
    expect(all.balance, 9017500);
    expect(all.days.map((d) => d.date.day), [5, 1]);
    final day = all.days.first;
    expect(all.days.last.opening, 167500);
    expect(all.days.last.closing, 197500);
    expect(day.opening, all.days.last.closing);
    expect(day.sales[PaymentMethodTx.cash], (count: 50, total: 500000.0));
    expect(day.sales[PaymentMethodTx.qris], (count: 50, total: 600000.0));
    expect(day.details.map((m) => m.description), [
      'Pindah Kas',
      'Biaya admin',
      'Penarikan owner',
      'Penjualan mesin',
    ]);
    expect(day.incoming, 1150000);
    expect(day.outgoing, 152500);
    expect(day.closing, 1195000);
    expect(day.closing, all.closing);
  });

  test('Transfer netral di Semua, satu sisi per kantong, biaya hanya di sumber', () {
    final drawer = data.statement(CashAccount.cashier).days.first;
    final cash = data.statement(CashAccount.business).days.single;
    final gopay = data.statement(CashAccount.gopay).days.single;
    expect(drawer.sales.keys, [PaymentMethodTx.cash]);
    expect(drawer.outgoing, 202500);
    expect(drawer.closing, 477500);
    expect(cash.sales, isEmpty);
    expect(cash.incoming, 200000);
    expect(cash.change, 50000);
    expect(gopay.sales.keys, [PaymentMethodTx.qris]);
    expect(gopay.closing, 650000);
    expect(drawer.change + cash.change + gopay.change, data.statement(null).days.first.change);
  });

  testWidgets('100 pesanan jadi dua baris dan detail pemasukan tetap dapat dibuka', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 667);
    addTearDown(tester.view.reset);
    AppTransaction? selected;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2), disableAnimations: true),
          child: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: CashDayCard(
                day: data.statement(null).days.first,
                filter: null,
                onTransaction: (tx) => selected = tx,
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Penjualan Tunai'), findsOneWidget);
    expect(find.text('Penjualan QRIS'), findsOneWidget);
    expect(find.text('50 pesanan'), findsNWidgets(2));
    expect(find.text('+Rp 500.000'), findsOneWidget);
    expect(find.text('+Rp 600.000'), findsOneWidget);
    expect(find.text('Rp 200.000'), findsOneWidget);
    expect(find.text('Rp 1.195.000'), findsOneWidget);
    tester.view.physicalSize = const Size(667, 375);
    await tester.pumpAndSettle();
    final manual = find.text('Penjualan mesin');
    await tester.ensureVisible(manual);
    await tester.tap(manual);
    expect(selected?.id, 'manual');
  });
}
