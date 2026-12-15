import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

Future<String> _getFolderPath() async {
  final directory = await getApplicationSupportDirectory();
  return directory.path;
}

Future<void> saveRingtone(String path, Uint8List bytes) async {
  final folderPath = await _getFolderPath();
  final file = File(p.join(folderPath, path));
  await file.parent.create(recursive: true);
  await file.writeAsBytes(bytes);
}

Future<Uint8List?> getCachedRingtone(String path) async {
  final file = await _hasCachedRingtone(path);
  if (file != null) {
    return file.readAsBytes();
  }
  return null;
}

Future<File?> _hasCachedRingtone(String path) async {
  final folderPath = await _getFolderPath();
  final file = File(p.join(folderPath, path));
  if (await file.exists()) {
    return file;
  }
  return null;
}

Future<bool> hasCachedRingtone(String path) {
  return _hasCachedRingtone(path).then((v) => v != null);
}
