import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Satu animasi untuk seluruh bagian. Konten asli menggantikannya begitu data siap.
class AppSkeleton extends StatelessWidget {
  const AppSkeleton({super.key, required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    label: label,
    excludeSemantics: true,
    child: IgnorePointer(
      child: MediaQuery.disableAnimationsOf(context) ? child : _Shimmer(child: child),
    ),
  );
}

class _Shimmer extends StatefulWidget {
  const _Shimmer({required this.child});

  final Widget child;

  @override
  State<_Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<_Shimmer> with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  )..repeat();

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _animation,
    child: widget.child,
    builder: (context, child) {
      final x = _animation.value * 3.6 - 1.8;
      return ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (bounds) => LinearGradient(
          begin: Alignment(x - 0.75, 0),
          end: Alignment(x + 0.75, 0),
          colors: const [Color(0x00FFFFFF), Color(0xA6FFFFFF), Color(0x00FFFFFF)],
        ).createShader(bounds),
        child: child,
      );
    },
  );
}

class SkeletonBlock extends StatelessWidget {
  const SkeletonBlock({super.key, required this.width, required this.height, this.radius = 6});

  final double width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: Color.lerp(AppColors.border, AppColors.card, 0.45),
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}

class SkeletonLine extends StatelessWidget {
  const SkeletonLine(this.fraction, {super.key, this.height = 12});

  final double fraction;
  final double height;

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
    alignment: Alignment.centerLeft,
    widthFactor: fraction,
    child: SkeletonBlock(width: double.infinity, height: height),
  );
}

class SkeletonChips extends StatelessWidget {
  const SkeletonChips({super.key});

  @override
  Widget build(BuildContext context) => const AppSkeleton(
    label: 'Memuat kategori',
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        SkeletonBlock(width: 72, height: 36, radius: 10),
        SkeletonBlock(width: 88, height: 36, radius: 10),
        SkeletonBlock(width: 62, height: 36, radius: 10),
      ],
    ),
  );
}

class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key, required this.label, required this.tile});

  final String label;
  final Widget tile;

  @override
  Widget build(BuildContext context) => AppSkeleton(
    label: label,
    child: ListView.builder(
      primary: false,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      itemCount: 12,
      itemBuilder: (_, _) => tile,
    ),
  );
}

class SkeletonTile extends StatelessWidget {
  const SkeletonTile({super.key, required this.leadingSize, required this.child, this.trailing});

  final double leadingSize;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.border),
    ),
    child: Row(
      spacing: 12,
      children: [
        SkeletonBlock(width: leadingSize, height: leadingSize, radius: 12),
        Expanded(child: child),
        ?trailing,
      ],
    ),
  );
}
