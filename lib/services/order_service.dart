import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/cart_item.dart';
import '../models/order.dart';
import '../models/promo.dart';
import 'business_query.dart';
import 'product_badge_service.dart';

class BusinessDayClosed implements Exception {
  const BusinessDayClosed();
}

/// Supabase SQL (jalankan sekali):
///
/// create table orders (
///   id uuid default gen_random_uuid() primary key,
///   order_number text not null,
///   cashier_id uuid references auth.users,
///   cashier_name text,
///   customer_name text,
///   table_number text,
///   status text not null default 'processing'
///     check (status in ('processing','completed','cancelled')),
///   items jsonb not null default '[]',
///   subtotal numeric not null,
///   discount_amount numeric default 0,
///   promo_id uuid,
///   promo_name text,
///   total numeric not null,
///   payment_method text not null default 'cash'
///     check (payment_method in ('cash','qris')),
///   cash_tendered numeric,
///   change_amount numeric,
///   notes text,
///   created_at timestamptz default now(),
///   completed_at timestamptz,
///   cancelled_at timestamptz
/// );
///
/// create table expenses (
///   id uuid default gen_random_uuid() primary key,
///   cashier_id uuid references auth.users,
///   amount numeric not null,
///   description text not null,
///   expense_date date not null,
///   created_at timestamptz default now()
/// );
///
/// create table incomes (
///   id uuid default gen_random_uuid() primary key,
///   cashier_id uuid references auth.users,
///   amount numeric not null,
///   description text not null,
///   income_date date not null,
///   created_at timestamptz default now()
/// );
///
/// -- RLS: semua authenticated bisa baca, write sesuai role
/// -- (tambahkan sesuai kebutuhan)

class OrderService {
  OrderService._();

  static final _sb = Supabase.instance.client;

  // ── Create order ──────────────────────────────────────────────────────────

  /// Buat order baru dari cart + payment info.
  /// Semua harga di-snapshot saat ini.
  static Future<Order> createOrder({
    required List<CartItem> cartItems,
    required double subtotal,
    required double discountAmount,
    required double total,
    required PaymentMethodType paymentMethod,
    Promo? promo,
    String? customerName,
    String? tableNumber,
    double? cashTendered,
    double? changeAmount,
    String? notes,
  }) async {
    final user = _sb.auth.currentUser;
    final orderNumber = _generateOrderNumber();

    // Build order items snapshot
    final items = cartItems.map((ci) {
      // Harga jual saat ini
      double unitPrice = ci.product.price;
      double unitCost = ci.product.costPrice;

      // Tambah extra dari variant yang dipilih
      for (final v in ci.selectedVariants.values) {
        unitPrice += v.extraPrice;
        unitCost += v.extraCost;
      }

      // Subtotal base (belum termasuk addon)
      double itemSubtotal = unitPrice * ci.quantity;
      double itemCostTotal = unitCost * ci.quantity;

      // Tambah addon
      for (final a in ci.selectedAddOns) {
        itemSubtotal += a.addOn.price * a.quantity;
        itemCostTotal += a.addOn.costPrice * a.quantity;
      }

      // Addon summary
      final addonSummary = ci.selectedAddOns.isNotEmpty
          ? ci.selectedAddOns
                .map((a) => '${a.addOn.name}${a.quantity > 1 ? ' ×${a.quantity}' : ''}')
                .join(', ')
          : null;

      return OrderItem(
        productId: ci.product.id,
        productName: ci.product.name,
        variantSummary: ci.variantSummary.isNotEmpty ? ci.variantSummary : null,
        addonSummary: addonSummary,
        quantity: ci.quantity,
        unitPrice: unitPrice,
        unitCost: unitCost,
        subtotal: itemSubtotal,
        costTotal: itemCostTotal,
      );
    }).toList();

    final payload = {
      'order_number': orderNumber,
      'cashier_id': user?.id,
      'cashier_name': user?.userMetadata?['display_name'] ?? user?.email?.split('@').first,
      'customer_name': customerName,
      'table_number': tableNumber,
      'status': 'processing',
      'items': items.map((i) => i.toJson()).toList(),
      'subtotal': subtotal,
      'discount_amount': discountAmount,
      'promo_id': promo?.id,
      'promo_name': promo?.name,
      'total': total,
      'payment_method': paymentMethod == PaymentMethodType.qris ? 'qris' : 'cash',
      'cash_tendered': cashTendered,
      'change_amount': changeAmount,
      'notes': notes,
      // Tanggal bisnis ditentukan server pada saat insert (06.00 WIB).
    };

    try {
      final data = await _sb.from('orders').insert(payload).select().single();
      return Order.fromJson(data);
    } on PostgrestException catch (error) {
      if (error.message == 'business_day_closed') throw const BusinessDayClosed();
      rethrow;
    }
  }

  // ── Fetch orders ──────────────────────────────────────────────────────────

  static Future<List<Order>> fetchByDateRange(DateTime from, DateTime to, {OrderStatus? status}) =>
      fetchBusinessRows(
        table: 'orders',
        from: from,
        to: to,
        filters: {if (status != null) 'status': status.name},
        parse: Order.fromJson,
      );

  // ── Fetch by business date (untuk laporan harian) ────────────────────────

  /// Ambil semua order dalam 1 hari bisnis. Status bisa difilter.
  static Future<List<Order>> fetchByBusinessDate(DateTime businessDate, {OrderStatus? status}) =>
      fetchByDateRange(businessDate, businessDate, status: status);

  static Future<DateTime?> pendingBefore(DateTime date) =>
      previousActivity('orders', date, status: OrderStatus.processing.name);

  // ── Update status ─────────────────────────────────────────────────────────

  static Future<Order> complete(String id) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final data = await _sb
        .from('orders')
        .update({'status': 'completed', 'completed_at': now})
        .eq('id', id)
        .eq('status', 'processing')
        .select()
        .single();
    ProductBadgeService.invalidate();
    return Order.fromJson(data);
  }

  static Future<Order> cancel(String id) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final data = await _sb
        .from('orders')
        .update({'status': 'cancelled', 'cancelled_at': now})
        .eq('id', id)
        .eq('status', 'processing')
        .select()
        .single();
    return Order.fromJson(data);
  }

  // ── Expenses (LEGACY — tabel expenses_legacy setelah migration) ──────────
  // Setelah migration Fase 1, gunakan TransactionService.fetchByDateRange()
  // Method ini dipertahankan sementara agar screen lama tidak langsung break.

  static Future<List<Expense>> fetchExpenses(int year, int month) async {
    // Coba dari tabel baru (transactions), fallback ke legacy
    try {
      final from = '$year-${month.toString().padLeft(2, '0')}-01';
      final lastDay = DateTime(year, month + 1, 0).day;
      final to = '$year-${month.toString().padLeft(2, '0')}-$lastDay';
      final data = await _sb
          .from('transactions')
          .select()
          .eq('transaction_type', 'expense')
          .gte('business_date', from)
          .lte('business_date', to)
          .filter('deleted_at', 'is', null)
          .order('created_at', ascending: false);
      return (data as List).map((e) => Expense.fromTransactionJson(e)).toList();
    } catch (_) {
      // Fallback ke tabel legacy kalau migration belum dijalankan
      final from = DateTime(year, month, 1);
      final to = DateTime(year, month + 1, 1);
      final data = await _sb
          .from('expenses_legacy')
          .select()
          .gte('expense_date', from.toIso8601String().split('T')[0])
          .lt('expense_date', to.toIso8601String().split('T')[0])
          .order('expense_date', ascending: false);
      return (data as List).map((e) => Expense.fromJson(e)).toList();
    }
  }

  static Future<Expense> createExpense(Expense e) async {
    final user = _sb.auth.currentUser;
    final data = await _sb
        .from('transactions')
        .insert({
          'transaction_type': 'expense',
          'amount': e.amount,
          'description': e.description,
          'payment_method': 'cash',
          'transaction_date': e.expenseDate.toIso8601String().split('T')[0],
          'business_date': e.expenseDate.toIso8601String().split('T')[0],
          'created_by': user?.id,
        })
        .select()
        .single();
    return Expense.fromTransactionJson(data);
  }

  static Future<void> deleteExpense(String id) async {
    // Soft delete di tabel baru
    try {
      await _sb
          .from('transactions')
          .update({'deleted_at': DateTime.now().toIso8601String()})
          .eq('id', id);
    } catch (_) {
      await _sb.from('expenses_legacy').delete().eq('id', id);
    }
  }

  // ── Incomes (LEGACY) ──────────────────────────────────────────────────────

  static Future<List<Income>> fetchIncomes(int year, int month) async {
    try {
      final from = '$year-${month.toString().padLeft(2, '0')}-01';
      final lastDay = DateTime(year, month + 1, 0).day;
      final to = '$year-${month.toString().padLeft(2, '0')}-$lastDay';
      final data = await _sb
          .from('transactions')
          .select()
          .eq('transaction_type', 'income')
          .gte('business_date', from)
          .lte('business_date', to)
          .filter('deleted_at', 'is', null)
          .order('created_at', ascending: false);
      return (data as List).map((e) => Income.fromTransactionJson(e)).toList();
    } catch (_) {
      final from = DateTime(year, month, 1);
      final to = DateTime(year, month + 1, 1);
      final data = await _sb
          .from('incomes_legacy')
          .select()
          .gte('income_date', from.toIso8601String().split('T')[0])
          .lt('income_date', to.toIso8601String().split('T')[0])
          .order('income_date', ascending: false);
      return (data as List).map((e) => Income.fromJson(e)).toList();
    }
  }

  static Future<Income> createIncome(Income i) async {
    final user = _sb.auth.currentUser;
    final data = await _sb
        .from('transactions')
        .insert({
          'transaction_type': 'income',
          'amount': i.amount,
          'description': i.description,
          'payment_method': 'cash',
          'transaction_date': i.incomeDate.toIso8601String().split('T')[0],
          'business_date': i.incomeDate.toIso8601String().split('T')[0],
          'created_by': user?.id,
        })
        .select()
        .single();
    return Income.fromTransactionJson(data);
  }

  static Future<void> deleteIncome(String id) async {
    try {
      await _sb
          .from('transactions')
          .update({'deleted_at': DateTime.now().toIso8601String()})
          .eq('id', id);
    } catch (_) {
      await _sb.from('incomes_legacy').delete().eq('id', id);
    }
  }

  static String _generateOrderNumber() {
    final now = DateTime.now();
    final date =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    final time = '${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
    return '#$date-$time';
  }
}
