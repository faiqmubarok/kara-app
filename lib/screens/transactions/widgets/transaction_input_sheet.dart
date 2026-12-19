import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../helpers/date_helper.dart';
import '../../../helpers/thousand_separator_formatter.dart';
import '../../../models/transaction.dart';
import '../../../services/transaction_service.dart';
import '../../../theme/ui_extensions.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_chip.dart';
import '../../../widgets/app_sheet_frame.dart';
import '../../../widgets/app_text_field.dart';
import 'period_bar.dart';

/// Bottom modal sheet untuk input cepat transaksi baru.
/// Mendukung semua tipe: income, expense, owner_withdrawal.
class TransactionInputSheet extends StatefulWidget {
  final TransactionType type;
  final ValueChanged<DateTime> onSaved;

  const TransactionInputSheet({super.key, required this.type, required this.onSaved});

  @override
  State<TransactionInputSheet> createState() => _TransactionInputSheetState();
}

class _TransactionInputSheetState extends State<TransactionInputSheet> {
  final _amountCtrl = TextEditingController();
  final _descCtrl = TextEditingController();

  PaymentMethodTx _method = PaymentMethodTx.cash;
  DateTime _date = todayBusinessDate();

  List<String> get _shortcuts => switch (widget.type) {
    TransactionType.income => const ['Modal Awal', 'Sponsor', 'Kerja Sama'],
    TransactionType.expense => const [
      'Sewa Tempat',
      'Listrik',
      'Gas',
      'Bahan Baku',
      'Operasional',
      'Peralatan',
      'Internet',
    ],
    TransactionType.ownerWithdrawal => const [],
  };

  bool _saving = false;
  String? _error;

  String get _title => switch (widget.type) {
    TransactionType.income => 'Input Pemasukan',
    TransactionType.expense => 'Input Pengeluaran',
    TransactionType.ownerWithdrawal => 'Penarikan Owner',
  };

  @override
  void dispose() {
    _amountCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  void _fillDescription(String text) {
    _descCtrl.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _clearError(text);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: todayBusinessDate(),
      currentDate: todayBusinessDate(),
      locale: const Locale('id', 'ID'),
    );
    if (picked != null && mounted) {
      setState(() => _date = picked);
    }
  }

  Future<void> _save() async {
    final amountRaw = _amountCtrl.text.replaceAll('.', '').trim();
    final amount = double.tryParse(amountRaw);
    final desc = _descCtrl.text.trim();

    if (amount == null || !amount.isFinite || amount <= 0) {
      _showError('Nominal harus lebih dari 0');
      return;
    }
    if (desc.isEmpty) {
      _showError('Deskripsi wajib diisi');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await TransactionService.create(
        type: widget.type,
        amount: amount,
        description: desc,
        paymentMethod: _method,
        transactionDate: _date,
      );
      if (!mounted) return;
      Navigator.pop(context);
      widget.onSaved(saved.businessDate);
    } catch (_) {
      _showError('Transaksi belum terkonfirmasi. Periksa riwayat sebelum mencoba lagi.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showError(String msg) {
    if (mounted) setState(() => _error = msg);
  }

  void _clearError(String _) {
    if (_error != null) setState(() => _error = null);
  }

  /// Shortcut deskripsi: satu baris scroll horizontal, chip outline berbentuk pill.
  /// Chip yang cocok dengan isi deskripsi saat ini ikut warna tipe transaksi.
  Widget _buildShortcuts() {
    final scheme = Theme.of(context).colorScheme;
    final type = widget.type;

    return TextFieldTapRegion(
      child: SizedBox(
        height: 34,
        child: ListenableBuilder(
          listenable: _descCtrl,
          builder: (context, _) => ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _shortcuts.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final text = _shortcuts[i];
              final active = _descCtrl.text.trim() == text;

              return ActionChip(
                label: Text(text),
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                  color: active ? type.color : scheme.onSurface.withOpacity(0.7),
                ),
                backgroundColor: active
                    ? type.color.withOpacity(0.14)
                    : scheme.onSurface.withOpacity(0.06),
                side: BorderSide.none,
                shape: const StadiumBorder(),
                elevation: 0,
                pressElevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onPressed: _saving ? null : () => _fillDescription(text),
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final type = widget.type;
    return AppSheetFrame(
      title: _title,
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(color: type.bgColor, borderRadius: BorderRadius.circular(12)),
        child: Icon(type.icon, color: type.color, size: 22),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppTextField(
            label: 'Nominal *',
            controller: _amountCtrl,
            prefixText: 'Rp ',
            hint: '0',
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            onChanged: _clearError,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(15),
              const ThousandSeparatorFormatter(),
            ],
          ),
          const SizedBox(height: 16),
          AppTextField(
            label: 'Deskripsi *',
            controller: _descCtrl,
            onChanged: _clearError,
            textCapitalization: TextCapitalization.sentences,
            hint: 'Masukkan deskripsi',
          ),
          if (_shortcuts.isNotEmpty) ...[
            const SizedBox(height: 10),
            _buildShortcuts(),
          ],
          const SizedBox(height: 16),
          const Text(
            'Metode Pembayaran *',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          TransactionMethodPicker(
            selected: _method,
            onChanged: (value) => setState(() => _method = value),
          ),
          const SizedBox(height: 16),
          const Text('Tanggal', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          TransactionDateField(
            onTap: _pickDate,
            child: Text(formatBusinessDateShort(_date), style: const TextStyle(fontSize: 14)),
          ),
        ],
      ),
      errorText: _error,
      footer: AppButton(label: 'Simpan', isLoading: _saving, onPressed: _save),
    );
  }
}

class TransactionMethodPicker extends StatelessWidget {
  static const _methods = [PaymentMethodTx.cash, PaymentMethodTx.qris];

  final PaymentMethodTx selected;
  final ValueChanged<PaymentMethodTx> onChanged;

  const TransactionMethodPicker({super.key, required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return AppChipRow(
      options: [for (final method in _methods) (label: method.uiLabel, icon: method.uiIcon)],
      selectedIndex: _methods.indexOf(selected),
      onChanged: (i) => onChanged(_methods[i]),
    );
  }
}
