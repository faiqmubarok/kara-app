import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/product_item_card.dart' show formatIdr;

enum PaymentMethod { cash, card, ewallet }

class PaymentScreen extends StatefulWidget {
  const PaymentScreen({super.key});

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  PaymentMethod _method = PaymentMethod.cash;
  final _cashCtrl = TextEditingController();

  final double _total = 210400;
  final int _itemCount = 4;
  final String _table = 'Meja 4';

  final List<double> _quickAmounts = [250000, 500000];
  double? _cashPaid;

  double get _change {
    final paid = _cashPaid ?? 0;
    return paid > _total ? paid - _total : 0;
  }

  bool get _canConfirm {
    if (_method == PaymentMethod.cash) {
      return _cashPaid != null && _cashPaid! >= _total;
    }
    return true;
  }

  void _setQuick(double amount) => setState(() {
        _cashPaid = amount;
        _cashCtrl.text = amount.toStringAsFixed(0);
      });

  @override
  void dispose() {
    _cashCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: AppColors.primary, size: 20),
        ),
        title: Column(
          children: [
            const Text(
              'Pembayaran',
              style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 17,
                  fontWeight: FontWeight.w600),
            ),
            Text(
              'Pesanan #00251',
              style: const TextStyle(
                  color: AppColors.subtle,
                  fontSize: 12,
                  fontWeight: FontWeight.normal),
            ),
          ],
        ),
        centerTitle: true,
        actions: [
          IconButton(
            onPressed: () {},
            icon: const Icon(Icons.print_outlined,
                color: AppColors.primary, size: 22),
          ),
        ],
      ),
      body: Column(
        children: [
          // ── Total card ───────────────────────────────────────────────
          Container(
            margin: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Total Pembayaran',
                          style: TextStyle(
                              color: Colors.white.withOpacity(0.6),
                              fontSize: 13)),
                      const SizedBox(height: 6),
                      Text(
                        formatIdr(_total),
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 30,
                            fontWeight: FontWeight.bold,
                            letterSpacing: -0.5),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '$_itemCount item',
                        style: TextStyle(
                            color: Colors.white.withOpacity(0.85),
                            fontSize: 12,
                            fontWeight: FontWeight.w500),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _table,
                      style: TextStyle(
                          color: Colors.white.withOpacity(0.6),
                          fontSize: 12),
                    ),
                  ],
                ),
              ],
            ),
          ),

          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Payment methods ──────────────────────────────────
                  const Text('Metode Pembayaran',
                      style: TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 12),

                  _MethodTile(
                    icon: Icons.payments_outlined,
                    title: 'Tunai',
                    subtitle: 'Bayar di kasir',
                    isSelected: _method == PaymentMethod.cash,
                    onTap: () =>
                        setState(() => _method = PaymentMethod.cash),
                  ),
                  _MethodTile(
                    icon: Icons.credit_card_rounded,
                    title: 'Kartu Kredit / Debit',
                    subtitle: 'Visa, Mastercard, dll',
                    isSelected: _method == PaymentMethod.card,
                    onTap: () =>
                        setState(() => _method = PaymentMethod.card),
                  ),
                  _MethodTile(
                    icon: Icons.qr_code_scanner_rounded,
                    title: 'QR / Dompet Digital',
                    subtitle: 'GoPay, OVO, Dana',
                    isSelected: _method == PaymentMethod.ewallet,
                    onTap: () =>
                        setState(() => _method = PaymentMethod.ewallet),
                  ),

                  // ── Cash tendered ────────────────────────────────────
                  if (_method == PaymentMethod.cash) ...[
                    const SizedBox(height: 24),
                    const Text('Jumlah Bayar',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 12),

                    // Quick amounts
                    Row(
                      children: [
                        ..._quickAmounts.map(
                          (a) => Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: AppButton(
                                label: formatIdr(a),
                                size: AppButtonSize.md,
                                variant: _cashPaid == a
                                    ? AppButtonVariant.primary
                                    : AppButtonVariant.outline,
                                onPressed: () => _setQuick(a),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: AppButton(
                            label: 'Pas',
                            size: AppButtonSize.md,
                            variant: _cashPaid == _total
                                ? AppButtonVariant.primary
                                : AppButtonVariant.outline,
                            onPressed: () {
                              setState(() {
                                _cashPaid = _total;
                                _cashCtrl.text =
                                    _total.toStringAsFixed(0);
                              });
                            },
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    // Custom input
                    TextField(
                      controller: _cashCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly
                      ],
                      decoration: InputDecoration(
                        labelText: 'Nominal lainnya',
                        prefixText: 'Rp ',
                        filled: true,
                        fillColor: AppColors.card,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: AppColors.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: AppColors.border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                              color: AppColors.primary, width: 1.5),
                        ),
                      ),
                      onChanged: (v) => setState(
                          () => _cashPaid = double.tryParse(v)),
                    ),

                    const SizedBox(height: 12),

                    // Change
                    if (_change > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0FDF4),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: const Color(0xFF86EFAC)),
                        ),
                        child: Row(
                          mainAxisAlignment:
                              MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.check_circle_rounded,
                                    color: Colors.green[700], size: 18),
                                const SizedBox(width: 8),
                                Text('Kembalian',
                                    style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w500,
                                        color: Colors.green[900])),
                              ],
                            ),
                            Text(
                              formatIdr(_change),
                              style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.green[900]),
                            ),
                          ],
                        ),
                      ),
                  ],

                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),

          // ── Confirm button ───────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: AppButton(
              label: 'Konfirmasi Pembayaran',
              prefixIcon: Icons.check_circle_outline_rounded,
              onPressed:
                  _canConfirm ? () => _showSuccess(context) : null,
            ),
          ),
        ],
      ),
    );
  }

  void _showSuccess(BuildContext context) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20)),
        backgroundColor: AppColors.card,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4),
                  shape: BoxShape.circle),
              child: Icon(Icons.check_circle_rounded,
                  color: Colors.green[600], size: 48),
            ),
            const SizedBox(height: 20),
            const Text(
              'Pembayaran Berhasil!',
              style: TextStyle(
                  fontSize: 19, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            const Text(
              'Pesanan #00251',
              style: TextStyle(
                  fontSize: 13, color: AppColors.subtle),
            ),
            const SizedBox(height: 24),
            AppButton(
              label: 'Selesai',
              size: AppButtonSize.md,
              onPressed: () {
                Navigator.of(context).pop();
                Navigator.of(context)
                    .popUntil((r) => r.isFirst);
              },
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Payment Method Tile ──────────────────────────────────────────────────────

class _MethodTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool isSelected;
  final VoidCallback onTap;

  const _MethodTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? AppColors.primary : AppColors.border,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: isSelected
                    ? Colors.white
                    : AppColors.background,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon,
                  color: isSelected
                      ? AppColors.primary
                      : AppColors.subtle,
                  size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: isSelected
                              ? Colors.white
                              : AppColors.onBackground)),
                  const SizedBox(height: 2),
                  Text(subtitle,
                      style: TextStyle(
                          fontSize: 12,
                          color: isSelected
                              ? Colors.white.withOpacity(0.6)
                              : AppColors.subtle)),
                ],
              ),
            ),
            if (isSelected)
              const Icon(Icons.check_circle_rounded,
                  color: Colors.white, size: 22)
            else
              Icon(Icons.arrow_forward_ios_rounded,
                  color: AppColors.border, size: 14),
          ],
        ),
      ),
    );
  }
}
