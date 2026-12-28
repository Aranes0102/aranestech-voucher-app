import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';

/// Returns the picked image as is. The server compares image hashes to catch
/// reused receipts, so it must not be resized or recompressed here.
final receiptPickerProvider = Provider<Future<Uint8List?> Function()>(
  (ref) => () async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    return file?.readAsBytes();
  },
);

final saveToGalleryProvider = Provider<Future<void> Function(Uint8List)>(
  (ref) =>
      (bytes) => Gal.putImageBytes(bytes, name: 'aranestech-gcash-qr'),
);
