import 'package:flutter/material.dart';

import '../../helpers/date_helper.dart';
import '../../models/order.dart';
import '../../services/order_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_chip.dart';
import '../../widgets/app_sheet_frame.dart';
import '../transactions/cash_movements_screen.dart';
import '../transactions/widgets/period_bar.dart';
import '../transactions/widgets/report_section_card.dart';
import '../transactions/widgets/transaction_entry_tile.dart';
import 'widgets/cashier_report_sheet.dart';
import 'widgets/order_entry_tile.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> with BusinessDayListener {
  static const _filters = [
    (label: 'Semua', icon: Icons.receipt_long_outlined),
    (label: 'Diproses', icon: Icons.schedule_rounded),
    (label: 'Selesai', icon: Icons.check_circle_outline_rounded),
    (label: 'Dibatalkan', icon: Icons.cancel_outlined),
  ];
  DateTime _date = todayBusinessDate();
  DateTime? _pending;
  OrderStatus? _status;
  List<Order> _orders = [];
  bool _loading = true;
  bool _failed = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void onBusinessDayChanged(DateTime previous, DateTime today) {
    if (_date == previous) _select(today);
  }

  Future<void> _load({bool refresh = false}) async {
    if (!mounted) return;
    final request = ++_request;
    setState(() {
      _loading = _loading || !refresh || _failed;
      _failed = false;
    });
    try {
      final orders = await OrderService.fetchByBusinessDate(_date);
      if (!mounted || request != _request) return;
      setState(() {
        _orders = orders;
        _loading = false;
      });
    } catch (_) {
      if (mounted && request == _request) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
      return;
    }
    if (_date == todayBusinessDate()) {
      try {
        final pending = await OrderService.pendingBefore(_date);
        if (!mounted || request != _request) return;
        setState(() => _pending = pending != null && pending.isBefore(_date) ? pending : null);
      } catch (_) {
        // Kegagalan pengingat tidak menghalangi kasir memproses pesanan hari ini.
      }
    }
  }

  void _select(DateTime day, {OrderStatus? status}) {
    _date = day;
    _pending = null;
    _status = status;
    _load();
  }

  Future<void> _pickDate() async {
    final day = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: todayBusinessDate(),
      currentDate: todayBusinessDate(),
    );
    if (mounted && day != null) _select(day);
  }

  @override
  Widget build(BuildContext context) {
    final today = todayBusinessDate();
    final current = today == _date;
    final prev = DateUtils.addDaysToDate(_date, -1);
    final next = DateUtils.addDaysToDate(_date, 1);
    final label = current
        ? 'Hari ini'
        : next == today
        ? 'Kemarin'
        : formatBusinessDateShort(_date);
    final orders = _orders.where((o) => _status == null || o.status == _status).toList();
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => _load(refresh: true),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            const Text(
                              'Pesanan',
                              style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
                            ),
                            TextButton.icon(
                              icon: const Icon(Icons.account_balance_wallet_outlined),
                              label: const Text('Mutasi Kas'),
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => CashMovementsScreen(date: _date, cashier: true),
                                ),
                              ),
                            ),
                            if (!current)
                              TextButton(
                                onPressed: () => _select(today),
                                child: const Text('Hari ini'),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          IconButton(
                            tooltip: 'Hari sebelumnya',
                            onPressed: prev.isBefore(DateTime(2020)) ? null : () => _select(prev),
                            icon: const Icon(Icons.chevron_left),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: TransactionDateField(onTap: _pickDate, child: Text(label)),
                          ),
                          const SizedBox(width: 4),
                          IconButton(
                            tooltip: 'Hari berikutnya',
                            onPressed: current ? null : () => _select(next),
                            icon: const Icon(Icons.chevron_right),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      AppChipRow(
                        options: _filters,
                        selectedIndex: (_status?.index ?? -1) + 1,
                        onChanged: (i) =>
                            setState(() => _status = i == 0 ? null : OrderStatus.values[i - 1]),
                      ),
                      const SizedBox(height: 12),
                      if (_pending case final day?)
                        TextButton.icon(
                          onPressed: () => _select(day, status: OrderStatus.processing),
                          icon: const Icon(Icons.schedule, color: AppColors.warningText),
                          label: Text(
                            'Ada pesanan belum selesai • ${formatBusinessDateShort(day)}',
                          ),
                        ),
                      SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              formatBusinessDate(_date),
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                            ),
                            TextButton(
                              onPressed: () => AppSheetFrame.show<void>(
                                context,
                                (_) => CashierReportSheet(date: _date),
                              ),
                              child: const Text('Laporan'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_loading)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: EntryListSkeleton(orders: true),
                  ),
                )
              else if (_failed || orders.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: _failed
                          ? ReportLoadState('Gagal memuat pesanan', onRetry: _load)
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.receipt_long_outlined,
                                  size: 56,
                                  color: AppColors.border,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  _status == null
                                      ? (current
                                            ? 'Belum ada pesanan hari ini'
                                            : 'Tidak ada pesanan')
                                      : 'Tidak ada pesanan ${_status!.label.toLowerCase()}',
                                ),
                                if (_status != null)
                                  TextButton(
                                    onPressed: () => setState(() => _status = null),
                                    child: const Text('Tampilkan semua'),
                                  ),
                              ],
                            ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  sliver: SliverList.builder(
                    itemCount: orders.length,
                    itemBuilder: (_, i) => OrderEntryTile(
                      key: ValueKey(orders[i].id),
                      order: orders[i],
                      onChanged: () => _load(refresh: true),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
