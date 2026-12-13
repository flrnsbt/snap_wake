import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadTheme;

/// A Material-free replacement for `Scaffold`, built with plain widgets and
/// [ShadTheme]. Covers the subset of `Scaffold` features used in this app:
/// [appBar], [body], [floatingActionButton] (end-docked),
/// [extendBodyBehindAppBar], [backgroundColor] and
/// [resizeToAvoidBottomInset].
///
/// Like `Scaffold`, the app bar is placed below the top safe-area inset and
/// the body is laid out underneath it unless [extendBodyBehindAppBar] is set.
class ShadScaffold extends StatelessWidget {
  const ShadScaffold({
    super.key,
    this.appBar,
    required this.body,
    this.floatingActionButton,
    this.extendBodyBehindAppBar = false,
    this.backgroundColor,
    this.resizeToAvoidBottomInset = true,
    this.primary = true,
  });

  /// A bar displayed at the top, typically a [ShadAppBar].
  final PreferredSizeWidget? appBar;

  /// The primary content of the scaffold.
  final Widget body;

  /// A widget docked at the bottom-end corner, above the safe area and
  /// keyboard.
  final Widget? floatingActionButton;

  /// Whether the body extends behind the app bar. When true, the body's
  /// `MediaQuery.padding.top` reports the full app bar extent so content can
  /// offset itself.
  final bool extendBodyBehindAppBar;

  /// The scaffold background color. Defaults to `ShadTheme` background.
  final Color? backgroundColor;

  /// Whether the body shrinks above the on-screen keyboard.
  final bool resizeToAvoidBottomInset;

  /// Whether the scaffold accounts for the top safe-area inset.
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final mediaQuery = MediaQuery.of(context);
    final topInset = primary ? mediaQuery.padding.top : 0.0;
    final appBarHeight = appBar?.preferredSize.height ?? 0.0;
    final appBarExtent = appBar == null ? 0.0 : appBarHeight + topInset;
    final keyboardInset = resizeToAvoidBottomInset
        ? mediaQuery.viewInsets.bottom
        : 0.0;

    // Mirror Scaffold's body MediaQuery: the top padding is removed when an
    // app bar is present (or raised to the app bar extent when the body
    // extends behind it), and the bottom view inset is dropped because the
    // body is already laid out above the keyboard.
    final bodyMediaQuery = mediaQuery.copyWith(
      padding: mediaQuery.padding.copyWith(
        top: appBar == null
            ? mediaQuery.padding.top
            : extendBodyBehindAppBar
            ? math.max(mediaQuery.padding.top, appBarExtent)
            : 0,
      ),
      viewInsets: mediaQuery.viewInsets.copyWith(
        bottom: resizeToAvoidBottomInset ? 0 : mediaQuery.viewInsets.bottom,
      ),
    );

    return ColoredBox(
      color: backgroundColor ?? theme.colorScheme.background,
      child: Stack(
        children: [
          Positioned(
            top: extendBodyBehindAppBar ? 0 : appBarExtent,
            left: 0,
            right: 0,
            bottom: keyboardInset,
            child: MediaQuery(data: bodyMediaQuery, child: body),
          ),
          if (appBar != null)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: appBarExtent,
              child: Padding(
                padding: EdgeInsets.only(top: topInset),
                child: appBar,
              ),
            ),
          if (floatingActionButton != null)
            PositionedDirectional(
              end: 16,
              bottom: 16 + mediaQuery.padding.bottom + keyboardInset,
              child: floatingActionButton!,
            ),
        ],
      ),
    );
  }
}
