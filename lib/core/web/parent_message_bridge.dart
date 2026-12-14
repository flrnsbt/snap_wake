import 'package:ai_alarm/core/web/src/parent_message_bridge_stub.dart'
    if (dart.library.js_interop)
        'package:ai_alarm/core/web/src/parent_message_bridge_web.dart'
    as impl;

/// Creates the parent<->iframe `postMessage` bridge when the app is embedded
/// in a page hosted on the whitelisted parent origin
///
/// Wire protocol:
/// - App -> parent: `{"type": "snapwake:ready", "languageCode": "en"}` sent
///   once the app has rendered its first frame.
/// - Parent -> app: `{"type": "snapwake:set-locale", "languageCode": "fr"}`
///   requests a locale change; unsupported codes are ignored by
///   `LocalizationCubit.setLocale`.
///
/// Returns a dispose callback that removes the message listener, or `null` on
/// non-web platforms or when there is no parent/opener to talk to.
void Function()? createParentMessageBridge({
  required void Function(String languageCode) onLanguageCode,
  String? languageCode,
}) => impl.createParentMessageBridge(
  onLanguageCode: onLanguageCode,
  languageCode: languageCode,
);
