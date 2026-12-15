import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

Future<String> _getFolderPath() async {
  final directory = await getApplicationSupportDirectory();
  return directory.path;
}

Future<String> localPath(String path) async {
  return p.join(await _getFolderPath(), path);
}

Future<void> saveFile(String path, Uint8List bytes) async {
  final file = File(await localPath(path));
  await file.parent.create(recursive: true);
  await file.writeAsBytes(bytes);
}

Future<Uint8List?> readCachedFile(String path) async {
  final file = File(await localPath(path));
  if (await file.exists()) {
    return file.readAsBytes();
  }
  return null;
}

Future<bool> hasCachedFile(String path) async {
  return File(await localPath(path)).exists();
}
