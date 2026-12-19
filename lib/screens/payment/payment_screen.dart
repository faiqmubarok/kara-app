import 'package:flutter/material.dart';

import '../../helpers/thousand_separator_formatter.dart';
import '../../models/cart_item.dart';
import '../../models/order.dart';
import '../../models/promo.dart';
import '../../providers/cart_provider.dart';
import '../../services/order_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/product_item_card.dart' show formatIdr;
import 'payment_success_dialog.dart';

enum PaymentMethod { cash, qris }

/// Data yang dikirim dari CartScreen ke PaymentScreen.
class PaymentArgs {
  final double subtotal;
  final double discount;
  final double total;
  final Promo? promo;
  final String? orderNo;
  final String? table;

  const PaymentArgs({
    required this.subtotal,
    required this.discount,
    required this.total,
    this.promo,
    this.orderNo,
    this.table,
  });
}

class PaymentScreen extends StatefulWidget {
  const PaymentScreen({super.key});

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  // Ubah ke false kalau nama pelanggan boleh dikosongkan
  static const bool _requireCustomerName = true;

  PaymentArgs? _argsOrNull;
  bool _argsReady = false;

  PaymentArgs get _args => _argsOrNull!;

  PaymentMethod _method = PaymentMethod.cash;
  final _nameCtrl = TextEditingController();
  final _cashCtrl = TextEditingController();
  double? _cashPaid;
  bool _qrisReceived = false;
  bool _processing = false;
  bool _nameTouched = false;

  double get _total => _args.total;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_argsReady) return;
    _argsReady = true;

    final raw = ModalRoute.of(context)?.settings.arguments;
    if (raw is PaymentArgs) {
      _argsOrNull = raw;
    } else {
      // Fallback jaring pengaman: hitung dari cart (tanpa diskon)
      final subtotal = CartScope.of(context).subtotal;
      _argsOrNull = PaymentArgs(subtotal: subtotal, discount: 0, total: subtotal);
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _cashCtrl.dispose();
    super.dispose();
  }

  // ── Computed ──────────────────────────────────────────────────────────────

  double get _change {
    final paid = _cashPaid ?? 0;
    return paid > _total ? paid - _total : 0;
  }

  double get _shortage {
    final paid = _cashPaid ?? 0;
    return paid > 0 && paid < _total ? _total - paid : 0;
  }

  /// Nominal cepat: pembulatan ke atas ke 10rb / 50rb / 100rb (tanpa duplikat)
  List<double> get _quickAmounts {
    final set = <double>{};
    for (final step in [10000, 50000, 100000]) {
      final r = (_total / step).ceil() * step.toDouble();
      if (r > _total) set.add(r);
    }
    final list = set.toList()..sort();
    return list.take(3).toList();
  }

  bool get _nameValid => !_requireCustomerName || _nameCtrl.text.trim().isNotEmpty;

  bool get _canConfirm {
    if (_processing || !_nameValid) return false;
    switch (_method) {
      case PaymentMethod.cash:
        return _cashPaid != null && _cashPaid! >= _total;
      case PaymentMethod.qris:
        return _qrisReceived;
    }
  }

  // ── Actions ───────────────────────────────────────────────────────────────

  void _setCash(double amount) => setState(() {
    _cashPaid = amount;
    final text = formatRupiahInput(amount);
    _cashCtrl.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  });

  Future<void> _confirm() async {
    if (!_canConfirm) return;
    FocusScope.of(context).unfocus();
    setState(() => _processing = true);

    final cart = CartScope.of(context);
    final customer = _nameCtrl.text.trim();
    final method = _method;
    final change = _change;

    final Order order;
    try {
      // Simpan order ke Supabase
      order = await OrderService.createOrder(
        cartItems: cart.items,
        subtotal: _args.subtotal,
        discountAmount: _args.discount,
        total: _args.total,
        paymentMethod: method == PaymentMethod.cash
            ? PaymentMethodType.cash
            : PaymentMethodType.qris,
        promo: _args.promo,
        customerName: customer.isNotEmpty ? customer : null,
        tableNumber: _args.table,
        cashTendered: method == PaymentMethod.cash ? _cashPaid : null,
        changeAmount: method == PaymentMethod.cash ? change : null,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _processing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is BusinessDayClosed
                ? 'Kas sudah ditutup. Pesanan baru bisa dibuat mulai pukul 06.00 WIB.'
                : 'Pesanan belum terkonfirmasi. Periksa koneksi dan daftar pesanan sebelum mencoba lagi.',
          ),
          backgroundColor: AppColors.dangerText,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    cart.clear();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PaymentSuccessDialog(order: order),
    );
    if (!mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil('/transactions', (_) => false);
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final items = CartScope.of(context).items;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          onPressed: _processing ? null : () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: AppColors.primary, size: 20),
        ),
        title: const Text(
          'Pembayaran',
          style: TextStyle(color: AppColors.primary, fontSize: 17, fontWeight: FontWeight.w600),
        ),
        centerTitle: true,
      ),
      body: PopScope(
        canPop: !_processing,
        child: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          behavior: HitTestBehavior.translucent,
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildTotalCard(items),
                      const SizedBox(height: 12),
                      _buildItemSummary(items),
                      const SizedBox(height: 24),
                      _sectionTitle(
                        'Nama Pelanggan'
                        '${_requireCustomerName ? '' : ' (opsional)'}',
                      ),
                      const SizedBox(height: 12),
                      _buildNameField(),
                      const SizedBox(height: 24),
                      _sectionTitle('Metode Pembayaran'),
                      const SizedBox(height: 12),
                      _MethodTile(
                        icon: Icons.payments_outlined,
                        title: 'Tunai',
                        subtitle: 'Bayar di kasir',
                        isSelected: _method == PaymentMethod.cash,
                        onTap: () => setState(() => _method = PaymentMethod.cash),
                      ),
                      _MethodTile(
                        icon: Icons.qr_code_scanner_rounded,
                        title: 'QRIS',
                        subtitle: 'GoPay, OVO, Dana, ShopeePay, m-banking',
                        isSelected: _method == PaymentMethod.qris,
                        onTap: () => setState(() => _method = PaymentMethod.qris),
                      ),
                      const SizedBox(height: 12),
                      if (_method == PaymentMethod.cash) _buildCashSection(),
                      if (_method == PaymentMethod.qris) _buildQrisSection(),
                    ],
                  ),
                ),
              ),
              _buildBottomBar(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(String text) =>
      Text(text, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600));

  // ── Sections ──────────────────────────────────────────────────────────────

  Widget _buildTotalCard(List<CartItem> items) {
    final itemCount = items.fold<int>(0, (s, i) => s + i.quantity);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(20)),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Total Pembayaran',
                      style: TextStyle(color: Colors.white.withOpacity(0.6), fontSize: 13),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      formatIdr(_total),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 30,
                        fontWeight: FontWeight.bold,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '$itemCount item',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.85),
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  if (_args.table != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      _args.table!,
                      style: TextStyle(color: Colors.white.withOpacity(0.6), fontSize: 12),
                    ),
                  ],
                ],
              ),
            ],
          ),
          if (_args.discount > 0) ...[
            const SizedBox(height: 14),
            Divider(height: 1, color: Colors.white.withOpacity(0.15)),
            const SizedBox(height: 12),
            _whiteRow('Subtotal', formatIdr(_args.subtotal)),
            const SizedBox(height: 6),
            _whiteRow('Diskon', '-${formatIdr(_args.discount)}'),
          ],
        ],
      ),
    );
  }

  Widget _whiteRow(String l, String v) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Text(l, style: TextStyle(color: Colors.white.withOpacity(0.6), fontSize: 12)),
      Text(
        v,
        style: TextStyle(
          color: Colors.white.withOpacity(0.9),
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
    ],
  );

  Widget _buildItemSummary(List<CartItem> items) {
    return Material(
      color: AppColors.card,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 16),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          title: const Text(
            'Ringkasan pesanan',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          children: items.map((item) {
            final lineTotal = item.product.price * item.quantity;
            final variant = item.variantSummary;
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${item.quantity}×',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.subtle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.product.name, style: const TextStyle(fontSize: 13)),
                        if (variant.isNotEmpty)
                          Text(
                            variant,
                            style: const TextStyle(fontSize: 11, color: AppColors.subtle),
                          ),
                      ],
                    ),
                  ),
                  Text(
                    formatIdr(lineTotal),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildNameField() {
    final hasError = _nameTouched && !_nameValid;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _nameCtrl,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          maxLength: 40,
          onChanged: (_) => setState(() => _nameTouched = true),
          decoration: _inputDecoration(
            label: 'Nama pelanggan',
            prefixIcon: const Icon(Icons.person_outline_rounded, color: AppColors.subtle, size: 20),
            hasError: hasError,
          ).copyWith(counterText: ''),
        ),
        if (hasError) _fieldError('Nama pelanggan wajib diisi'),
      ],
    );
  }

  /// Teks error sejajar (rata kiri) dengan input, style ikut theme.
  Widget _fieldError(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(text, style: TextStyle(fontSize: 12, color: Colors.red.shade600)),
    );
  }

  Widget _buildCashSection() {
    final quick = _quickAmounts;
    final cashError = _cashPaid != null && _cashPaid! < _total;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        _sectionTitle('Uang Diterima'),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
          childAspectRatio: 3, // atur tinggi tombol: makin besar angka, makin pendek
          children: [
            AppButton(
              label: 'Uang Pas',
              size: AppButtonSize.md,
              variant: _cashPaid == _total ? AppButtonVariant.primary : AppButtonVariant.outline,
              onPressed: () => _setCash(_total),
            ),
            ...quick.map(
              (a) => AppButton(
                label: formatIdr(a),
                size: AppButtonSize.md,
                variant: _cashPaid == a ? AppButtonVariant.primary : AppButtonVariant.outline,
                onPressed: () => _setCash(a),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _cashCtrl,
          keyboardType: TextInputType.number,
          inputFormatters: rupiahInputFormatters,
          decoration: _inputDecoration(
            label: 'Nominal lainnya',
            prefixText: 'Rp ',
            hasError: cashError,
          ),
          onChanged: (v) => setState(() => _cashPaid = parseRupiahInput(v)),
        ),
        if (cashError) _fieldError('Uang yang diterima belum cukup'),
        const SizedBox(height: 12),
        if (_shortage > 0)
          _infoBox(
            icon: Icons.error_outline_rounded,
            label: 'Kurang',
            value: formatIdr(_shortage),
            bg: const Color(0xFFFFF7ED),
            border: const Color(0xFFFDBA74),
            fg: Colors.orange.shade900,
          ),
        if (_change > 0)
          _infoBox(
            icon: Icons.check_circle_rounded,
            label: 'Kembalian',
            value: formatIdr(_change),
            bg: const Color(0xFFF0FDF4),
            border: const Color(0xFF86EFAC),
            fg: Colors.green.shade900,
          ),
      ],
    );
  }

  Widget _buildQrisSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Material(
        color: Colors.transparent,
        child: CheckboxListTile(
          value: _qrisReceived,
          onChanged: (v) => setState(() => _qrisReceived = v ?? false),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          activeColor: AppColors.primary,
          title: const Text(
            'Pembayaran sudah diterima',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            'Nominal: ${formatIdr(_total)}',
            style: const TextStyle(fontSize: 11, color: AppColors.subtle),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomBar() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [BoxShadow(color: Color(0x1A000000), blurRadius: 24, offset: Offset(0, -6))],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppButton(
              label: 'Konfirmasi Pembayaran',
              isLoading: _processing && ModalRoute.isCurrentOf(context) == true,
              prefixIcon: Icons.check_circle_outline_rounded,
              onPressed: _canConfirm ? _confirm : null,
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  InputDecoration _inputDecoration({
    required String label,
    String? prefixText,
    Widget? prefixIcon,
    bool hasError = false,
  }) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: c, width: w),
    );
    final idle = hasError ? Colors.red.shade400 : AppColors.border;
    return InputDecoration(
      labelText: label,
      prefixText: prefixText,
      prefixIcon: prefixIcon,
      filled: true,
      fillColor: AppColors.card,
      border: border(idle),
      enabledBorder: border(idle),
      focusedBorder: border(hasError ? Colors.red.shade400 : AppColors.primary, 1.5),
    );
  }

  Widget _infoBox({
    required IconData icon,
    required String label,
    required String value,
    required Color bg,
    required Color border,
    required Color fg,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: fg, size: 18),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: fg),
                ),
              ),
            ],
          ),
          Text(
            value,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: fg),
          ),
        ],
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
                color: isSelected ? Colors.white : AppColors.background,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: isSelected ? AppColors.primary : AppColors.subtle, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: isSelected ? Colors.white : AppColors.onBackground,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: isSelected ? Colors.white.withOpacity(0.6) : AppColors.subtle,
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              const Icon(Icons.check_circle_rounded, color: Colors.white, size: 22)
            else
              const Icon(Icons.arrow_forward_ios_rounded, color: AppColors.border, size: 14),
          ],
        ),
      ),
    );
  }
}
