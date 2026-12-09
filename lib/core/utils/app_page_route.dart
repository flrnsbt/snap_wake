import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart'
    show MaterialPage, MaterialPageRoute;

/// Returns a [CupertinoPageRoute] on iOS so the edge-swipe back gesture works,
/// and a [MaterialPageRoute] on other platforms.
Route<T> appPageRoute<T>(WidgetBuilder builder, {RouteSettings? settings}) {
  if (defaultTargetPlatform == TargetPlatform.iOS) {
    return CupertinoPageRoute<T>(builder: builder, settings: settings);
  }
  return MaterialPageRoute<T>(builder: builder, settings: settings);
}

/// Returns a [CupertinoPage] on iOS so the edge-swipe back gesture works,
/// and a [MaterialPage] on other platforms. Intended for go_router
/// `pageBuilder`s.
Page<T> appPage<T>(
  Widget child, {
  LocalKey? key,
  String? name,
  Object? arguments,
}) {
  if (defaultTargetPlatform == TargetPlatform.iOS) {
    return CupertinoPage<T>(
      key: key,
      child: child,
      name: name,
      arguments: arguments,
    );
  }
  return MaterialPage<T>(
    key: key,
    child: child,
    name: name,
    arguments: arguments,
  );
}
