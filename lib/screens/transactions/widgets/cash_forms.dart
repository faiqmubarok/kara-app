import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../../../helpers/date_helper.dart';
import '../../../helpers/thousand_separator_formatter.dart';
import '../../../models/cash.dart';
import '../../../services/cash_service.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_sheet_frame.dart';
import '../../../widgets/app_text_field.dart';
import 'report_section_card.dart';

double rupiah(TextEditingController ctrl) => double.tryParse(ctrl.text.replaceAll('.', '')) ?? 0;

class CashField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final VoidCallback? onChanged;
  const CashField(this.label, this.controller, {super.key, this.onChanged});
  @override
  Widget build(BuildContext context) => AppTextField(
    controller: controller,
    label: label,
    prefixText: 'Rp ',
    keyboardType: TextInputType.number,
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(15),
      const ThousandSeparatorFormatter(),
    ],
    onChanged: (_) => onChanged?.call(),
  );
}

class CashActionSheet extends StatefulWidget {
  final String title, submit;
  final List<Widget> children;
  final Future<void> Function() action;
  final VoidCallback? onSaved;
  const CashActionSheet({
    super.key,
    required this.title,
    required this.submit,
    required this.children,
    required this.action,
    this.onSaved,
  });
  @override
  State<CashActionSheet> createState() => _CashActionState();
}

class _CashActionState extends State<CashActionSheet> {
  String? error;
  bool saving = false;
  Future<void> save() async {
    if (saving) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.action();
      if (!mounted) return;
      Navigator.pop(context, true);
      widget.onSaved?.call();
    } catch (e) {
      if (mounted) {
        setState(() {
          saving = false;
          error = e is FormatException ? e.message : CashService.message(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AppSheetFrame(
    title: widget.title,
    errorText: error,
    body: AbsorbPointer(
      absorbing: saving,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 16,
        children: widget.children,
      ),
    ),
    footer: AppButton(label: widget.submit, isLoading: saving, onPressed: save),
  );
}

class TransferSheet extends StatefulWidget {
  final VoidCallback? onSaved;
  const TransferSheet({super.key, this.onSaved});
  @override
  State<TransferSheet> createState() => _TransferState();
}

class _TransferState extends State<TransferSheet> {
  late var request = CashService.balances(todayBusinessDate());
  final amount = TextEditingController(),
      fee = TextEditingController(),
      notes = TextEditingController();
  final id = const Uuid().v4();
  CashAccount source = CashAccount.cashier, target = CashAccount.business;
  @override
  void dispose() {
    amount.dispose();
    fee.dispose();
    notes.dispose();
    super.dispose();
  }

  void refresh() => setState(() {});
  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: request,
    builder: (_, snap) {
      final data = snap.data;
      if (data == null || !CashAccount.active.every(data.containsKey)) {
        return AppSheetFrame(
          title: 'Pindah Kas',
          body: snap.connectionState == ConnectionState.done
              ? ReportLoadState(
                  'Gagal memuat saldo',
                  onRetry: () =>
                      setState(() => request = CashService.balances(todayBusinessDate())),
                )
              : const ReportSkeleton('Memuat saldo', sections: 1, fields: 2),
        );
      }
      final available = data[source]!;
      final rest = available - rupiah(amount) - rupiah(fee);
      return CashActionSheet(
        title: 'Pindah Kas',
        submit: 'Simpan',
        onSaved: widget.onSaved,
        action: () async {
          if (rupiah(amount) <= 0 || rupiah(amount) + rupiah(fee) > available) {
            throw const FormatException('Periksa nominal dan saldo tersedia.');
          }
          await CashService.transfer(
            id: id,
            from: source,
            to: target,
            amount: rupiah(amount),
            fee: rupiah(fee),
            notes: notes.text,
          );
        },
        children: [
          Column(
            children: [
              _account('Dari', source, CashAccount.active, (a) {
                if (target == a) target = source;
                source = a;
              }),
              ReportInfoRow('Saldo tersedia', reportIdr(available)),
            ],
          ),
          _account('Ke', target, CashAccount.active.where((a) => a != source), (a) => target = a),
          CashField('Nominal *', amount, onChanged: refresh),
          CashField('Biaya admin (opsional)', fee, onChanged: refresh),
          AppTextField(label: 'Catatan (opsional)', controller: notes),
          ReportSectionCard(
            title: 'Saldo setelah dipindah',
            icon: Icons.swap_horiz_rounded,
            child: Column(
              children: [
                ReportInfoRow(
                  source.label,
                  reportIdr(rest),
                  color: rest < 0 ? AppColors.dangerText : null,
                ),
                ReportInfoRow(target.label, reportIdr(data[target]! + rupiah(amount))),
                if (rupiah(fee) > 0)
                  const Text(
                    'Biaya admin dipotong dari kas sumber.',
                    style: TextStyle(fontSize: 13),
                  ),
              ],
            ),
          ),
          const Text(
            'Catat setelah uang dipindahkan. Aplikasi tidak mengirim dana.',
            style: TextStyle(fontSize: 13, color: AppColors.primaryLight),
          ),
        ],
      );
    },
  );

  Widget _account(
    String label,
    CashAccount value,
    Iterable<CashAccount> options,
    ValueChanged<CashAccount> change,
  ) => DropdownButtonFormField<CashAccount>(
    key: ValueKey((label, value)),
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: [for (final a in options) DropdownMenuItem(value: a, child: Text(a.label))],
    onChanged: (a) {
      if (a != null) {
        setState(() {
          change(a);
        });
      }
    },
  );
}

class TransferDetails extends StatelessWidget {
  final CashTransfer t;
  const TransferDetails(this.t, {super.key});

  @override
  Widget build(BuildContext context) {
    return AppSheetFrame(
      title: t.label,
      body: Column(
        children: [
          ReportInfoRow('Nominal', reportIdr(t.amount), highlight: true),
          if (t.fee > 0) ReportInfoRow('Biaya admin', reportIdr(t.fee)),
          ReportInfoRow('Oleh', t.actor),
          ReportInfoRow('Dicatat', formatDateTimeWib(t.createdAt)),
          if (t.notes != null) ReportInfoRow('Catatan', t.notes!),
        ],
      ),
    );
  }
}
