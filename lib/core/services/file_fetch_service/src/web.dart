import 'dart:typed_data';

Future<void> saveFile(String path, Uint8List bytes) {
  return Future.value();
}

Future<Uint8List?> readCachedFile(String path) {
  return Future.value(null);
}

Future<bool> hasCachedFile(String path) {
  return Future.value(false);
}

Future<String> localPath(String path) {
  return Future.value(path);
}
