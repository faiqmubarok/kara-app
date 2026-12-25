import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as image;
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ReceiptService {
  ReceiptService._();
  static final _sb = Supabase.instance.client;
  static final _bucket = _sb.storage.from('expense-receipts');

  static Future<Uint8List?> pick(ImageSource source) async {
    final photo = await ImagePicker().pickImage(
      source: source,
      maxWidth: 2000,
      maxHeight: 2000,
      imageQuality: 90,
    );
    if (photo == null) return null;
    return compute(compress, await photo.readAsBytes());
  }

  static Uint8List compress(Uint8List bytes) {
    final decoded = image.decodeImage(bytes);
    if (decoded == null) throw const FormatException('Foto tidak terbaca');
    var photo = image.grayscale(image.bakeOrientation(decoded));
    for (final size in [1800, 1500, 1200, 900, 720]) {
      if (photo.width > size || photo.height > size) {
        photo = photo.width > photo.height
            ? image.copyResize(photo, width: size)
            : image.copyResize(photo, height: size);
      }
      for (final quality in [82, 65, 48]) {
        final jpeg = image.encodeJpg(photo, quality: quality);
        if (jpeg.length <= 200000) return jpeg;
      }
    }
    throw const FormatException('Coba foto lebih dekat');
  }

  static Future<void> upload(String id, Uint8List bytes) async {
    await _bucket.uploadBinary(
      '$id.jpg',
      bytes,
      fileOptions: const FileOptions(contentType: 'image/jpeg', cacheControl: '0'),
    );
  }

  static Future<({String? url, DateTime expires})?> lookup(String id) async {
    final row = await _sb
        .from('expense_receipts')
        .select('path,expires_at,removed_at')
        .eq('transaction_id', id)
        .maybeSingle();
    if (row == null) return null;
    final expires = DateTime.parse(row['expires_at']);
    final seconds = expires.difference(DateTime.now().toUtc()).inSeconds;
    final url = row['removed_at'] != null || seconds <= 0
        ? null
        : await _bucket.createSignedUrl(row['path'], seconds.clamp(1, 300));
    return (url: url, expires: expires);
  }
}
