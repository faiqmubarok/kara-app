import 'package:flutter/material.dart';

import '../helpers/date_helper.dart';

// ─── Enums ────────────────────────────────────────────────────────────────────

enum OrderStatus { processing, completed, cancelled }

extension OrderStatusX on OrderStatus {
  String get label {
    switch (this) {
      case OrderStatus.processing:
        return 'Diproses';
      case OrderStatus.completed:
        return 'Selesai';
      case OrderStatus.cancelled:
        return 'Dibatalkan';
    }
  }

  Color get color {
    switch (this) {
      case OrderStatus.processing:
        return const Color(0xFFF59E0B);
      case OrderStatus.completed:
        return const Color(0xFF16A34A);
      case OrderStatus.cancelled:
        return const Color(0xFFDC2626);
    }
  }

  Color get bgColor {
    switch (this) {
      case OrderStatus.processing:
        return const Color(0xFFFFFBEB);
      case OrderStatus.completed:
        return const Color(0xFFF0FDF4);
      case OrderStatus.cancelled:
        return const Color(0xFFFEF2F2);
    }
  }

  bool get isFinal => this == OrderStatus.completed || this == OrderStatus.cancelled;
}

enum PaymentMethodType { cash, qris }

extension PaymentMethodTypeX on PaymentMethodType {
  String get label => this == PaymentMethodType.cash ? 'Tunai' : 'QRIS';
}

// ─── Order Item (snapshot) ────────────────────────────────────────────────────

class OrderItem {
  final String productId;
  final String productName;
  final String? variantSummary;
  final String? addonSummary;
  final int quantity;
  final double unitPrice; // harga jual saat transaksi
  final double unitCost; // harga modal saat transaksi
  final double subtotal; // harga varian × jumlah, ditambah seluruh add-on
  final double? discountAmount; // null untuk pesanan sebelum diskon per item
  final double costTotal; // unitCost × quantity

  const OrderItem({
    required this.productId,
    required this.productName,
    this.variantSummary,
    this.addonSummary,
    required this.quantity,
    required this.unitPrice,
    required this.unitCost,
    required this.subtotal,
    this.discountAmount,
    required this.costTotal,
  });

  factory OrderItem.fromJson(Map<String, dynamic> j) => OrderItem(
    productId: j['product_id'] as String,
    productName: j['product_name'] as String,
    variantSummary: j['variant_summary'] as String?,
    addonSummary: j['addon_summary'] as String?,
    quantity: (j['quantity'] as num).toInt(),
    unitPrice: (j['unit_price'] as num).toDouble(),
    unitCost: (j['unit_cost'] as num?)?.toDouble() ?? 0,
    subtotal: (j['subtotal'] as num).toDouble(),
    discountAmount: (j['discount_amount'] as num?)?.toDouble(),
    costTotal: (j['cost_total'] as num?)?.toDouble() ?? 0,
  );

  Map<String, dynamic> toJson() => {
    'product_id': productId,
    'product_name': productName,
    'variant_summary': variantSummary,
    'addon_summary': addonSummary,
    'quantity': quantity,
    'unit_price': unitPrice,
    'unit_cost': unitCost,
    'subtotal': subtotal,
    if (discountAmount != null) 'discount_amount': discountAmount,
    'cost_total': costTotal,
  };
}

// ─── Order ────────────────────────────────────────────────────────────────────

class Order {
  final String id;
  final String orderNumber;
  final String? cashierId;
  final String? cashierName;
  final String? customerName;
  final String? tableNumber;
  final OrderStatus status;
  final List<OrderItem> items;
  final double subtotal;
  final double discountAmount;
  final String? promoId;
  final String? promoName;
  final double total;
  final PaymentMethodType paymentMethod;
  final double? cashTendered;
  final double? changeAmount;
  final String? notes;
  final DateTime createdAt;
  final DateTime? completedAt;
  final DateTime? cancelledAt;

  /// Tanggal bisnis WIB (cut-off 06:00). Nullable untuk kompatibilitas data lama.
  final DateTime? businessDate;

  DateTime get salesDate => businessDate ?? getBusinessDate(createdAt.toUtc());

  const Order({
    required this.id,
    required this.orderNumber,
    this.cashierId,
    this.cashierName,
    this.customerName,
    this.tableNumber,
    required this.status,
    required this.items,
    required this.subtotal,
    this.discountAmount = 0,
    this.promoId,
    this.promoName,
    required this.total,
    required this.paymentMethod,
    this.cashTendered,
    this.changeAmount,
    this.notes,
    required this.createdAt,
    this.completedAt,
    this.cancelledAt,
    this.businessDate,
  });

  /// Total HPP order ini
  double get totalCost => items.fold(0, (s, i) => s + i.costTotal);

  /// Gross profit order ini
  double get grossProfit => total - totalCost;

  bool get hasItemDiscounts {
    var net = 0.0;
    for (final item in items) {
      final discount = item.discountAmount;
      if (discount == null || discount < 0 || discount > item.subtotal) return false;
      net += item.subtotal - discount;
    }
    return (net - total).abs() < 0.005;
  }

  factory Order.fromJson(Map<String, dynamic> j) => Order(
    id: j['id'] as String,
    orderNumber: j['order_number'] as String,
    cashierId: j['cashier_id'] as String?,
    cashierName: j['cashier_name'] as String?,
    customerName: j['customer_name'] as String?,
    tableNumber: j['table_number'] as String?,
    status: _parseStatus(j['status'] as String),
    items: (j['items'] as List? ?? []).map((e) => OrderItem.fromJson(e)).toList(),
    subtotal: (j['subtotal'] as num).toDouble(),
    discountAmount: (j['discount_amount'] as num?)?.toDouble() ?? 0,
    promoId: j['promo_id'] as String?,
    promoName: j['promo_name'] as String?,
    total: (j['total'] as num).toDouble(),
    paymentMethod: (j['payment_method'] as String?) == 'qris'
        ? PaymentMethodType.qris
        : PaymentMethodType.cash,
    cashTendered: (j['cash_tendered'] as num?)?.toDouble(),
    changeAmount: (j['change_amount'] as num?)?.toDouble(),
    notes: j['notes'] as String?,
    createdAt: DateTime.parse(j['created_at'] as String),
    completedAt: j['completed_at'] != null ? DateTime.parse(j['completed_at'] as String) : null,
    cancelledAt: j['cancelled_at'] != null ? DateTime.parse(j['cancelled_at'] as String) : null,
    businessDate: j['business_date'] != null ? DateTime.parse(j['business_date'] as String) : null,
  );

  static OrderStatus _parseStatus(String s) {
    switch (s) {
      case 'completed':
        return OrderStatus.completed;
      case 'cancelled':
        return OrderStatus.cancelled;
      default:
        return OrderStatus.processing;
    }
  }
}

// ─── Expense ──────────────────────────────────────────────────────────────────

class Expense {
  final String id;
  final String? cashierId;
  final double amount;
  final String description;
  final DateTime expenseDate;
  final DateTime createdAt;

  const Expense({
    required this.id,
    this.cashierId,
    required this.amount,
    required this.description,
    required this.expenseDate,
    required this.createdAt,
  });

  factory Expense.fromJson(Map<String, dynamic> j) => Expense(
    id: j['id'] as String,
    cashierId: j['cashier_id'] as String?,
    amount: (j['amount'] as num).toDouble(),
    description: j['description'] as String,
    expenseDate: DateTime.parse(j['expense_date'] as String),
    createdAt: DateTime.parse(j['created_at'] as String),
  );

  /// Buat Expense dari row tabel `transactions` (setelah migration Fase 1).
  factory Expense.fromTransactionJson(Map<String, dynamic> j) => Expense(
    id: j['id'] as String,
    cashierId: j['created_by'] as String?,
    amount: (j['amount'] as num).toDouble(),
    description: j['description'] as String,
    expenseDate: DateTime.parse((j['transaction_date'] ?? j['business_date']) as String),
    createdAt: DateTime.parse(j['created_at'] as String),
  );

  Map<String, dynamic> toJson() => {
    'amount': amount,
    'description': description,
    'expense_date': expenseDate.toIso8601String(),
  };
}

// ─── Income ───────────────────────────────────────────────────────────────────

class Income {
  final String id;
  final String? cashierId;
  final double amount;
  final String description;
  final DateTime incomeDate;
  final DateTime createdAt;

  const Income({
    required this.id,
    this.cashierId,
    required this.amount,
    required this.description,
    required this.incomeDate,
    required this.createdAt,
  });

  factory Income.fromJson(Map<String, dynamic> j) => Income(
    id: j['id'] as String,
    cashierId: j['cashier_id'] as String?,
    amount: (j['amount'] as num).toDouble(),
    description: j['description'] as String,
    incomeDate: DateTime.parse(j['income_date'] as String),
    createdAt: DateTime.parse(j['created_at'] as String),
  );

  /// Buat Income dari row tabel `transactions` (setelah migration Fase 1).
  factory Income.fromTransactionJson(Map<String, dynamic> j) => Income(
    id: j['id'] as String,
    cashierId: j['created_by'] as String?,
    amount: (j['amount'] as num).toDouble(),
    description: j['description'] as String,
    incomeDate: DateTime.parse((j['transaction_date'] ?? j['business_date']) as String),
    createdAt: DateTime.parse(j['created_at'] as String),
  );

  Map<String, dynamic> toJson() => {
    'amount': amount,
    'description': description,
    'income_date': incomeDate.toIso8601String(),
  };
}
