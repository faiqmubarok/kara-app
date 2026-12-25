import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../helpers/date_helper.dart';
import '../../../models/transaction.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_sheet_frame.dart';
import 'cash_forms.dart';
import 'transaction_input_sheet.dart';

class TransactionFab extends StatelessWidget {
  const TransactionFab({super.key, required this.onSaved});

  final ValueChanged<DateTime> onSaved;

  @override
  Widget build(BuildContext context) => FloatingActionButton(
    heroTag: null,
    tooltip: 'Tambah transaksi',
    backgroundColor: AppColors.primary,
    foregroundColor: AppColors.onPrimary,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    onPressed: () =>
        AppSheetFrame.show<bool>(context, (_) => _NewTransactionSheet(onSaved: onSaved)),
    child: const Icon(Icons.add, size: 28),
  );
}

class _NewTransactionSheet extends StatefulWidget {
  const _NewTransactionSheet({required this.onSaved});

  final ValueChanged<DateTime> onSaved;

  @override
  State<_NewTransactionSheet> createState() => _NewTransactionSheetState();
}

class _NewTransactionSheetState extends State<_NewTransactionSheet> {
  TransactionType? _selected;
  bool _transfer = false;

  void _select(TransactionType type) {
    HapticFeedback.selectionClick();
    setState(() => _selected = type);
  }

  @override
  Widget build(BuildContext context) {
    final type = _selected;
    final content = _transfer
        ? TransferSheet(onSaved: () => widget.onSaved(todayBusinessDate()))
        : type == null
        ? AppSheetFrame(
            title: 'Tambah Transaksi',
            body: LayoutBuilder(builder: _buildChoices),
          )
        : TransactionInputSheet(type: type, onSaved: widget.onSaved);
    if (MediaQuery.disableAnimationsOf(context)) return content;

    return AnimatedSize(
      alignment: Alignment.topCenter,
      curve: Curves.easeOutCubic,
      duration: const Duration(milliseconds: 200),
      child: content,
    );
  }

  Widget _buildChoices(BuildContext context, BoxConstraints constraints) {
    const gap = 12.0;
    final cardWidth = (constraints.maxWidth - gap) / 2;
    final sideBySide = cardWidth >= 28 + MediaQuery.textScalerOf(context).scale(15) * 7;
    return Column(
      spacing: gap,
      children: [
        if (sideBySide)
          Row(
            spacing: gap,
            children: [
              for (final type in [TransactionType.income, TransactionType.expense])
                Expanded(child: _TypeCard(type, onPick: _select, vertical: true)),
            ],
          )
        else ...[
          _TypeCard(TransactionType.income, onPick: _select),
          _TypeCard(TransactionType.expense, onPick: _select),
        ],
        _TypeCard(TransactionType.ownerWithdrawal, onPick: _select),
        _TypeCard.transfer(
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => _transfer = true);
          },
        ),
      ],
    );
  }
}

class _TypeCard extends StatelessWidget {
  _TypeCard(
    TransactionType type, {
    required ValueChanged<TransactionType> onPick,
    this.vertical = false,
  }) : title = type.label,
       symbol = type.icon,
       color = type.color,
       background = type.bgColor,
       onTap = (() => onPick(type));

  const _TypeCard.transfer({required this.onTap})
    : title = 'Pindah Kas',
      symbol = Icons.swap_horiz,
      color = AppColors.primary,
      background = AppColors.background,
      vertical = false;

  final String title;
  final IconData symbol;
  final Color color, background;
  final VoidCallback onTap;
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    final icon = Ink(
      width: 44,
      height: 44,
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(12)),
      child: Icon(symbol, size: 22, color: color),
    );
    final label = Text(
      title,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.primary),
    );
    const arrow = Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.subtle);

    return Semantics(
      button: true,
      child: Material(
        color: AppColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: vertical ? 14 : 10),
            child: vertical
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [icon, arrow],
                      ),
                      label,
                    ],
                  )
                : Row(
                    spacing: 12,
                    children: [
                      icon,
                      Expanded(child: label),
                      arrow,
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
