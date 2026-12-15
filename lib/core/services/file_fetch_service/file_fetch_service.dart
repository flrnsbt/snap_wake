import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'src/io.dart' if (dart.library.js_interop) 'src/web.dart' as src;

/// A remote file mirrored into the app-support directory on first use.
class RemoteFile {
  const RemoteFile({required this.localPath});

  static const _webAppOrigin = String.fromEnvironment('WEB_APP_ORIGIN');

  /// Where the file is downloaded from.
  Uri get url => Uri.parse(_webAppOrigin).resolve(localPath);

  /// Path relative to the app-support directory where the file is cached.
  final String localPath;
}

final class FileFetchService {
  http.Client? _httpClient;

  final _completers = <String, Completer<Uint8List>>{};

  Future<Uint8List> _fetch(RemoteFile file) {
    final key = file.url.toString();
    Completer<Uint8List>? completer = _completers[key];
    if (completer == null) {
      completer = Completer();
      completer.addFuture(
        (_httpClient ??= http.Client()).get(file.url).then((data) async {
          await src.saveFile(file.localPath, data.bodyBytes);
          return data.bodyBytes;
        }),
      );
    }
    return completer.future.whenComplete(() {
      _completers.remove(key);
    });
  }

  Future<void> ensureDownloaded(RemoteFile file) async {
    if (!await src.hasCachedFile(file.localPath)) {
      await _fetch(file);
    }
  }

  /// Cached bytes when present, otherwise downloads and caches [file].
  Future<Uint8List> get(RemoteFile file) async {
    return (await src.readCachedFile(file.localPath)) ?? _fetch(file);
  }

  /// Ensures [file] is available and returns a location string usable by
  /// file-loading APIs: an absolute path on native platforms, the remote URL
  /// on web (where files are streamed straight from the server).
  Future<String> ensureFilePath(RemoteFile file) async {
    if (kIsWeb) return file.url.toString();
    await ensureDownloaded(file);
    return src.localPath(file.localPath);
  }
}

extension on Completer<Uint8List> {
  Future<void> addFuture(Future<Uint8List> future) async {
    try {
      complete(await future);
    } catch (e) {
      completeError(e);
    }
  }
}
