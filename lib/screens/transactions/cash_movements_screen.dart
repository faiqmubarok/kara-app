import 'package:flutter/material.dart';

import '../../helpers/date_helper.dart';
import '../../models/cash.dart';
import '../../models/cash_statement.dart';
import '../../models/transaction.dart';
import '../../services/cash_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_chip.dart';
import '../../widgets/app_sheet_frame.dart';
import 'widgets/cash_day_card.dart';
import 'widgets/period_bar.dart';
import 'widgets/report_section_card.dart';
import 'widgets/transaction_detail_modal.dart';
import 'widgets/transaction_entry_tile.dart';
import 'widgets/transaction_input_sheet.dart';

class CashMovementsScreen extends StatefulWidget {
  final DateTime date;
  final bool cashier;
  final VoidCallback? onChanged;

  const CashMovementsScreen({super.key, this.onChanged, required this.date, this.cashier = false});

  @override
  State<CashMovementsScreen> createState() => _CashMovementsScreenState();
}

class _CashMovementsScreenState extends State<CashMovementsScreen> with BusinessDayListener {
  late DateTime month = DateTime(widget.date.year, widget.date.month);
  late CashAccount? filter = widget.cashier ? CashAccount.cashier : null;
  late Future<MonthlyMovements> request = CashService.movements(month);
  final expanded = <DateTime>{todayBusinessDate()};

  @override
  void onBusinessDayChanged(DateTime previous, DateTime today) {
    reload(DateUtils.isSameMonth(month, previous) ? today : month);
  }

  Future<void> reload([DateTime? date]) async {
    if (!mounted) return;
    setState(() {
      if (date != null) {
        final today = todayBusinessDate();
        final switching = !DateUtils.isSameMonth(month, date);
        if (switching) expanded.clear();
        month = DateTime(date.year, date.month);
        if (date == today || switching && DateUtils.isSameMonth(date, today)) expanded.add(today);
      }
      request = CashService.movements(month);
    });
    try {
      await request;
    } catch (_) {
      // FutureBuilder menampilkan tombol coba lagi.
    }
  }

  Future<void> pickMonth() async {
    final date = await AppSheetFrame.show<DateTime>(
      context,
      (_) => MonthPickerSheet(selected: month),
    );
    if (date != null && !DateUtils.isSameMonth(month, date)) await reload(date);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Mutasi Kas'),
      centerTitle: true,
      surfaceTintColor: Colors.transparent,
      leading: IconButton(
        tooltip: 'Kembali',
        onPressed: () => Navigator.pop(context),
        icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20, color: AppColors.primary),
      ),
    ),
    body: SafeArea(
      child: Column(
        children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 8), child: _filters()),
          Expanded(
            child: FutureBuilder(
              future: request,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const SingleChildScrollView(
                    padding: EdgeInsets.all(20),
                    child: ReportSkeleton('Memuat mutasi kas'),
                  );
                }
                final movements = snapshot.data;
                if (movements == null) {
                  return Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: ReportLoadState('Gagal memuat mutasi kas', onRetry: reload),
                    ),
                  );
                }
                final data = movements.statement(filter);
                final days = data.days;
                return ListView.builder(
                  key: ValueKey((month, filter)),
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                  itemCount: days.isEmpty ? 2 : days.length + 1,
                  itemBuilder: (_, i) {
                    if (i == 0) return _summary(data);
                    if (days.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: Column(
                          children: [
                            Icon(Icons.receipt_long_outlined, size: 56, color: AppColors.border),
                            SizedBox(height: 12),
                            Text('Belum ada mutasi pada bulan ini.', textAlign: TextAlign.center),
                          ],
                        ),
                      );
                    }
                    final day = days[i - 1];
                    return TransactionDaySection(
                      date: day.date,
                      summary: ReportInfoRow(
                        filter == null ? 'Arus kas bersih' : 'Perubahan saldo',
                        reportIdr(day.change, signed: day.change > 0),
                        color: day.change == 0
                            ? AppColors.primary
                            : day.change > 0
                            ? AppColors.successText
                            : AppColors.dangerText,
                      ),
                      expanded: expanded.contains(day.date),
                      onToggle: () => setState(() {
                        if (!expanded.remove(day.date)) expanded.add(day.date);
                      }),
                      children: [
                        CashDayCard(day: day, filter: filter, onTransaction: _openTransaction),
                        const SizedBox(height: 8),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    ),
  );

  Widget _filters() {
    final label = monthLabel(month.year, month.month);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TransactionDateField(
          onTap: pickMonth,
          child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        ),
        if (!widget.cashier) ...[
          const SizedBox(height: 12),
          Row(
            spacing: 8,
            children: [
              for (final (a, name) in [
                (null, 'Semua'),
                (CashAccount.cashier, 'Kasir'),
                (CashAccount.business, 'Tunai'),
                (CashAccount.gopay, 'GoPay'),
              ])
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: AppChip(
                      label: name,
                      compact: true,
                      alignment: MainAxisAlignment.center,
                      active: filter == a,
                      margin: EdgeInsets.zero,
                      onTap: () => setState(() => filter = a),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _summary(CashStatement data) {
    return Column(
      children: [
        ReportSectionCard(
          title: filter == null ? 'Saldo Saat Ini' : '${filter!.label} saat ini',
          icon: Icons.account_balance_wallet_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  reportIdr(data.balance),
                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
                ),
              ),
              if (widget.cashier) ...[
                const SizedBox(height: 16),
                AppButton(
                  label: 'Catat Belanja',
                  prefixIcon: Icons.add,
                  onPressed: () => AppSheetFrame.show<void>(
                    context,
                    (_) => TransactionInputSheet(
                      type: TransactionType.expense,
                      cashier: true,
                      onSaved: reload,
                    ),
                  ),
                ),
              ],
              const Divider(height: 24),
              ReportInfoRow('Saldo awal bulan', reportIdr(data.opening)),
              ReportInfoRow(
                'Total masuk',
                reportIdr(data.incoming, signed: true),
                color: AppColors.successText,
              ),
              ReportInfoRow('Total keluar', reportIdr(-data.outgoing), color: AppColors.dangerText),
              if (!DateUtils.isSameMonth(month, todayBusinessDate()) ||
                  (data.closing - data.balance).abs() > 0.005) ...[
                const Divider(height: 20),
                ReportInfoRow('Saldo akhir periode', reportIdr(data.closing), highlight: true),
              ],
              if (filter == null)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Total masuk dan keluar tidak termasuk pindah kas.',
                    style: TextStyle(fontSize: 12, color: AppColors.primaryLight),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  void _openTransaction(AppTransaction tx) {
    AppSheetFrame.show<void>(
      context,
      (_) => TransactionDetailModal(
        tx: tx,
        cashier: widget.cashier,
        onCancelled: () {
          reload();
          widget.onChanged?.call();
        },
      ),
    );
  }
}
