/// Non-web stub: there is no `window`/`postMessage` outside of web builds.
void Function()? createParentMessageBridge({
  required void Function(String languageCode) onLanguageCode,
  String? languageCode,
}) => null;
