import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/date_helper.dart';
import '../models/cart_item.dart';
import '../models/order.dart';
import '../models/promo.dart';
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

  static Future<List<Order>> fetchByMonth(int year, int month, {OrderStatus? status}) async {
    final from = '$year-${month.toString().padLeft(2, '0')}-01';
    final lastDay = DateTime(year, month + 1, 0).day;
    final to = '$year-${month.toString().padLeft(2, '0')}-${lastDay.toString().padLeft(2, '0')}';

    const pageSize = 500;
    final orders = <Order>[];
    while (true) {
      var query = _sb.from('orders').select().gte('business_date', from).lte('business_date', to);
      if (status != null) query = query.eq('status', status.name);
      final data = await query.order('created_at', ascending: false).order('id')
          .range(orders.length, orders.length + pageSize - 1);
      orders.addAll(data.map(Order.fromJson));
      if (data.length < pageSize) break;
    }

    return orders;
  }

  // ── Fetch by business date (untuk laporan harian) ────────────────────────

  /// Ambil semua order dalam 1 hari bisnis. Status bisa difilter.
  static Future<List<Order>> fetchByBusinessDate(
    DateTime businessDate, {
    OrderStatus? status,
  }) async {
    final dateStr = _dateOnly(businessDate);
    final data = await _sb
        .from('orders')
        .select()
        .eq('business_date', dateStr)
        .order('created_at', ascending: false);

    var orders = (data as List).map((e) => Order.fromJson(e)).toList();
    if (status != null) {
      orders = orders.where((o) => o.status == status).toList();
    }
    return orders;
  }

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
  // Setelah migration Fase 1, gunakan TransactionService.fetchByBusinessMonth()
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

  // ── Report summary ────────────────────────────────────────────────────────

  static Future<FinancialSummary> getMonthSummary(int year, int month) async {
    final results = await Future.wait([
      fetchByMonth(year, month, status: OrderStatus.completed),
      fetchExpenses(year, month),
      fetchIncomes(year, month),
    ]);

    final orders = results[0] as List<Order>;
    final expenses = results[1] as List<Expense>;
    final incomes = results[2] as List<Income>;

    return FinancialSummary(
      year: year,
      month: month,
      orders: orders,
      expenses: expenses,
      incomes: incomes,
    );
  }

  // ── All-time summary (untuk tab keuangan admin) ──────────────────────────

  /// Ambil semua bulan yang punya order, lalu hitung summary per bulan.
  /// Dipakai di tab Keuangan admin yang menampilkan keseluruhan data.
  static Future<List<FinancialSummary>> getAllSummaries() async {
    // Ambil business_date order yang ada, group by year-month
    final data = await _sb
        .from('orders')
        .select('business_date')
        .order('business_date', ascending: false);

    final seen = <String>{};
    final months = <(int, int)>[];
    for (final row in (data as List)) {
      final raw = row['business_date'] as String?;
      if (raw == null) continue;
      final d = DateTime.parse(raw);
      final key = '${d.year}-${d.month}';
      if (seen.add(key)) months.add((d.year, d.month));
    }

    if (months.isEmpty) return [];

    return Future.wait(months.map((m) => getMonthSummary(m.$1, m.$2)));
  }

  /// Ambil bulan-bulan yang punya data (order/expense/income) —
  /// untuk membangun dropdown select bulan.
  static Future<List<(int year, int month)>> fetchAvailableMonths() async {
    final data = await _sb
        .from('orders')
        .select('business_date')
        .order('business_date', ascending: false);

    final seen = <String>{};
    final months = <(int, int)>[];

    // Selalu masukkan bulan ini
    final now = todayBusinessDate();
    seen.add('${now.year}-${now.month}');
    months.add((now.year, now.month));

    for (final row in (data as List)) {
      final raw = row['business_date'] as String?;
      if (raw == null) continue;
      final d = DateTime.parse(raw);
      final key = '${d.year}-${d.month}';
      if (seen.add(key)) months.add((d.year, d.month));
    }

    return months;
  }

  static String _generateOrderNumber() {
    final now = DateTime.now();
    final date =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    final time = '${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
    return '#$date-$time';
  }

  static String _dateOnly(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
}

// ─── Financial Summary ────────────────────────────────────────────────────────

class FinancialSummary {
  final int year;
  final int month;
  final List<Order> orders;
  final List<Expense> expenses;
  final List<Income> incomes;

  const FinancialSummary({
    required this.year,
    required this.month,
    required this.orders,
    required this.expenses,
    required this.incomes,
  });

  int get orderCount => orders.length;

  double get revenue => orders.fold(0, (s, o) => s + o.total);

  double get totalCost => orders.fold(0, (s, o) => s + o.totalCost);

  double get grossProfit => revenue - totalCost;

  double get grossMargin => revenue > 0 ? (grossProfit / revenue) * 100 : 0;

  double get totalExpenses => expenses.fold(0, (s, e) => s + e.amount);

  double get totalOtherIncomes => incomes.fold(0, (s, i) => s + i.amount);

  double get netProfit => grossProfit - totalExpenses + totalOtherIncomes;

  double get cashBalance => revenue + totalOtherIncomes - totalExpenses;

  double get avgOrderValue => orderCount > 0 ? revenue / orderCount : 0;
}
