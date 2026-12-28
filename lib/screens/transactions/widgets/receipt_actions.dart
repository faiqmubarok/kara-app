import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'report_section_card.dart';

class ReceiptPreview extends StatelessWidget {
  final ImageProvider image;
  final VoidCallback? onRetry;
  const ReceiptPreview(this.image, {super.key, this.onRetry});

  @override
  Widget build(BuildContext context) => Image(
    image: image,
    width: 56,
    height: 64,
    fit: BoxFit.cover,
    excludeFromSemantics: true,
    errorBuilder: (_, _, _) => onRetry == null
        ? const Text('Pratinjau tidak tersedia.')
        : TextButton(onPressed: onRetry, child: const Text('Muat ulang foto')),
    frameBuilder: (context, child, frame, _) => TextButton.icon(
      icon: ClipRRect(borderRadius: BorderRadius.circular(8), child: child),
      label: const Text('Perbesar nota'),
      onPressed: frame == null ? null : () => _open(context),
    ),
  );

  Future<void> _open(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) => Dialog.fullscreen(
      child: SafeArea(
        child: Column(
          children: [
            const Align(alignment: Alignment.centerRight, child: CloseButton()),
            Expanded(
              child: InteractiveViewer(
                maxScale: 6,
                child: Image(
                  image: image,
                  fit: BoxFit.contain,
                  semanticLabel: 'Foto nota',
                  errorBuilder: (_, _, _) => const Center(child: Text('Foto gagal dimuat.')),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class ReceiptActions extends StatelessWidget {
  final ValueChanged<ImageSource>? onPick;
  final VoidCallback? onRemove;

  const ReceiptActions({super.key, required this.onPick, this.onRemove});

  @override
  Widget build(BuildContext context) => ReportDetails(
    onRemove == null ? 'Foto nota (opsional)' : 'Foto nota terlampir',
    icon: Icons.receipt_long_outlined,
    children: [
      const Text('Disimpan maksimal 90 hari.', style: TextStyle(fontSize: 13)),
      Wrap(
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
      ),
    ],
  );
}
