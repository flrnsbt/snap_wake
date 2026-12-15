import 'dart:typed_data';

Future<void> saveRingtone(String path, Uint8List bytes) {
  return Future.value();
}

Future<Uint8List?> getCachedRingtone(String path) {
  return Future.value(null);
}

Future<bool> hasCachedRingtone(String path) {
  return Future.value(false);
}
