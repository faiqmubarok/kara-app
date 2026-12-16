import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../helpers/date_helper.dart';
import '../../../helpers/thousand_separator_formatter.dart';
import '../../../models/transaction.dart';
import '../../../services/transaction_service.dart';
import '../../../theme/app_theme.dart';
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
  final VoidCallback onSaved;

  const TransactionInputSheet({super.key, required this.type, required this.onSaved});

  @override
  State<TransactionInputSheet> createState() => _TransactionInputSheetState();
}

class _TransactionInputSheetState extends State<TransactionInputSheet> {
  final _amountCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _descFocus = FocusNode();

  PaymentMethodTx _method = PaymentMethodTx.cash;
  DateTime _date = todayBusinessDate();

  List<(String, int)> _suggestions = [];
  List<(String, int)> _filtered = [];

  bool _saving = false;
  bool _showSuggestions = false;
  String? _error;

  String get _title => switch (widget.type) {
    TransactionType.income => 'Input Pemasukan',
    TransactionType.expense => 'Input Pengeluaran',
    TransactionType.ownerWithdrawal => 'Penarikan Owner',
  };

  @override
  void initState() {
    super.initState();
    _loadSuggestions();
    _descCtrl.addListener(_onDescChanged);
    _descFocus.addListener(_onDescChanged);
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _descCtrl.dispose();
    _descFocus.dispose();
    super.dispose();
  }

  Future<void> _loadSuggestions() async {
    try {
      final s = await TransactionService.fetchDescriptionSuggestions(widget.type);
      if (!mounted) return;
      _suggestions = s;
      if (_descFocus.hasFocus) _onDescChanged();
    } catch (_) {
      // Saran bersifat opsional, deskripsi tetap bisa diketik manual.
    }
  }

  void _onDescChanged() {
    final q = _descCtrl.text.trim().toLowerCase();
    if (q.isEmpty) {
      setState(() {
        _filtered = _suggestions.take(5).toList();
        _showSuggestions = _descFocus.hasFocus;
      });
    } else {
      setState(() {
        _filtered = _suggestions.where((s) => s.$1.toLowerCase().contains(q)).take(5).toList();
        _showSuggestions = _descFocus.hasFocus && _filtered.isNotEmpty;
      });
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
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

    if (amount == null || amount <= 0) {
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
      await TransactionService.create(
        type: widget.type,
        amount: amount,
        description: desc,
        paymentMethod: _method,
        transactionDate: _date,
      );
      if (!mounted) return;
      Navigator.pop(context);
      widget.onSaved();
    } catch (e) {
      _showError('Gagal menyimpan: $e');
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
              const ThousandSeparatorFormatter(),
            ],
          ),
          const SizedBox(height: 16),
          AppTextField(
            label: 'Deskripsi *',
            controller: _descCtrl,
            focusNode: _descFocus,
            onChanged: _clearError,
            textCapitalization: TextCapitalization.sentences,
            hint: switch (type) {
              TransactionType.expense => 'Contoh: Beli susu UHT',
              TransactionType.income => 'Contoh: Tambahan modal',
              TransactionType.ownerWithdrawal => 'Contoh: Penarikan pribadi',
            },
            onTap: _onDescChanged,
          ),
          if (_showSuggestions && _filtered.isNotEmpty) ...[
            const SizedBox(height: 6),
            TextFieldTapRegion(child: _suggestionList()),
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
          if (_date.isAfter(todayBusinessDate())) ...[
            const SizedBox(height: 6),
            const Row(
              children: [
                Icon(Icons.info_outline_rounded, color: AppColors.primaryLight, size: 16),
                SizedBox(width: 6),
                Expanded(child: Text('Tanggal ini di masa depan.', style: TextStyle(fontSize: 12))),
              ],
            ),
          ],
        ],
      ),
      errorText: _error,
      footer: AppButton(label: 'Simpan', isLoading: _saving, onPressed: _save),
    );
  }

  Widget _suggestionList() {
    return Material(
      color: AppColors.card,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.border),
      ),
      child: Column(
        children: [
          for (final (i, (desc, count)) in _filtered.indexed) ...[
            if (i > 0) const Divider(height: 1, indent: 14),
            ListTile(
              title: Text(desc, style: const TextStyle(fontSize: 14)),
              trailing: Text(
                '$count×',
                style: const TextStyle(fontSize: 12, color: AppColors.primaryLight),
              ),
              onTap: () {
                _descCtrl.value = TextEditingValue(
                  text: desc,
                  selection: TextSelection.collapsed(offset: desc.length),
                );
                setState(() {
                  _showSuggestions = false;
                  _error = null;
                });
              },
            ),
          ],
        ],
      ),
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
