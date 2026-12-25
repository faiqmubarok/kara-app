import 'package:flutter/material.dart';

// =============================================================================
// Enums
// =============================================================================

enum TransactionType {
  income,
  expense,
  ownerWithdrawal;

  String get value => switch (this) {
    TransactionType.income => 'income',
    TransactionType.expense => 'expense',
    TransactionType.ownerWithdrawal => 'owner_withdrawal',
  };

  String get label => switch (this) {
    TransactionType.income => 'Pemasukan',
    TransactionType.expense => 'Pengeluaran',
    TransactionType.ownerWithdrawal => 'Penarikan Owner',
  };

  /// Apakah transaksi ini menambah saldo (+) atau mengurangi (-)
  bool get isCredit => this == TransactionType.income;

  Color get color => switch (this) {
    TransactionType.income => const Color(0xFF16A34A), // hijau
    TransactionType.expense => const Color(0xFFDC2626), // merah
    TransactionType.ownerWithdrawal => const Color(0xFF7C3AED), // ungu
  };

  Color get bgColor => switch (this) {
    TransactionType.income => const Color(0xFFF0FDF4),
    TransactionType.expense => const Color(0xFFFEF2F2),
    TransactionType.ownerWithdrawal => const Color(0xFFF5F3FF),
  };

  IconData get icon => switch (this) {
    TransactionType.income => Icons.arrow_downward_rounded,
    TransactionType.expense => Icons.arrow_upward_rounded,
    TransactionType.ownerWithdrawal => Icons.account_balance_wallet_outlined,
  };

  static TransactionType fromValue(String value) => switch (value) {
    'income' => TransactionType.income,
    'expense' => TransactionType.expense,
    'owner_withdrawal' => TransactionType.ownerWithdrawal,
    _ => TransactionType.expense,
  };
}

enum CashCategory {
  materials('Bahan Baku'),
  rent('Sewa Tempat'),
  electricity('Listrik'),
  salaries('Gaji'),
  internet('Internet'),
  gas('Gas'),
  operations('Operasional'),
  fee('Biaya Admin'),
  otherExpense('Lainnya'),
  asset('Pembelian Aset'),
  tax('Pajak'),
  capital('Modal', TransactionType.income),
  sponsorship('Sponsor', TransactionType.income),
  partnership('Kerja Sama', TransactionType.income),
  otherIncome('Pendapatan Lain', TransactionType.income);

  const CashCategory(this.label, [this.type = TransactionType.expense]);
  final String label;
  final TransactionType type;

  static CashCategory? parse(TransactionType type, String? raw) {
    final name = raw?.trim().toLowerCase();
    if (name == null) return null;
    if (type == TransactionType.expense && name == 'stok') return materials;
    if (type == TransactionType.income && name == 'modal awal') return capital;
    return values.where((c) => c.type == type && c.label.toLowerCase() == name).firstOrNull;
  }
}

enum PaymentMethodTx {
  cash,
  qris,
  bank;

  String get value => switch (this) {
    PaymentMethodTx.cash => 'cash',
    PaymentMethodTx.qris => 'qris',
    PaymentMethodTx.bank => 'bank',
  };

  String get label => switch (this) {
    PaymentMethodTx.cash => 'Tunai',
    PaymentMethodTx.qris => 'QRIS / GoPay',
    PaymentMethodTx.bank => 'Bank',
  };

  String get emoji => switch (this) {
    PaymentMethodTx.cash => '💵',
    PaymentMethodTx.qris => '📱',
    PaymentMethodTx.bank => '🏦',
  };

  IconData get icon => switch (this) {
    PaymentMethodTx.cash => Icons.payments_outlined,
    PaymentMethodTx.qris => Icons.qr_code_scanner_rounded,
    PaymentMethodTx.bank => Icons.account_balance_outlined,
  };

  static PaymentMethodTx fromValue(String value) => switch (value) {
    'cash' => PaymentMethodTx.cash,
    'qris' => PaymentMethodTx.qris,
    'bank' => PaymentMethodTx.bank,
    _ => PaymentMethodTx.cash,
  };
}

// =============================================================================
// Transaction Model
// =============================================================================

class AppTransaction {
  final String id;
  final TransactionType type;
  final double amount;
  final String description;
  final PaymentMethodTx paymentMethod;
  final DateTime transactionDate;
  final DateTime businessDate;
  final String? createdBy;
  final String? actor, accountCode, reviewStatus, category, feeFor;
  CashCategory? get classification =>
      feeFor != null ? CashCategory.fee : CashCategory.parse(type, category);
  String get creator => actor ?? createdBy ?? 'Tidak tercatat';
  String get reviewLabel => switch (reviewStatus) {
    'verified' => 'Terverifikasi',
    'needs_correction' => 'Perlu koreksi',
    _ => 'Belum diverifikasi',
  };

  /// null = tidak di-soft-delete, non-null = dibatalkan
  final DateTime? deletedAt;
  final String? cancelledReason;

  final DateTime createdAt;
  final DateTime updatedAt;

  const AppTransaction({
    required this.id,
    required this.type,
    required this.amount,
    required this.description,
    required this.paymentMethod,
    required this.transactionDate,
    required this.businessDate,
    this.createdBy,
    this.actor,
    this.accountCode,
    this.reviewStatus,
    this.category,
    this.feeFor,
    this.deletedAt,
    this.cancelledReason,
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isCancelled => deletedAt != null;
  bool get isActive => deletedAt == null;

  /// Nilai signed: income = +amount, expense/withdrawal = -amount
  double get signedAmount => type.isCredit ? amount : -amount;

  factory AppTransaction.fromJson(Map<String, dynamic> j) => AppTransaction(
    id: j['id'] as String,
    type: TransactionType.fromValue(j['transaction_type'] as String),
    amount: (j['amount'] as num).toDouble(),
    description: j['description'] as String,
    paymentMethod: PaymentMethodTx.fromValue(j['payment_method'] as String),
    transactionDate: DateTime.parse(j['transaction_date'] as String),
    businessDate: DateTime.parse(j['business_date'] as String),
    createdBy: j['created_by'] as String?,
    actor: j['actor'],
    accountCode: j['account_code'],
    reviewStatus: j['review_status'],
    category: j['category'],
    feeFor: j['fee_for'],
    deletedAt: j['deleted_at'] != null ? DateTime.parse(j['deleted_at'] as String) : null,
    cancelledReason: j['cancelled_reason'] as String?,
    createdAt: DateTime.parse(j['created_at'] as String),
    updatedAt: DateTime.parse(j['updated_at'] as String),
  );

  Map<String, dynamic> toInsertJson() => {
    'transaction_type': type.value,
    'amount': amount,
    'description': description,
    'payment_method': paymentMethod.value,
    'transaction_date': transactionDate.toIso8601String().split('T').first,
    'business_date': businessDate.toIso8601String().split('T').first,
  };

  AppTransaction copyWith({DateTime? deletedAt, String? cancelledReason}) => AppTransaction(
    id: id,
    type: type,
    amount: amount,
    description: description,
    paymentMethod: paymentMethod,
    transactionDate: transactionDate,
    businessDate: businessDate,
    createdBy: createdBy,
    actor: actor,
    accountCode: accountCode,
    reviewStatus: reviewStatus,
    category: category,
    feeFor: feeFor,
    deletedAt: deletedAt ?? this.deletedAt,
    cancelledReason: cancelledReason ?? this.cancelledReason,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );
}
