import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../../../helpers/date_helper.dart';
import '../../../helpers/thousand_separator_formatter.dart';
import '../../../models/transaction.dart';
import '../../../models/cash.dart';
import '../../../providers/session_provider.dart';
import '../../../services/cash_service.dart';
import '../../../services/receipt_service.dart';
import '../../../services/transaction_service.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_sheet_frame.dart';
import '../../../widgets/app_text_field.dart';
import 'cash_category_field.dart';
import 'period_bar.dart';
import 'receipt_actions.dart';
import 'report_section_card.dart';

/// Bottom modal sheet untuk input cepat transaksi baru.
/// Mendukung semua tipe: income, expense, owner_withdrawal.
class TransactionInputSheet extends StatefulWidget {
  final TransactionType type;
  final ValueChanged<DateTime> onSaved;

  final bool cashier;
  const TransactionInputSheet({
    super.key,
    required this.type,
    required this.onSaved,
    this.cashier = false,
  });

  @override
  State<TransactionInputSheet> createState() => _TransactionInputSheetState();
}

class _TransactionInputSheetState extends State<TransactionInputSheet> {
  final _amountCtrl = TextEditingController();
  final _descCtrl = TextEditingController();

  late CashAccount _account = widget.cashier ? CashAccount.cashier : CashAccount.business;
  final _id = const Uuid().v4();
  Uint8List? _photo;
  bool _picking = false;
  DateTime _date = todayBusinessDate();

  CashCategory? _category;
  bool get _needsCategory => !widget.cashier && widget.type != TransactionType.ownerWithdrawal;

  bool _saving = false;
  String? _error;

  String get _title => switch (widget.type) {
    TransactionType.income => 'Input Pemasukan',
    TransactionType.expense => widget.cashier ? 'Catat Belanja' : 'Input Pengeluaran',
    TransactionType.ownerWithdrawal => 'Penarikan Owner',
  };

  @override
  void dispose() {
    _amountCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  void _selectCategory(CashCategory category) {
    if (_descCtrl.text.trim().isEmpty || _descCtrl.text == _category?.label) {
      _descCtrl.text = category.label;
    }
    setState(() {
      _category = category;
      _error = null;
    });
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
    if (_saving || _picking) return;
    final amountRaw = _amountCtrl.text.replaceAll('.', '').trim();
    final amount = double.tryParse(amountRaw);
    final desc = _descCtrl.text.trim();

    if (amount == null || !amount.isFinite || amount <= 0) {
      _showError('Nominal harus lebih dari 0');
      return;
    }
    if (_needsCategory && _category == null) {
      _showError('Pilih kategori transaksi.');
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
        id: _id,
        account: _account,
        category: _category,
        transactionDate: _date,
      );
      String? warning;
      if (_photo != null) {
        try {
          await ReceiptService.upload(saved.id, _photo!);
        } catch (_) {
          warning = 'Belanja tersimpan. Unggah ulang nota dari detail belanja.';
        }
      }
      if (!mounted) return;
      if (warning != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(warning)));
      }
      Navigator.pop(context);
      widget.onSaved(saved.businessDate);
    } catch (e) {
      _showError(CashService.message(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickPhoto(ImageSource source) async {
    setState(() => _picking = true);
    try {
      final bytes = await ReceiptService.pick(source);
      if (mounted && bytes != null) setState(() => _photo = bytes);
    } catch (_) {
      _showError('Foto gagal diproses. Coba lagi atau simpan tanpa foto.');
    } finally {
      if (mounted) setState(() => _picking = false);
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
              LengthLimitingTextInputFormatter(15),
              const ThousandSeparatorFormatter(),
            ],
          ),
          const SizedBox(height: 16),
          if (_needsCategory) ...[
            CashCategoryField(
              type: type,
              selected: _category,
              onChanged: _saving ? null : _selectCategory,
            ),
            const SizedBox(height: 16),
          ],
          AppTextField(
            label: 'Deskripsi *',
            controller: _descCtrl,
            onChanged: _clearError,
            textCapitalization: TextCapitalization.sentences,
            hint: 'Masukkan deskripsi',
          ),
          const SizedBox(height: 16),
          if (type == TransactionType.ownerWithdrawal)
            Text(
              'Oleh: ${context.dependOnInheritedWidgetOfExactType<SessionScope>()?.notifier?.user?.username ?? 'Akun aktif'}',
            ),
          if (widget.cashier)
            const ReportInfoRow('Sumber dana', 'Kas Kasir', icon: Icons.payments_outlined)
          else ...[
            Text(
              type.isCredit ? 'Masuk ke' : 'Sumber dana',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            TransactionAccountPicker(
              selected: _account,
              onChanged: _saving ? null : (a) => setState(() => _account = a),
            ),
          ],
          if (type == TransactionType.expense) ...[
            const SizedBox(height: 12),
            ReportSectionCard(
              title: 'Foto nota (opsional)',
              icon: Icons.receipt_long_outlined,
              subtitle: 'Disimpan maksimal 90 hari.',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_photo != null)
                    Image.memory(_photo!, height: 140, semanticLabel: 'Pratinjau nota'),
                  if (_picking)
                    const LinearProgressIndicator()
                  else
                    ReceiptActions(
                      onPick: _saving ? null : _pickPhoto,
                      onRemove: _photo == null || _saving
                          ? null
                          : () => setState(() => _photo = null),
                    ),
                ],
              ),
            ),
          ],
          if (!widget.cashier) ...[
            const SizedBox(height: 16),
            const Text('Tanggal', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            TransactionDateField(
              onTap: _saving ? null : _pickDate,
              child: Text(formatBusinessDateShort(_date), style: const TextStyle(fontSize: 14)),
            ),
          ],
        ],
      ),
      errorText: _error,
      footer: AppButton(label: 'Simpan', isLoading: _saving, onPressed: _picking ? null : _save),
    );
  }
}

class TransactionAccountPicker extends StatelessWidget {
  final CashAccount selected;
  final ValueChanged<CashAccount>? onChanged;

  const TransactionAccountPicker({super.key, required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      children: [
        for (final a in CashAccount.active)
          ChoiceChip(
            label: Text(a.label),
            showCheckmark: false,
            selectedColor: Theme.of(context).colorScheme.primary,
            labelStyle: TextStyle(
              color: a == selected
                  ? Theme.of(context).colorScheme.onPrimary
                  : Theme.of(context).colorScheme.onSurface,
              fontSize: 13,
            ),
            selected: a == selected,
            onSelected: onChanged == null ? null : (_) => onChanged!(a),
          ),
      ],
    );
  }
}
