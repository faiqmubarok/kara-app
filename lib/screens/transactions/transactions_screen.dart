import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';

import '../../helpers/date_helper.dart';
import '../../models/order.dart';
import '../../models/timeline_entry.dart';
import '../../models/transaction.dart';
import '../../services/finance_service.dart';
import '../../services/pdf_export_service.dart';
import '../../services/transaction_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_chip.dart';
import '../../widgets/app_sheet_frame.dart';
import 'finance_tab.dart';
import 'widgets/daily_report_modal.dart';
import 'widgets/order_detail_sheet.dart';
import 'widgets/period_bar.dart';
import 'widgets/report_section_card.dart';
import 'widgets/transaction_detail_modal.dart';
import 'widgets/transaction_entry_tile.dart';
import 'widgets/transaction_fab.dart';

class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen>
    with SingleTickerProviderStateMixin, BusinessDayListener {
  static const _tabs = [
    (label: 'Transaksi', icon: Icons.receipt_long_outlined),
    (label: 'Keuangan', icon: Icons.insights_outlined),
  ];
  late final TabController _tabCtrl;
  int _shown = 0;
  PeriodStats? _stats;
  FinancialReport? _report;
  Map<PaymentMethodTx, double>? _position;
  bool _loadingBalance = false;
  bool _exporting = false;
  DateTime _month = todayBusinessDate().copyWith(day: 1);
  DateTime? _previous;
  final _expanded = <DateTime>{todayBusinessDate()};
  List<(DateTime, List<TimelineEntry>)> _grouped = [];
  bool _loading = true;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: _tabs.length, vsync: this);
    _tabCtrl.animation!.addListener(() {
      final i = _tabCtrl.animation!.value.round();
      if (i == _shown) return;
      setState(() => _shown = i);
      if (i == 1) _loadBalance();
    });
    _load();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadBalance({bool refresh = false}) async {
    final stats = _stats;
    if (_loading || stats == null || _loadingBalance || (!refresh && _position != null)) return;
    setState(() => _loadingBalance = true);
    FinancialReport? report;
    Map<PaymentMethodTx, double>? position;
    try {
      final today = todayBusinessDate();
      if (stats.to == today) {
        report = await FinanceService.reportFor(stats);
        position = report.closing;
      } else {
        position = await FinanceService.balancesThrough(today);
      }
    } catch (_) {
      // Tampilkan tombol coba lagi, jangan anggap saldo sebelumnya nol.
    }
    if (mounted && stats == _stats) {
      setState(() {
        _report = report;
        _position = position;
        _loadingBalance = false;
      });
    }
  }

  Future<void> _export() async {
    final stats = _stats;
    if (stats == null || _exporting) return;
    setState(() => _exporting = true);
    try {
      final origin = Offset.zero & MediaQuery.sizeOf(context);
      final report = _report ?? await FinanceService.reportFor(stats);
      await PdfExportService.export(report, shareOrigin: origin);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ekspor gagal. Periksa koneksi dan coba lagi.')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Widget _monthBar() {
    final label = monthLabel(_month.year, _month.month);
    final filter = TransactionDateField(
      onTap: _exporting ? null : _pick,
      child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: _shown == 0
          ? filter
          : PeriodBar(
              filter: filter,
              exporting: _exporting,
              exportLabel: 'Ekspor PDF • $label',
              onExport: _loading || _stats == null ? null : _export,
            ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    body: SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: Text('Transaksi', style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: AppChipRow(options: _tabs, selectedIndex: _shown, onChanged: _tabCtrl.animateTo),
          ),
          _monthBar(),
          Expanded(
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.mouse,
                  PointerDeviceKind.stylus,
                  PointerDeviceKind.trackpad,
                },
              ),
              child: TabBarView(
                controller: _tabCtrl,
                children: [
                  _timeline(),
                  FinanceTab(
                    key: ValueKey(_month),
                    stats: _stats,
                    position: _position,
                    loading: _loading && _stats == null,
                    loadingPosition: _loading || _loadingBalance,
                    onRefresh: () => _load(refresh: true),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );

  @override
  void onBusinessDayChanged(DateTime previous, DateTime today) {
    if (DateUtils.isSameMonth(_month, previous)) {
      _select(today);
    } else {
      _position = null;
      if (_shown == 1) _loadBalance();
    }
  }

  Future<void> _load({bool refresh = false}) async {
    if (!mounted) return;
    final request = ++_request;
    setState(() {
      _loading = true;
      if (!refresh) {
        _stats = null;
        _report = null;
        _position = null;
        _grouped = [];
      }
      _loadingBalance = false;
    });
    try {
      final today = todayBusinessDate();
      final last = DateTime(_month.year, _month.month + 1, 0);
      final stats = await FinanceService.getPeriodStats(_month, last.isAfter(today) ? today : last);
      if (!mounted || request != _request) return;
      setState(() {
        _stats = stats;
        _report = null;
        if (_shown != 1) _position = null;
        _grouped = groupByDate(buildTimeline(stats.orders, stats.transactions));
        _previous = null;
        _loading = false;
      });
      if (_shown == 1) await _loadBalance(refresh: refresh);
      if (mounted && stats.isEmpty && request == _request) {
        final previous = await TransactionService.previousMonthWithActivity(_month);
        if (mounted && request == _request) {
          setState(() => _previous = previous);
        }
      }
    } catch (_) {
      if (mounted && request == _request) {
        setState(() => _loading = false);
        if (refresh && _stats != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Gagal memperbarui transaksi.'),
              action: SnackBarAction(label: 'Coba Lagi', onPressed: () => _load(refresh: true)),
            ),
          );
        }
      }
    }
  }

  void _select(DateTime date) {
    _month = DateTime(date.year, date.month);
    _expanded
      ..clear()
      ..add(todayBusinessDate());
    _load();
  }

  Future<void> _pick() async {
    final date = await AppSheetFrame.show<DateTime>(
      context,
      (_) => MonthPickerSheet(selected: _month),
    );
    if (mounted && date != null) _select(date);
  }

  void _onTransactionSaved(DateTime date) {
    if (!mounted) return;
    if (!DateUtils.isSameMonth(_month, date)) _expanded.clear();
    _month = DateTime(date.year, date.month);
    _expanded.add(date);
    _load();
  }

  void _onTapEntry(TimelineEntry entry) => AppSheetFrame.show<void>(
    context,
    (_) => switch (entry) {
      OrderEntry(:final order) => OrderDetailSheet(order: order, onRefresh: _load),
      TransactionEntry(:final tx) => TransactionDetailModal(tx: tx, onCancelled: _load),
    },
  );

  Widget _timeline() {
    final today = todayBusinessDate();
    final current = DateUtils.isSameMonth(_month, today);
    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: () => _load(refresh: true),
          child: ListView.builder(
            key: ValueKey(_month),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
            itemCount: _grouped.isEmpty ? 1 : _grouped.length,
            itemBuilder: (_, i) {
              if (_loading && _stats == null) return const EntryListSkeleton();
              if (_grouped.isEmpty) return _empty(current);
              final (date, entries) = _grouped[i];
              return _DateSection(
                date: date,
                entries: entries,
                expanded: _expanded.contains(date),
                onToggle: () => setState(() {
                  if (!_expanded.remove(date)) _expanded.add(date);
                }),
                onTapEntry: _onTapEntry,
                onReportTap: () =>
                    AppSheetFrame.show<void>(context, (_) => DailyReportModal(businessDate: date)),
              );
            },
          ),
        ),
        Positioned(right: 20, bottom: 16, child: TransactionFab(onSaved: _onTransactionSaved)),
      ],
    );
  }

  Widget _empty(bool current) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 60),
    child: _stats == null
        ? ReportLoadState('Gagal memuat transaksi', onRetry: _load)
        : Column(
            children: [
              const Icon(Icons.receipt_long_outlined, size: 60, color: AppColors.border),
              const SizedBox(height: 12),
              Text(current ? 'Belum ada transaksi bulan ini' : 'Tidak ada transaksi bulan ini'),
              if (current)
                const Text('Transaksi baru akan muncul di sini.', style: TextStyle(fontSize: 13)),
              if (_previous case final date?)
                TextButton(
                  onPressed: () => _select(date),
                  child: Text('Lihat ${monthLabel(date.year, date.month)}'),
                ),
            ],
          ),
  );
}

class _DateSection extends StatelessWidget {
  final DateTime date;
  final List<TimelineEntry> entries;
  final bool expanded;
  final VoidCallback onToggle;
  final ValueChanged<TimelineEntry> onTapEntry;
  final VoidCallback onReportTap;

  const _DateSection({
    required this.date,
    required this.entries,
    required this.expanded,
    required this.onToggle,
    required this.onTapEntry,
    required this.onReportTap,
  });

  @override
  Widget build(BuildContext context) {
    final pending = entries
        .whereType<OrderEntry>()
        .where((e) => e.order.status == OrderStatus.processing)
        .length;
    final soft = AppColors.border.withValues(alpha: 0.35);

    return Column(
      children: [
        Semantics(
          expanded: expanded,
          button: true,
          child: InkWell(
            onTap: onToggle,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          formatBusinessDate(date),
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            Text(
                              '${entries.length} transaksi',
                              style: const TextStyle(fontSize: 12, color: AppColors.primaryLight),
                            ),
                            if (pending > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: soft,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  '$pending diproses',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.primaryLight,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  InkWell(
                    onTap: onReportTap,
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: soft,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.bar_chart_rounded, size: 14, color: AppColors.primaryLight),
                          SizedBox(width: 4),
                          Text(
                            'Laporan',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primaryLight,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  AnimatedRotation(
                    turns: expanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: const Icon(
                      Icons.expand_more_rounded,
                      size: 22,
                      color: AppColors.primaryLight,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (expanded) ...[
          const SizedBox(height: 2),
          for (final entry in entries)
            TransactionEntryTile(entry: entry, onTap: () => onTapEntry(entry)),
        ] else
          Divider(height: 1, thickness: 0.5, color: AppColors.border.withValues(alpha: 0.6)),
      ],
    );
  }
}
