import 'package:flutter/material.dart';

import '../../helpers/date_helper.dart';
import '../../models/order.dart';
import '../../models/timeline_entry.dart';
import '../../services/order_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_chip.dart';
import '../../widgets/app_sheet_frame.dart';
import '../transactions/widgets/period_bar.dart';
import '../transactions/widgets/report_section_card.dart';
import 'widgets/cashier_report_sheet.dart';
import 'widgets/order_entry_tile.dart';

/// Tab kasir. Admin menggunakan TransactionsScreen dari MainNavigation.
class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  static const _filters = [
    (label: 'Semua', icon: Icons.receipt_long_outlined),
    (label: 'Diproses', icon: Icons.schedule_rounded),
    (label: 'Selesai', icon: Icons.check_circle_outline_rounded),
    (label: 'Dibatalkan', icon: Icons.cancel_outlined),
  ];
  DateTime _month = todayBusinessDate();
  OrderStatus? _status;
  List<(DateTime, List<TimelineEntry>)> _days = [];
  bool _loading = true;
  bool _failed = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool refresh = false}) async {
    if (!mounted) return;
    final request = ++_request;
    setState(() {
      _loading = !refresh || _days.isEmpty;
      _failed = false;
    });
    try {
      final orders = await OrderService.fetchByMonth(_month.year, _month.month, status: _status);
      if (!mounted || request != _request) return;
      setState(() {
        _days = groupByDate(orders.map(OrderEntry.new).toList());
        _loading = false;
      });
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _filter(int index) {
    final next = index == 0 ? null : OrderStatus.values[index - 1];
    if (_status == next) return;
    _status = next;
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final today = todayBusinessDate();
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Pesanan',
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  MonthDropdown(
                    year: _month.year,
                    month: _month.month,
                    months: List.generate(13, (i) {
                      final d = DateTime(today.year, today.month - i);
                      return (d.year, d.month);
                    }),
                    onChanged: (year, month) {
                      _month = DateTime(year, month);
                      _load();
                    },
                  ),
                  const SizedBox(height: 12),
                  AppChipRow(
                    options: _filters,
                    selectedIndex: (_status?.index ?? -1) + 1,
                    onChanged: _filter,
                  ),
                ],
              ),
            ),
            Expanded(child: _list()),
          ],
        ),
      ),
    );
  }

  Widget _list() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_failed) {
      return Center(
        child: SingleChildScrollView(
          child: ReportLoadState('Gagal memuat pesanan', onRetry: _load),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(refresh: true),
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        itemCount: _days.isEmpty ? 1 : _days.length,
        itemBuilder: (context, index) {
          if (_days.isEmpty) return _empty();
          final (date, entries) = _days[index];
          return Column(
            children: [
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  spacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      formatBusinessDate(date),
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                    AppButton(
                      label: 'Laporan',
                      size: AppButtonSize.sm,
                      variant: AppButtonVariant.ghost,
                      isFullWidth: false,
                      onPressed: () =>
                          AppSheetFrame.show<void>(context, (_) => CashierReportSheet(date: date)),
                    ),
                  ],
                ),
              ),
              for (final entry in entries.whereType<OrderEntry>())
                OrderEntryTile(
                  key: ValueKey(entry.order.id),
                  order: entry.order,
                  onChanged: () => _load(refresh: true),
                ),
              const SizedBox(height: 8),
            ],
          );
        },
      ),
    );
  }

  Widget _empty() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 64),
    child: Column(
      children: [
        const Icon(Icons.receipt_long_outlined, size: 60, color: AppColors.border),
        const SizedBox(height: 12),
        Text(
          _status == null
              ? 'Belum ada pesanan'
              : 'Tidak ada pesanan ${_status!.label.toLowerCase()}',
          style: const TextStyle(fontSize: 15, color: AppColors.primaryLight),
        ),
        const SizedBox(height: 4),
        Text(monthLabel(_month.year, _month.month)),
         const SizedBox(height: 20),
        if (_status != null)
          AppButton(
            label: 'Tampilkan Semua',
            size: AppButtonSize.sm,
            variant: AppButtonVariant.outline,
            isFullWidth: false,
            onPressed: () =>_filter(0)
          ),
      ],
    ),
  );
}
