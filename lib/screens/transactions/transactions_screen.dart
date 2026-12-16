import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';

import '../../helpers/date_helper.dart';
import '../../models/order.dart';
import '../../models/timeline_entry.dart';
import '../../models/transaction.dart';
import '../../services/excel_export_service.dart';
import '../../services/order_service.dart';
import '../../services/transaction_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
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
import 'widgets/transaction_input_sheet.dart';

/// Tab screen utama admin/owner: "Transaksi" (timeline) dan "Keuangan".
/// Layout mengikuti halaman Produk: header → chips → konten → FAB.
class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen>
    with SingleTickerProviderStateMixin {
  static const _tabs = [
    (label: 'Transaksi', icon: Icons.receipt_long_outlined),
    (label: 'Keuangan', icon: Icons.insights_outlined),
  ];

  late final TabController _tabCtrl;

  int _shown = 0;

  @override
  void initState() {
    super.initState();

    _tabCtrl = TabController(length: _tabs.length, vsync: this);

    _tabCtrl.animation!.addListener(() {
      final i = _tabCtrl.animation!.value.round();
      if (i != _shown) {
        setState(() => _shown = i);
      }
    });
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: Text('Transaksi', style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
            ),

            const SizedBox(height: 16),

            // ── Tab chips: full width dan sama rata ────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: AppChipRow(
                options: _tabs,
                selectedIndex: _shown,
                onChanged: _tabCtrl.animateTo,
              ),
            ),

            const SizedBox(height: 16),

            // ── Konten tab: tetap bisa swipe/drag ──────────────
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
                  physics: const PageScrollPhysics(),
                  children: const [_TimelineTab(), FinanceTab()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// TAB 1: TRANSAKSI (Timeline)
// =============================================================================

class _TimelineTab extends StatefulWidget {
  const _TimelineTab();

  @override
  State<_TimelineTab> createState() => _TimelineTabState();
}

class _TimelineTabState extends State<_TimelineTab> {
  int _year = todayBusinessDate().year;
  int _month = todayBusinessDate().month;

  List<(DateTime, List<TimelineEntry>)> _grouped = [];
  List<(int, int)> _availableMonths = [];
  bool _loading = true;
  bool _loadFailed = false;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _loadMonths();
    _load();
  }

  Future<void> _loadMonths() async {
    try {
      final months = await OrderService.fetchAvailableMonths();
      if (mounted) setState(() => _availableMonths = months);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Gagal memuat pilihan bulan'),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(label: 'Coba Lagi', onPressed: _loadMonths),
        ),
      );
    }
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _loadFailed = false;
    });

    try {
      final results = await Future.wait([
        OrderService.fetchByMonth(_year, _month),
        TransactionService.fetchByBusinessMonth(_year, _month),
      ]);

      final orders = results[0] as List<Order>;
      final txs = results[1] as List<AppTransaction>;

      final merged = buildTimeline(orders, txs);

      if (!mounted) return;
      setState(() => _grouped = groupByDate(merged));
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _export() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      await ExcelExportService.exportAndShare(
        fromYear: _year,
        fromMonth: _month,
        toYear: _year,
        toMonth: _month,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mengekspor laporan: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _openInput(TransactionType type) =>
      _showSheet((_) => TransactionInputSheet(type: type, onSaved: _load));

  void _openDailyReport(DateTime date) => _showSheet((_) => DailyReportModal(businessDate: date));

  void _onTapEntry(TimelineEntry entry) {
    switch (entry) {
      case OrderEntry(:final order):
        _showSheet((_) => OrderDetailSheet(order: order, onRefresh: _load));
      case TransactionEntry(:final tx):
        _showSheet((_) => TransactionDetailModal(tx: tx, onCancelled: _load));
    }
  }

  void _showSheet(WidgetBuilder builder) {
    AppSheetFrame.show<void>(context, builder);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Column(
          children: [
            // ── Filter bulan ────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: PeriodBar(
                exporting: _exporting,
                exportLabel: 'Ekspor Excel • ${monthLabel(_year, _month)}',
                onExport: _export,
                filter: _MonthDropdown(
                  year: _year,
                  month: _month,
                  months: _availableMonths,
                  onChanged: (y, m) {
                    setState(() {
                      _year = y;
                      _month = m;
                    });
                    _load();
                  },
                ),
              ),
            ),

            const SizedBox(height: 8),

            // ── Timeline ────────────────────────────────────────────
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _loadFailed || _grouped.isEmpty
                  ? Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(20),
                        child: _loadFailed
                            ? ReportLoadState('Gagal memuat transaksi', onRetry: _load)
                            : _EmptyState(year: _year, month: _month),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
                        itemCount: _grouped.length,
                        itemBuilder: (_, i) {
                          final (date, entries) = _grouped[i];

                          return _DateSection(
                            date: date,
                            entries: entries,
                            onTapEntry: _onTapEntry,
                            onReportTap: () => _openDailyReport(date),
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),

        // ── FAB (posisi & ukuran sama dengan Produk) ────────────────
        Positioned.fill(
          left: 20,
          right: 20,
          bottom: 16,
          child: Align(
            alignment: Alignment.bottomRight,
            child: TransactionFab(onPick: _openInput),
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// DATE SECTION
// =============================================================================

class _DateSection extends StatelessWidget {
  final DateTime date;
  final List<TimelineEntry> entries;
  final ValueChanged<TimelineEntry> onTapEntry;
  final VoidCallback onReportTap;

  const _DateSection({
    required this.date,
    required this.entries,
    required this.onTapEntry,
    required this.onReportTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Text(
                  formatBusinessDate(date),
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
                AppButton(
                  onPressed: onReportTap,
                  label: 'Laporan',
                  size: AppButtonSize.xs,
                  variant: AppButtonVariant.ghost,
                  isFullWidth: false,
                ),
              ],
            ),
          ),
        ),

        // Tiap entri = 1 card terpisah, seperti ProductItemCard
        for (final e in entries) TransactionEntryTile(entry: e, onTap: () => onTapEntry(e)),

        const SizedBox(height: 8),
      ],
    );
  }
}

// =============================================================================
// MONTH DROPDOWN
// =============================================================================

class _MonthDropdown extends StatelessWidget {
  final int year;
  final int month;
  final List<(int, int)> months;
  final void Function(int year, int month) onChanged;

  const _MonthDropdown({
    required this.year,
    required this.month,
    required this.months,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveMonths = months.isEmpty ? [(year, month)] : months;

    return TransactionDateField(
      child: DropdownButtonHideUnderline(
        child: DropdownButton<(int, int)>(
          borderRadius: BorderRadius.circular(14),
          dropdownColor: AppColors.card,
          itemHeight: null,
          value: effectiveMonths.firstWhere(
            (m) => m.$1 == year && m.$2 == month,
            orElse: () => effectiveMonths.first,
          ),
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: AppColors.subtle),
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.onBackground),
          isExpanded: true,
          items: effectiveMonths
              .map(
                (m) => DropdownMenuItem(
                  value: m,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(monthLabel(m.$1, m.$2)),
                    ),
                  ),
                ),
              )
              .toList(),
          onChanged: (v) {
            if (v != null) onChanged(v.$1, v.$2);
          },
        ),
      ),
    );
  }
}

// =============================================================================
// EMPTY STATE — sama dengan Produk (icon 60, teks 15 subtle)
// =============================================================================

class _EmptyState extends StatelessWidget {
  final int month;
  final int year;

  const _EmptyState({required this.month, required this.year});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.receipt_long_outlined, size: 60, color: AppColors.border),
          const SizedBox(height: 12),
          const Text(
            'Belum ada transaksi',
            style: TextStyle(fontSize: 15, color: AppColors.subtle),
          ),
          const SizedBox(height: 4),
          Text(
            monthLabel(year, month),
            style: const TextStyle(fontSize: 12, color: AppColors.subtle),
          ),
        ],
      ),
    );
  }
}
