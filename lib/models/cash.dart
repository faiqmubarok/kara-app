import 'transaction.dart';

enum CashAccount {
  cashier('cashier_cash', 'Kas Kasir', PaymentMethodTx.cash),
  business('business_cash', 'Kas Tunai', PaymentMethodTx.cash),
  gopay('gopay', 'Kas GoPay', PaymentMethodTx.qris),
  bank('bank', 'Bank (lama)', PaymentMethodTx.bank);

  const CashAccount(this.code, this.label, this.method);
  final String code;
  final String label;
  final PaymentMethodTx method;
  static const active = [cashier, business, gopay];
  static CashAccount parse(String code) => values.firstWhere((v) => v.code == code);
  static CashAccount forTransaction(AppTransaction tx) {
    if (tx.accountCode case final code?) return parse(code);
    return switch (tx.paymentMethod) {
      PaymentMethodTx.cash => cashier,
      PaymentMethodTx.qris => gopay,
      PaymentMethodTx.bank => bank,
    };
  }

  static Map<CashAccount, double> balances(Map<String, dynamic> data) => {
    for (final entry in data.entries) parse(entry.key): (entry.value as num).toDouble(),
  };
}

class CashTransfer {
  final String id, actor;
  final String? notes;
  final CashAccount source;
  final CashAccount destination;
  final double amount, fee;
  final DateTime businessDate, createdAt;

  CashTransfer.fromJson(Map<String, dynamic> j)
    : id = j['id'],
      actor = j['actor'],
      notes = j['notes'],
      source = CashAccount.parse(j['source']),
      destination = CashAccount.parse(j['destination']),
      amount = (j['amount'] as num).toDouble(),
      fee = (j['fee'] as num).toDouble(),
      businessDate = DateTime.parse(j['business_date']),
      createdAt = DateTime.parse(j['resolved_at'] ?? j['created_at']);

  String get label => '${source.label} → ${destination.label}';
  double effect(PaymentMethodTx? method) {
    return (destination.method == method ? amount : 0.0) - (source.method == method ? amount : 0.0);
  }
}
