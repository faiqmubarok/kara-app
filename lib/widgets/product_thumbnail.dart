import 'package:flutter/material.dart';

import '../models/product.dart';

// Warna fallback berdasarkan huruf pertama nama produk.
const _kAvatarColors = [
  Color(0xFFE8F4FD),
  Color(0xFFFFF3E0),
  Color(0xFFE8F5E9),
  Color(0xFFFCE4EC),
  Color(0xFFEDE7F6),
  Color(0xFFE0F2F1),
  Color(0xFFFFF8E1),
  Color(0xFFF3E5F5),
];

const _kAvatarTextColors = [
  Color(0xFF1565C0),
  Color(0xFFE65100),
  Color(0xFF2E7D32),
  Color(0xFFC62828),
  Color(0xFF4527A0),
  Color(0xFF00695C),
  Color(0xFFF57F17),
  Color(0xFF6A1B9A),
];

class ProductThumbnail extends StatelessWidget {
  final Product product;
  final double size;

  const ProductThumbnail({super.key, required this.product, this.size = 52});

  @override
  Widget build(BuildContext context) {
    final hasImage = product.imageUrl != null && product.imageUrl!.isNotEmpty;

    final colorIndex = product.name.isNotEmpty
        ? product.name.codeUnitAt(0) % _kAvatarColors.length
        : 0;

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: size,
        height: size,
        child: hasImage
            ? Image.network(
                product.imageUrl!,
                fit: BoxFit.cover,
                loadingBuilder: (_, child, progress) =>
                    progress == null ? child : _fallback(colorIndex),
                errorBuilder: (_, __, ___) => _fallback(colorIndex),
              )
            : _fallback(colorIndex),
      ),
    );
  }

  Widget _fallback(int colorIndex) {
    final initial = product.name.isNotEmpty ? product.name[0].toUpperCase() : '?';

    return Container(
      color: _kAvatarColors[colorIndex],
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(
          fontSize: size * 0.38,
          fontWeight: FontWeight.w700,
          color: _kAvatarTextColors[colorIndex],
        ),
      ),
    );
  }
}
