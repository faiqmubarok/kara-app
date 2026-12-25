import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

class ReceiptActions extends StatelessWidget {
  final ValueChanged<ImageSource>? onPick;
  final VoidCallback? onRemove;

  const ReceiptActions({super.key, required this.onPick, this.onRemove});

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    children: [
      for (final (source, label, icon) in [
        (ImageSource.camera, 'Kamera', Icons.camera_alt_outlined),
        (ImageSource.gallery, 'Galeri', Icons.photo_outlined),
      ])
        TextButton.icon(
          onPressed: onPick == null ? null : () => onPick!(source),
          icon: Icon(icon, size: 20),
          label: Text(label),
        ),
      if (onRemove != null)
        TextButton.icon(
          onPressed: onRemove,
          icon: const Icon(Icons.close, size: 20),
          label: const Text('Lepas foto'),
        ),
    ],
  );
}
