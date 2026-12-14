import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Only the SnapWake landing page is allowed to talk to the iframe.
const _allowedOrigin = String.fromEnvironment('ALLOWED_PARENT_ORIGIN');

const _readyType = 'snapwake:ready';
const _setLocaleType = 'snapwake:set-locale';

void Function()? createParentMessageBridge({
  required void Function(String languageCode) onLanguageCode,
  String? languageCode,
}) {
  void postToParent(Object message) {
    final jsMessage = message.jsify();
    web.window.parent?.postMessage(jsMessage, _allowedOrigin.toJS);
  }

  postToParent({'type': _readyType, 'languageCode': ?languageCode});

  final listener = ((web.MessageEvent event) {
    final origin = event.origin;
    if (origin != _allowedOrigin) return;
    final data = event.data.dartify();
    if (data is! Map || data['type'] != _setLocaleType) return;
    final code = data['languageCode'] ?? data['locale'];
    if (code is String && code.isNotEmpty) {
      onLanguageCode(code);
    }
  }).toJS;

  web.window.addEventListener('message', listener);

  return () => web.window.removeEventListener('message', listener);
}
