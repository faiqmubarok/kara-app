import 'package:flutter/material.dart';

import '../../helpers/date_helper.dart' show todayBusinessDate;
import '../../models/order.dart';
import '../../providers/session_provider.dart';
import '../../services/order_service.dart';
import '../../services/excel_export_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/product_item_card.dart' show formatIdr;

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  final _now = todayBusinessDate();

  // Filter bulan: default bulan ini
  late int _selectedYear;
  late int _selectedMonth;

  // Filter status (cashier tab transaksi)
  OrderStatus? _statusFilter; // null = semua

  bool _isAdmin = false;

  @override
  void initState() {
    super.initState();
    _selectedYear = _now.year;
    _selectedMonth = _now.month;
    _tabCtrl = TabController(length: 2, vsync: this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final admin = SessionScope.of(context).user?.can('view_reports') ?? false;
    if (admin != _isAdmin) setState(() => _isAdmin = admin);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isAdmin) return _buildAdminView();
    return _buildCashierView();
  }

  // ── Cashier View ──────────────────────────────────────────────────────────

  Widget _buildCashierView() {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: Text('Pesanan', style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
            ),

            const SizedBox(height: 16),

            // Filter bulan
            _MonthFilterBar(
              year: _selectedYear,
              month: _selectedMonth,
              onChanged: (y, m) => setState(() {
                _selectedYear = y;
                _selectedMonth = m;
              }),
            ),

            const SizedBox(height: 12),

            // Filter status
            _StatusFilterBar(
              selected: _statusFilter,
              onChanged: (s) => setState(() => _statusFilter = s),
            ),

            const SizedBox(height: 8),

            // List
            Expanded(
              child: _OrderList(
                year: _selectedYear,
                month: _selectedMonth,
                statusFilter: _statusFilter,
                isAdmin: false,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Admin View ────────────────────────────────────────────────────────────

  Widget _buildAdminView() {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            // Header + tab
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Pesanan',
                      style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
                    ),
                  ),
                  // Export button (di tab Keuangan)
                  if (_tabCtrl.index == 1)
                    AppIconButton(
                      icon: Icons.download_rounded,
                      variant: AppButtonVariant.outline,
                      size: AppButtonSize.sm,
                      onPressed: () => _showExportSheet(),
                    ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Filter bulan
            _MonthFilterBar(
              year: _selectedYear,
              month: _selectedMonth,
              onChanged: (y, m) => setState(() {
                _selectedYear = y;
                _selectedMonth = m;
              }),
            ),

            const SizedBox(height: 8),

            // Tabs
            TabBar(
              controller: _tabCtrl,
              labelColor: AppColors.primary,
              unselectedLabelColor: AppColors.subtle,
              indicatorColor: AppColors.primary,
              indicatorSize: TabBarIndicatorSize.label,
              labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
              onTap: (_) => setState(() {}),
              tabs: const [
                Tab(text: 'Transaksi'),
                Tab(text: 'Keuangan'),
              ],
            ),

            Expanded(
              child: TabBarView(
                controller: _tabCtrl,
                children: [
                  // Tab Transaksi
                  Column(
                    children: [
                      const SizedBox(height: 8),
                      _StatusFilterBar(
                        selected: _statusFilter,
                        onChanged: (s) => setState(() => _statusFilter = s),
                      ),
                      Expanded(
                        child: _OrderList(
                          year: _selectedYear,
                          month: _selectedMonth,
                          statusFilter: _statusFilter,
                          isAdmin: true,
                        ),
                      ),
                    ],
                  ),

                  // Tab Keuangan
                  _FinanceTab(year: _selectedYear, month: _selectedMonth),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showExportSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ExportSheet(currentYear: _selectedYear, currentMonth: _selectedMonth),
    );
  }
}

// ─── Month Filter Bar ─────────────────────────────────────────────────────────

class _MonthFilterBar extends StatelessWidget {
  final int year;
  final int month;
  final void Function(int year, int month) onChanged;

  static const _months = [
    '',
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  const _MonthFilterBar({required this.year, required this.month, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final now = todayBusinessDate();
    // Tampilkan 12 bulan ke belakang + bulan ini
    final months = <(int y, int m)>[];
    var y = now.year;
    var m = now.month;
    for (var i = 0; i < 13; i++) {
      months.insert(0, (y, m));
      m--;
      if (m < 1) {
        m = 12;
        y--;
      }
    }

    return SizedBox(
      height: 36,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: months.length,
        itemBuilder: (_, i) {
          final (my, mm) = months[i];
          final active = my == year && mm == month;
          final label = my == now.year ? _months[mm] : '${_months[mm]} $my';
          return GestureDetector(
            onTap: () => onChanged(my, mm),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: active ? AppColors.primary : AppColors.card,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: active ? AppColors.primary : AppColors.border),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  color: active ? Colors.white : AppColors.onBackground,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ─── Status Filter Bar ────────────────────────────────────────────────────────

class _StatusFilterBar extends StatelessWidget {
  final OrderStatus? selected;
  final void Function(OrderStatus?) onChanged;

  const _StatusFilterBar({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final options = <(String, OrderStatus?)>[
      ('Semua', null),
      ('Diproses', OrderStatus.processing),
      ('Selesai', OrderStatus.completed),
      ('Dibatalkan', OrderStatus.cancelled),
    ];

    return SizedBox(
      height: 32,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: options.length,
        itemBuilder: (_, i) {
          final (label, status) = options[i];
          final active = selected == status;
          return GestureDetector(
            onTap: () => onChanged(status),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: active
                    ? (status == null ? AppColors.primary : status.bgColor)
                    : AppColors.card,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: active
                      ? (status == null ? AppColors.primary : status.color)
                      : AppColors.border,
                ),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  color: active ? (status == null ? Colors.white : status.color) : AppColors.subtle,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ─── Order List ───────────────────────────────────────────────────────────────

class _OrderList extends StatefulWidget {
  final int year;
  final int month;
  final OrderStatus? statusFilter;
  final bool isAdmin;

  const _OrderList({
    required this.year,
    required this.month,
    required this.statusFilter,
    required this.isAdmin,
  });

  @override
  State<_OrderList> createState() => _OrderListState();
}

class _OrderListState extends State<_OrderList> {
  List<Order> _orders = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_OrderList old) {
    super.didUpdateWidget(old);
    if (old.year != widget.year ||
        old.month != widget.month ||
        old.statusFilter != widget.statusFilter) {
      _load();
    }
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await OrderService.fetchByMonth(
        widget.year,
        widget.month,
        status: widget.statusFilter,
      );
      if (mounted) setState(() => _orders = data);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return _buildError();
    if (_orders.isEmpty) return _buildEmpty();

    // Group by date
    final grouped = <String, List<Order>>{};
    for (final o in _orders) {
      final key = _dateKey(o.createdAt);
      grouped.putIfAbsent(key, () => []).add(o);
    }

    final dateKeys = grouped.keys.toList();

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        itemCount: dateKeys.length,
        itemBuilder: (_, i) {
          final key = dateKeys[i];
          final dayOrders = grouped[key]!;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(
                  key,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.subtle,
                  ),
                ),
              ),
              ...dayOrders.map(
                (o) => _OrderTile(order: o, isAdmin: widget.isAdmin, onStatusChanged: _load),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildEmpty() => Center(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.receipt_long_outlined, size: 60, color: AppColors.border),
        const SizedBox(height: 12),
        const Text('Belum ada pesanan', style: TextStyle(fontSize: 15, color: AppColors.subtle)),
      ],
    ),
  );

  Widget _buildError() => Center(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.error_outline, size: 48, color: AppColors.border),
        const SizedBox(height: 12),
        const Text('Gagal memuat pesanan', style: TextStyle(fontSize: 15, color: AppColors.subtle)),
        const SizedBox(height: 20),
        AppButton(label: 'Coba Lagi', size: AppButtonSize.md, isFullWidth: false, onPressed: _load),
      ],
    ),
  );

  String _dateKey(DateTime d) {
    const days = ['', 'Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
    const months = [
      '',
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    return '${days[d.weekday]}, ${d.day} ${months[d.month]} ${d.year}';
  }
}

// ─── Order Tile ───────────────────────────────────────────────────────────────

class _OrderTile extends StatelessWidget {
  final Order order;
  final bool isAdmin;
  final VoidCallback onStatusChanged;

  const _OrderTile({required this.order, required this.isAdmin, required this.onStatusChanged});

  @override
  Widget build(BuildContext context) {
    final o = order;
    return GestureDetector(
      onTap: () => _showDetail(context),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        o.orderNumber,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          if (o.customerName != null) o.customerName!,
                          if (o.tableNumber != null) o.tableNumber!,
                          '${o.items.fold<int>(0, (s, i) => s + i.quantity)} item',
                        ].join(' · '),
                        style: const TextStyle(fontSize: 12, color: AppColors.subtle),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      formatIdr(o.total),
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    _StatusBadge(status: o.status),
                  ],
                ),
              ],
            ),

            // Tombol aksi hanya untuk processing dan bukan admin
            if (o.status == OrderStatus.processing && !isAdmin) ...[
              const SizedBox(height: 10),
              const Divider(height: 1),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      label: 'Batalkan',
                      variant: AppButtonVariant.danger,
                      size: AppButtonSize.sm,
                      onPressed: () => _confirmAction(context, cancel: true),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AppButton(
                      label: 'Selesai',
                      variant: AppButtonVariant.success,
                      size: AppButtonSize.sm,
                      onPressed: () => _confirmAction(context, cancel: false),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _confirmAction(BuildContext context, {required bool cancel}) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: AppColors.card,
        title: Text(
          cancel ? 'Batalkan Pesanan?' : 'Selesaikan Pesanan?',
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        content: Text(
          cancel
              ? 'Pesanan ${order.orderNumber} akan dibatalkan. Tindakan ini tidak bisa diubah.'
              : 'Pesanan ${order.orderNumber} akan ditandai selesai. Tindakan ini tidak bisa diubah.',
          style: const TextStyle(fontSize: 14, color: AppColors.subtle),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Kembali', style: TextStyle(color: AppColors.subtle)),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(dialogCtx);
              try {
                if (cancel) {
                  await OrderService.cancel(order.id);
                } else {
                  await OrderService.complete(order.id);
                }
                onStatusChanged();
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Gagal: ${e.toString()}'),
                      backgroundColor: const Color(0xFFB91C1C),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              }
            },
            child: Text(
              cancel ? 'Ya, Batalkan' : 'Ya, Selesai',
              style: TextStyle(
                color: cancel ? const Color(0xFFB91C1C) : Colors.green.shade700,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showDetail(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _OrderDetailSheet(order: order),
    );
  }
}

// ─── Status Badge ─────────────────────────────────────────────────────────────

class _StatusBadge extends StatelessWidget {
  final OrderStatus status;
  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: status.bgColor, borderRadius: BorderRadius.circular(6)),
      child: Text(
        status.label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: status.color),
      ),
    );
  }
}

// ─── Order Detail Sheet ───────────────────────────────────────────────────────

class _OrderDetailSheet extends StatelessWidget {
  final Order order;
  const _OrderDetailSheet({required this.order});

  @override
  Widget build(BuildContext context) {
    final o = order;
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Header
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      o.orderNumber,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _formatDateTime(o.createdAt),
                      style: const TextStyle(fontSize: 12, color: AppColors.subtle),
                    ),
                  ],
                ),
              ),
              _StatusBadge(status: o.status),
            ],
          ),

          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 16),

          // Items
          ...o.items.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${item.quantity}×',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.subtle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.productName, style: const TextStyle(fontSize: 13)),
                        if (item.variantSummary != null)
                          Text(
                            item.variantSummary!,
                            style: const TextStyle(fontSize: 11, color: AppColors.subtle),
                          ),
                        if (item.addonSummary != null)
                          Text(
                            item.addonSummary!,
                            style: const TextStyle(fontSize: 11, color: AppColors.subtle),
                          ),
                      ],
                    ),
                  ),
                  Text(
                    formatIdr(item.subtotal),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ),
          ),

          const Divider(height: 24),

          // Summary
          if (o.discountAmount > 0) ...[
            _summaryRow('Subtotal', formatIdr(o.subtotal)),
            const SizedBox(height: 6),
            _summaryRow(
              'Diskon${o.promoName != null ? ' (${o.promoName})' : ''}',
              '-${formatIdr(o.discountAmount)}',
              valueColor: Colors.green.shade700,
            ),
            const SizedBox(height: 6),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Total', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
              Text(
                formatIdr(o.total),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ],
          ),

          const SizedBox(height: 10),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                o.paymentMethod.label,
                style: const TextStyle(fontSize: 13, color: AppColors.subtle),
              ),
              if (o.cashTendered != null) ...[
                Text(
                  'Bayar ${formatIdr(o.cashTendered!)} · Kembalian ${formatIdr(o.changeAmount ?? 0)}',
                  style: const TextStyle(fontSize: 12, color: AppColors.subtle),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value, {Color? valueColor}) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Text(label, style: const TextStyle(fontSize: 13, color: AppColors.subtle)),
      Text(
        value,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: valueColor ?? AppColors.onBackground,
        ),
      ),
    ],
  );

  String _formatDateTime(DateTime d) {
    final time = '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    return '${d.day}/${d.month}/${d.year} $time';
  }
}

// ─── Finance Tab ──────────────────────────────────────────────────────────────

class _FinanceTab extends StatefulWidget {
  final int year;
  final int month;
  const _FinanceTab({required this.year, required this.month});

  @override
  State<_FinanceTab> createState() => _FinanceTabState();
}

class _FinanceTabState extends State<_FinanceTab> {
  FinancialSummary? _summary;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_FinanceTab old) {
    super.didUpdateWidget(old);
    if (old.year != widget.year || old.month != widget.month) _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final s = await OrderService.getMonthSummary(widget.year, widget.month);
      if (mounted) setState(() => _summary = s);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final s = _summary;
    if (s == null) return const SizedBox.shrink();

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          // ── Metric cards ─────────────────────────────────────────
          _MetricGrid(summary: s),

          const SizedBox(height: 24),

          // ── Pengeluaran ───────────────────────────────────────────
          _FinanceSection(
            title: 'Pengeluaran',
            total: s.totalExpenses,
            entries: s.expenses
                .map(
                  (e) => _FinanceEntry(
                    date: e.expenseDate,
                    description: e.description,
                    amount: e.amount,
                    isExpense: true,
                    onDelete: () async {
                      await OrderService.deleteExpense(e.id);
                      _load();
                    },
                  ),
                )
                .toList(),
            onAdd: () => _showEntrySheet(isExpense: true),
            quickLabels: const ['Bahan Baku', 'Gaji', 'Listrik', 'Sewa', 'Lain-lain'],
          ),

          const SizedBox(height: 20),

          // ── Pemasukan Lain ────────────────────────────────────────
          _FinanceSection(
            title: 'Pemasukan Lain',
            total: s.totalOtherIncomes,
            entries: s.incomes
                .map(
                  (i) => _FinanceEntry(
                    date: i.incomeDate,
                    description: i.description,
                    amount: i.amount,
                    isExpense: false,
                    onDelete: () async {
                      await OrderService.deleteIncome(i.id);
                      _load();
                    },
                  ),
                )
                .toList(),
            onAdd: () => _showEntrySheet(isExpense: false),
            quickLabels: const ['Modal', 'Titipan', 'Lain-lain'],
          ),
        ],
      ),
    );
  }

  void _showEntrySheet({required bool isExpense}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _EntrySheet(
        isExpense: isExpense,
        onSave: (amount, desc) async {
          final now = DateTime(widget.year, widget.month, DateTime.now().day);
          if (isExpense) {
            await OrderService.createExpense(
              Expense(id: '', amount: amount, description: desc, expenseDate: now, createdAt: now),
            );
          } else {
            await OrderService.createIncome(
              Income(id: '', amount: amount, description: desc, incomeDate: now, createdAt: now),
            );
          }
          _load();
        },
      ),
    );
  }
}

// ─── Metric Grid ──────────────────────────────────────────────────────────────

class _MetricGrid extends StatelessWidget {
  final FinancialSummary summary;
  const _MetricGrid({required this.summary});

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final metrics = [
      (
        'Total Penjualan',
        formatIdr(s.revenue),
        '${s.orderCount} transaksi',
        const Color(0xFF1C1C1E),
        Colors.white,
      ),
      (
        'Gross Profit',
        formatIdr(s.grossProfit),
        'Margin ${s.grossMargin.toStringAsFixed(1)}%',
        const Color(0xFF16A34A),
        Colors.white,
      ),
      (
        'Net Profit',
        formatIdr(s.netProfit),
        'Setelah pengeluaran',
        const Color(0xFF2563EB),
        Colors.white,
      ),
      (
        'Saldo Kas',
        formatIdr(s.cashBalance),
        'Dana tersedia',
        const Color(0xFF7C3AED),
        Colors.white,
      ),
      (
        'Avg Order',
        formatIdr(s.avgOrderValue),
        'Per transaksi',
        AppColors.card,
        AppColors.onBackground,
      ),
      ('HPP Total', formatIdr(s.totalCost), 'Modal produk', AppColors.card, AppColors.onBackground),
    ];

    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.6,
      children: metrics.map((m) {
        final (title, value, sub, bg, fg) = m;
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(16),
            border: bg == AppColors.card ? Border.all(color: AppColors.border) : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 11,
                  color: fg.withOpacity(0.65),
                  fontWeight: FontWeight.w500,
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: fg),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(sub, style: TextStyle(fontSize: 10, color: fg.withOpacity(0.6))),
                ],
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}

// ─── Finance Section ──────────────────────────────────────────────────────────

class _FinanceSection extends StatelessWidget {
  final String title;
  final double total;
  final List<_FinanceEntry> entries;
  final VoidCallback onAdd;
  final List<String> quickLabels;

  const _FinanceSection({
    required this.title,
    required this.total,
    required this.entries,
    required this.onAdd,
    required this.quickLabels,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  Text(
                    'Total: ${formatIdr(total)}',
                    style: const TextStyle(fontSize: 12, color: AppColors.subtle),
                  ),
                ],
              ),
            ),
            AppIconButton(
              icon: Icons.add,
              variant: AppButtonVariant.outline,
              size: AppButtonSize.sm,
              onPressed: onAdd,
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (entries.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Text(
              'Belum ada $title',
              style: const TextStyle(fontSize: 13, color: AppColors.subtle),
            ),
          )
        else
          ...entries,
      ],
    );
  }
}

class _FinanceEntry extends StatelessWidget {
  final DateTime date;
  final String description;
  final double amount;
  final bool isExpense;
  final VoidCallback onDelete;

  const _FinanceEntry({
    required this.date,
    required this.description,
    required this.amount,
    required this.isExpense,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  description,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                ),
                Text(
                  '${date.day}/${date.month}/${date.year}',
                  style: const TextStyle(fontSize: 11, color: AppColors.subtle),
                ),
              ],
            ),
          ),
          Text(
            formatIdr(amount),
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: isExpense ? const Color(0xFFDC2626) : const Color(0xFF16A34A),
            ),
          ),
          const SizedBox(width: 8),
          AppIconButton(
            icon: Icons.delete_outline_rounded,
            variant: AppButtonVariant.danger,
            size: AppButtonSize.xs,
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}

// ─── Entry Sheet (tambah pengeluaran/pemasukan) ───────────────────────────────

class _EntrySheet extends StatefulWidget {
  final bool isExpense;
  final Future<void> Function(double amount, String desc) onSave;

  const _EntrySheet({required this.isExpense, required this.onSave});

  @override
  State<_EntrySheet> createState() => _EntrySheetState();
}

class _EntrySheetState extends State<_EntrySheet> {
  final _amountCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  bool _saving = false;

  static const _expenseQuick = ['Bahan Baku', 'Gaji', 'Listrik', 'Sewa', 'Lain-lain'];
  static const _incomeQuick = ['Modal', 'Titipan', 'Lain-lain'];

  @override
  void dispose() {
    _amountCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = double.tryParse(_amountCtrl.text.replaceAll('.', '')) ?? 0;
    final desc = _descCtrl.text.trim();
    if (amount <= 0 || desc.isEmpty) return;

    setState(() => _saving = true);
    try {
      await widget.onSave(amount, desc);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menyimpan: ${e.toString()}'),
            backgroundColor: const Color(0xFFB91C1C),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final quickLabels = widget.isExpense ? _expenseQuick : _incomeQuick;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(20, 20, 20, 24 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 20),

          Text(
            widget.isExpense ? 'Tambah Pengeluaran' : 'Tambah Pemasukan',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),

          const SizedBox(height: 20),

          // Quick labels
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: quickLabels.map((l) {
              return GestureDetector(
                onTap: () => setState(() => _descCtrl.text = l),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: _descCtrl.text == l ? AppColors.primary : AppColors.background,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: _descCtrl.text == l ? AppColors.primary : AppColors.border,
                    ),
                  ),
                  child: Text(
                    l,
                    style: TextStyle(
                      fontSize: 13,
                      color: _descCtrl.text == l ? Colors.white : AppColors.onBackground,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),

          const SizedBox(height: 16),

          // Description
          TextField(
            controller: _descCtrl,
            decoration: InputDecoration(
              labelText: 'Keterangan',
              hintText: 'cth. Beli tepung terigu',
              filled: true,
              fillColor: AppColors.background,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
              ),
            ),
            onChanged: (_) => setState(() {}),
          ),

          const SizedBox(height: 12),

          // Amount
          TextField(
            controller: _amountCtrl,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Nominal',
              prefixText: 'Rp ',
              filled: true,
              fillColor: AppColors.background,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
              ),
            ),
          ),

          const SizedBox(height: 20),

          AppButton(
            label: widget.isExpense ? 'Simpan Pengeluaran' : 'Simpan Pemasukan',
            isLoading: _saving,
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
    );
  }
}

// ─── Export Sheet ─────────────────────────────────────────────────────────────

class _ExportSheet extends StatefulWidget {
  final int currentYear;
  final int currentMonth;

  const _ExportSheet({required this.currentYear, required this.currentMonth});

  @override
  State<_ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends State<_ExportSheet> {
  late int _fromYear;
  late int _fromMonth;
  late int _toYear;
  late int _toMonth;
  bool _exporting = false;

  static const _months = [
    '',
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  @override
  void initState() {
    super.initState();
    _fromYear = widget.currentYear;
    _fromMonth = widget.currentMonth;
    _toYear = widget.currentYear;
    _toMonth = widget.currentMonth;
  }

  Future<void> _export() async {
    setState(() => _exporting = true);
    try {
      await ExcelExportService.exportAndShare(
        fromYear: _fromYear,
        fromMonth: _fromMonth,
        toYear: _toYear,
        toMonth: _toMonth,
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal export: ${e.toString()}'),
            backgroundColor: const Color(0xFFB91C1C),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 20),

          const Text(
            'Export ke Excel',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),

          const SizedBox(height: 6),

          const Text(
            'Pilih rentang bulan untuk diekspor',
            style: TextStyle(fontSize: 13, color: AppColors.subtle),
          ),

          const SizedBox(height: 20),

          Row(
            children: [
              Expanded(
                child: _MonthPicker(
                  label: 'Dari',
                  year: _fromYear,
                  month: _fromMonth,
                  onChanged: (y, m) => setState(() {
                    _fromYear = y;
                    _fromMonth = m;
                  }),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _MonthPicker(
                  label: 'Sampai',
                  year: _toYear,
                  month: _toMonth,
                  onChanged: (y, m) => setState(() {
                    _toYear = y;
                    _toMonth = m;
                  }),
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          Text(
            '${_months[_fromMonth]} $_fromYear → ${_months[_toMonth]} $_toYear',
            style: const TextStyle(fontSize: 12, color: AppColors.subtle),
          ),

          const SizedBox(height: 20),

          AppButton(
            label: 'Download Excel',
            prefixIcon: Icons.download_rounded,
            isLoading: _exporting,
            onPressed: _exporting ? null : _export,
          ),
        ],
      ),
    );
  }
}

class _MonthPicker extends StatelessWidget {
  final String label;
  final int year;
  final int month;
  final void Function(int y, int m) onChanged;

  static const _months = [
    '',
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  const _MonthPicker({
    required this.label,
    required this.year,
    required this.month,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.subtle,
          ),
        ),
        const SizedBox(height: 6),
        GestureDetector(
          onTap: () async {
            // Simple year+month picker via dialog
            await _pickYearMonth(context);
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                const Icon(Icons.calendar_month_outlined, size: 16, color: AppColors.subtle),
                const SizedBox(width: 8),
                Text('${_months[month]} $year', style: const TextStyle(fontSize: 14)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _pickYearMonth(BuildContext context) async {
    final now = DateTime.now();
    // Build list of last 24 months
    final options = <(int y, int m)>[];
    var y = now.year;
    var m = now.month;
    for (var i = 0; i < 24; i++) {
      options.insert(0, (y, m));
      m--;
      if (m < 1) {
        m = 12;
        y--;
      }
    }

    await showDialog(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text('Pilih $label'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        children: options.map((opt) {
          final (oy, om) = opt;
          final isSelected = oy == year && om == month;
          return SimpleDialogOption(
            onPressed: () {
              onChanged(oy, om);
              Navigator.pop(ctx);
            },
            child: Text(
              '${_months[om]} $oy',
              style: TextStyle(
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w400,
                color: isSelected ? AppColors.primary : AppColors.onBackground,
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
