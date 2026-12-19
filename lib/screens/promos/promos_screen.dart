import 'package:flutter/material.dart';

import '../../models/promo.dart';
import '../../providers/session_provider.dart';
import '../../services/promo_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_skeleton.dart';
import 'promo_form_screen.dart';

class PromosScreen extends StatefulWidget {
  const PromosScreen({super.key});

  @override
  State<PromosScreen> createState() => _PromosScreenState();
}

class _PromosScreenState extends State<PromosScreen> {
  List<Promo> _promos = [];
  bool _loading = true;
  String? _error;

  bool get _isAdmin => SessionScope.of(context).user?.can('manage_products') ?? false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = _promos.isEmpty;
      _error = null;
    });
    try {
      final data = await PromoService.fetchAll();
      if (mounted) setState(() => _promos = data);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openAdd() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            PromoFormScreen(onSaved: (promo) => setState(() => _promos.insert(0, promo))),
      ),
    );
  }

  void _openEdit(Promo promo) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PromoFormScreen(
          promo: promo,
          onSaved: (updated) => setState(() {
            final i = _promos.indexWhere((p) => p.id == updated.id);
            if (i != -1) _promos[i] = updated;
          }),
          onDeleted: (id) => setState(() => _promos.removeWhere((p) => p.id == id)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Header ──────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text('Promo', style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
                      SizedBox(height: 4),
                      Text(
                        'Kelola voucher & diskon',
                        style: TextStyle(fontSize: 13, color: AppColors.subtle),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // ── List ────────────────────────────────────────────
                Expanded(
                  child: _loading
                      ? const SkeletonList(
                          label: 'Memuat promo',
                          tile: SkeletonTile(
                            leadingSize: 48,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 7,
                              children: [
                                Row(
                                  children: [
                                    Expanded(child: SkeletonLine(0.78, height: 15)),
                                    SkeletonBlock(width: 48, height: 19),
                                  ],
                                ),
                                SkeletonLine(0.54),
                                SkeletonLine(0.85, height: 10),
                              ],
                            ),
                          ),
                        )
                      : _error != null
                      ? _buildError()
                      : _promos.isEmpty
                      ? _buildEmpty()
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: ListView.builder(
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
                            itemCount: _promos.length,
                            itemBuilder: (_, i) => _PromoTile(
                              promo: _promos[i],
                              isAdmin: _isAdmin,
                              onTap: _isAdmin ? () => _openEdit(_promos[i]) : null,
                            ),
                          ),
                        ),
                ),
              ],
            ),

            // ── FAB (admin only) ─────────────────────────────────────
            if (_isAdmin)
              Positioned(
                right: 20,
                bottom: 16,
                child: GestureDetector(
                  onTap: _openAdd,
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withOpacity(0.35),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Icon(Icons.add, color: Colors.white, size: 28),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.local_offer_outlined, size: 64, color: AppColors.border),
          const SizedBox(height: 16),
          const Text('Belum ada promo', style: TextStyle(fontSize: 16, color: AppColors.subtle)),
        ],
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 48, color: AppColors.border),
          const SizedBox(height: 12),
          const Text('Gagal memuat promo', style: TextStyle(fontSize: 15, color: AppColors.subtle)),
          const SizedBox(height: 20),
          AppButton(
            label: 'Coba Lagi',
            size: AppButtonSize.md,
            isFullWidth: false,
            onPressed: _load,
          ),
        ],
      ),
    );
  }
}

// ─── Promo Tile ───────────────────────────────────────────────────────────────

class _PromoTile extends StatelessWidget {
  final Promo promo;
  final bool isAdmin;
  final VoidCallback? onTap;

  const _PromoTile({required this.promo, required this.isAdmin, this.onTap});

  Color get _statusColor {
    if (!promo.isActive) return AppColors.border;
    return Colors.green.shade600;
  }

  String get _statusLabel {
    if (promo.isExpired) return 'Berakhir';
    if (promo.isNotStarted) return 'Belum mulai';
    if (promo.isUsageLimitReached) return 'Habis';
    return 'Aktif';
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            // Icon
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: promo.isActive ? const Color(0xFFE8F5E9) : AppColors.background,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                promo.discountType == PromoDiscountType.percent
                    ? Icons.percent_rounded
                    : Icons.payments_outlined,
                size: 22,
                color: promo.isActive ? Colors.green.shade700 : AppColors.border,
              ),
            ),

            const SizedBox(width: 12),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          promo.name,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: promo.isActive ? AppColors.onBackground : AppColors.subtle,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _StatusBadge(label: _statusLabel, color: _statusColor),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    promo.discountLabel,
                    style: const TextStyle(fontSize: 13, color: AppColors.subtle),
                  ),
                  if (promo.conditionText.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      promo.conditionText,
                      style: const TextStyle(fontSize: 11, color: AppColors.subtle),
                    ),
                  ],
                  if (promo.validityText != null) ...[
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 11,
                          color: promo.endsToday ? Colors.orange.shade700 : AppColors.border,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          promo.validityText!,
                          style: TextStyle(
                            fontSize: 11,
                            color: promo.endsToday ? Colors.orange.shade700 : AppColors.border,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            if (isAdmin)
              const Padding(
                padding: EdgeInsets.only(left: 8),
                child: Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppColors.border),
              ),
          ],
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final String label;
  final Color color;
  const _StatusBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: color),
      ),
    );
  }
}
