import 'package:flutter/material.dart';

import '../../../models/transaction.dart';
import '../../../theme/app_theme.dart';

// =============================================================================
// FAB — ukuran/radius/shadow sama dengan FAB Produk.
// Menu mini dibangun dari TransactionType (icon, warna, label dari enum).
// =============================================================================

class TransactionFab extends StatefulWidget {
  final ValueChanged<TransactionType> onPick;

  const TransactionFab({super.key, required this.onPick});

  @override
  State<TransactionFab> createState() => _TransactionFabState();
}

class _TransactionFabState extends State<TransactionFab> with SingleTickerProviderStateMixin {
  // urutan dari atas ke bawah
  static const _types = [
    TransactionType.ownerWithdrawal,
    TransactionType.expense,
    TransactionType.income,
  ];

  bool _open = false;

  late final AnimationController _ctrl;
  late final Animation<double> _expand;

  @override
  void initState() {
    super.initState();

    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 200));

    _expand = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() => _open = !_open);
    _open ? _ctrl.forward() : _ctrl.reverse();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Flexible(
          child: IgnorePointer(
            ignoring: !_open,
            child: SingleChildScrollView(
              reverse: true,
              child: ExcludeSemantics(
                excluding: !_open,
                child: ScaleTransition(
                  scale: _expand,
                  alignment: Alignment.bottomRight,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final t in _types) ...[
                        _MiniBtn(
                          type: t,
                          onTap: () {
                            _toggle();
                            widget.onPick(t);
                          },
                        ),
                        const SizedBox(height: 8),
                      ],
                      const SizedBox(height: 4),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        Semantics(
          expanded: _open,
          button: true,
          child: Tooltip(
            message: _open ? 'Tutup menu transaksi' : 'Tambah transaksi',
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withAlpha(89),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: _toggle,
                  child: AnimatedRotation(
                    turns: _open ? 0.125 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: const Icon(Icons.add, color: Colors.white, size: 28),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MiniBtn extends StatelessWidget {
  final TransactionType type;
  final VoidCallback onTap;

  const _MiniBtn({required this.type, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.border),
      ),
      color: AppColors.card,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  type.label,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.onBackground,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: type.bgColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(type.icon, color: type.color, size: 20),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
