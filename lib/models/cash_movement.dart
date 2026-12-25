import 'cash.dart';
import 'transaction.dart';

class CashMovement {
  final DateTime createdAt, businessDate;
  final CashAccount account;
  final CashAccount? destination;
  final String description;
  final double amount;
  final AppTransaction? transaction;

  CashMovement.fromJson(Map<String, dynamic> data)
    : createdAt = DateTime.parse(data['created_at']),
      businessDate = DateTime.parse(data['business_date']),
      account = CashAccount.parse(data['account']),
      destination = data['destination'] == null ? null : CashAccount.parse(data['destination']),
      description = data['description'],
      amount = (data['amount'] as num).toDouble(),
      transaction = data['transaction'] == null
          ? null
          : AppTransaction.fromJson(data['transaction']);

  // RPC bulanan memberi awalan ini pada nomor pesanan. Keterangan transaksi
  // manual bisa sama, tetapi punya objek transaksi atau disamarkan untuk kasir.
  bool get isSale =>
      transaction == null &&
      destination == null &&
      amount >= 0 &&
      description.startsWith('Penjualan ');

  // Transfer admin disimpan satu kali dari sisi sumber. Kasir sudah menerima sisi sendiri.
  double effect(CashAccount? filter) {
    if (destination == null) return amount;
    if (filter == null) return 0;
    return filter == destination ? -amount : amount;
  }
}
