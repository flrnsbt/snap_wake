import 'dart:ui' show ImageFilter;

import 'package:ai_alarm/core/utils/extensions/build_context_extension.dart';
import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:flutter/widgets.dart'
    show
        AnimatedBuilder,
        AnimatedPadding,
        AnimationStatus,
        BackdropFilter,
        ClipRect,
        IgnorePointer,
        Icon;
import 'package:material_ui/material_ui.dart'
    show
        BorderRadius,
        BoxConstraints,
        BuildContext,
        Color,
        ConstrainedBox,
        Curves,
        EdgeInsets,
        MediaQuery,
        Navigator,
        Offset,
        Padding,
        Positioned,
        Radius,
        RouteSettings,
        SafeArea,
        SizedBox,
        Stack,
        Text,
        TimeOfDay,
        Widget,
        WidgetBuilder,
        showTimePicker;
import 'package:shadcn_ui/shadcn_ui.dart'
    show
        Animate,
        FadeEffect,
        LucideIcons,
        ScaleEffect,
        ShadAnimate,
        ShadButton,
        ShadDialog,
        ShadDialogRoute,
        ShadDialogVariant,
        ShadSheet,
        ShadSheetInheritedWidget,
        ShadSheetSide,
        ShadTheme,
        SlideEffect,
        ShadPosition;

/// Default blur intensity applied to background content behind dialogs and sheets.
const double kDefaultDialogBlurSigma = 8.0;

/// Default semi-transparent barrier color so the blurred backdrop remains visible.
const Color kDefaultDialogBarrierColor = Color(0x66000000);

/// Shows a modal dialog using [ShadDialogRoute] and applies an animated
/// [BackdropFilter] blur to the content behind it.
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color barrierColor = kDefaultDialogBarrierColor,
  String barrierLabel = '',
  bool useRootNavigator = true,
  RouteSettings? routeSettings,
  Offset? anchorPoint,
  ShadDialogVariant variant = ShadDialogVariant.primary,
  bool opaque = false,
  double blurSigma = kDefaultDialogBlurSigma,
}) {
  final theme = ShadTheme.of(context);
  final effectiveDialogTheme = switch (variant) {
    ShadDialogVariant.primary => theme.primaryDialogTheme,
    ShadDialogVariant.alert => theme.alertDialogTheme,
  };

  final effectiveAnimateIn =
      effectiveDialogTheme.animateIn ??
      const [
        FadeEffect(),
        ScaleEffect(begin: Offset(.95, .95), end: Offset(1, 1)),
      ];

  final effectiveAnimateOut =
      effectiveDialogTheme.animateOut ??
      const [
        FadeEffect(begin: 1, end: 0),
        ScaleEffect(begin: Offset(1, 1), end: Offset(.95, .95)),
      ];

  return _pushBlurredShadDialog<T>(
    context: context,
    builder: builder,
    barrierDismissible: barrierDismissible,
    barrierColor: barrierColor,
    barrierLabel: barrierLabel,
    useRootNavigator: useRootNavigator,
    routeSettings: routeSettings,
    anchorPoint: anchorPoint,
    opaque: opaque,
    blurSigma: blurSigma,
    animateIn: effectiveAnimateIn,
    animateOut: effectiveAnimateOut,
  );
}

Future<T?> _pushBlurredShadDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  required bool barrierDismissible,
  required Color barrierColor,
  required String barrierLabel,
  required bool useRootNavigator,
  required RouteSettings? routeSettings,
  required Offset? anchorPoint,
  required bool opaque,
  required double blurSigma,
  required dynamic animateIn,
  required dynamic animateOut,
}) {
  Duration maxCompletionDuration(dynamic effects) {
    var max = Duration.zero;
    for (final effect in effects as Iterable<dynamic>) {
      final delay = (effect.delay as Duration?) ?? Duration.zero;
      final duration =
          (effect.duration as Duration?) ?? Animate.defaultDuration;
      final total = delay + duration;
      if (total > max) max = total;
    }
    return max;
  }

  return Navigator.of(context, rootNavigator: useRootNavigator).push<T>(
    ShadDialogRoute<T>(
      pageBuilder: builder,
      barrierColor: barrierColor,
      barrierDismissible: barrierDismissible,
      barrierLabel: barrierLabel,
      anchorPoint: anchorPoint,
      settings: routeSettings,
      opaque: opaque,
      transitionDuration: maxCompletionDuration(animateIn),
      reverseTransitionDuration: maxCompletionDuration(animateOut),
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        final animatedChild = animation.status == AnimationStatus.completed
            ? child
            : ShadAnimate(
                effects: animation.status == AnimationStatus.forward
                    ? animateIn
                    : animateOut,
                child: child,
              );

        if (blurSigma <= 0) {
          return animatedChild;
        }

        return Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: animation,
                  builder: (context, _) {
                    final sigma =
                        blurSigma * Curves.easeOut.transform(animation.value);
                    if (sigma <= 0.01) {
                      return const SizedBox.shrink();
                    }
                    return ClipRect(
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                        child: const SizedBox.expand(),
                      ),
                    );
                  },
                ),
              ),
            ),
            Positioned.fill(child: animatedChild),
          ],
        );
      },
    ),
  );
}

/// Shows a modal sheet with a blurred backdrop matching [showAppDialog].
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  ShadSheetSide? side,
  String barrierLabel = '',
  Color barrierColor = kDefaultDialogBarrierColor,
  bool useRootNavigator = false,
  bool isDismissible = true,
  RouteSettings? routeSettings,
  Offset? anchorPoint,
  bool? opaque = false,
  double blurSigma = kDefaultDialogBlurSigma,
}) {
  final theme = ShadTheme.of(context);
  final effectiveSide = side ?? theme.sheetTheme.side ?? ShadSheetSide.bottom;

  final defaultAnimateIn = switch (effectiveSide) {
    ShadSheetSide.top => const SlideEffect(
      begin: Offset(0, -1),
      end: Offset.zero,
      duration: ShadSheet.defaultEnterDuration,
      curve: ShadSheet.defaultAnimationCurve,
    ),
    ShadSheetSide.bottom => const SlideEffect(
      begin: Offset(0, 1),
      end: Offset.zero,
      duration: ShadSheet.defaultEnterDuration,
      curve: ShadSheet.defaultAnimationCurve,
    ),
    ShadSheetSide.left => const SlideEffect(
      begin: Offset(-1, 0),
      end: Offset.zero,
      duration: ShadSheet.defaultEnterDuration,
      curve: ShadSheet.defaultAnimationCurve,
    ),
    ShadSheetSide.right => const SlideEffect(
      begin: Offset(1, 0),
      end: Offset.zero,
      duration: ShadSheet.defaultEnterDuration,
      curve: ShadSheet.defaultAnimationCurve,
    ),
  };

  final defaultAnimateOut = switch (effectiveSide) {
    ShadSheetSide.top => const SlideEffect(
      begin: Offset.zero,
      end: Offset(0, -1),
      duration: ShadSheet.defaultExitDuration,
      curve: ShadSheet.defaultAnimationCurve,
    ),
    ShadSheetSide.bottom => const SlideEffect(
      begin: Offset.zero,
      end: Offset(0, 1),
      duration: ShadSheet.defaultExitDuration,
      curve: ShadSheet.defaultAnimationCurve,
    ),
    ShadSheetSide.left => const SlideEffect(
      begin: Offset.zero,
      end: Offset(-1, 0),
      duration: ShadSheet.defaultExitDuration,
      curve: ShadSheet.defaultAnimationCurve,
    ),
    ShadSheetSide.right => const SlideEffect(
      begin: Offset.zero,
      end: Offset(1, 0),
      duration: ShadSheet.defaultExitDuration,
      curve: ShadSheet.defaultAnimationCurve,
    ),
  };

  return _pushBlurredShadDialog<T>(
    context: context,
    opaque: opaque ?? false,
    barrierColor: barrierColor,
    barrierLabel: barrierLabel,
    barrierDismissible: isDismissible,
    useRootNavigator: useRootNavigator,
    routeSettings: routeSettings,
    anchorPoint: anchorPoint,
    blurSigma: blurSigma,
    animateIn: theme.sheetTheme.animateIn ?? [defaultAnimateIn],
    animateOut: theme.sheetTheme.animateOut ?? [defaultAnimateOut],
    builder: (context) {
      final viewInsets = MediaQuery.viewInsetsOf(context);
      final padding = switch (effectiveSide) {
        ShadSheetSide.bottom => EdgeInsets.only(bottom: viewInsets.bottom),
        ShadSheetSide.top => EdgeInsets.only(top: viewInsets.top),
        ShadSheetSide.left => EdgeInsets.only(left: viewInsets.left),
        ShadSheetSide.right => EdgeInsets.only(right: viewInsets.right),
      };
      final hasInset = padding != EdgeInsets.zero;
      return AnimatedPadding(
        duration: const Duration(milliseconds: 200),
        curve: Curves.linearToEaseOut,
        padding: padding,
        child: MediaQuery.removeViewInsets(
          context: context,
          removeBottom: hasInset,
          removeTop: hasInset,
          removeLeft: hasInset,
          removeRight: hasInset,
          child: ShadSheetInheritedWidget(
            side: effectiveSide,
            child: builder(context),
          ),
        ),
      );
    },
  );
}

/// Shows [contentBuilder] inside a centered [ShadDialog] on wide screens and a
/// draggable bottom [ShadSheet] on narrow screens, with a blurred backdrop.
Future<T?> showAppAdaptiveDialog<T>({
  required BuildContext context,
  required WidgetBuilder contentBuilder,
  Widget? title,
  Widget? description,
  List<Widget> actions = const [],
  double maxDialogWidth = 480,
  double blurSigma = kDefaultDialogBlurSigma,
}) {
  if (context.isWide) {
    return showAppDialog<T>(
      context: context,
      blurSigma: blurSigma,
      builder: (dialogContext) => ShadDialog(
        title: title,
        description: description,
        actions: actions,
        constraints: BoxConstraints(maxWidth: maxDialogWidth),
        radius: const BorderRadius.all(Radius.circular(16)),
        removeBorderRadiusWhenTiny: false,
        scrollable: true,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxDialogWidth),
          child: contentBuilder(dialogContext),
        ),
      ),
    );
  }

  return showAppSheet<T>(
    context: context,
    side: ShadSheetSide.bottom,
    blurSigma: blurSigma,
    builder: (sheetContext) {
      return SafeArea(
        bottom: false,
        child: ShadSheet(
          closeIconPosition: ShadPosition(top: 16, right: 16),
          title: title,
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.9,
          ),
          description: description,
          actions: actions,
          draggable: true,
          isScrollControlled: true,
          scrollable: true,
          radius: const BorderRadius.vertical(top: Radius.circular(16)),
          removeBorderRadiusWhenTiny: false,
          child: SafeArea(top: false, child: contentBuilder(sheetContext)),
        ),
      );
    },
  );
}

/// Shows a standardized alert confirmation dialog with a blurred backdrop.
Future<bool> showAppConfirmDialog({
  required BuildContext context,
  required String title,
  required String description,
  required String confirmLabel,
  String? cancelLabel,
  bool destructive = false,
  double blurSigma = kDefaultDialogBlurSigma,
}) async {
  final effectiveCancelLabel = cancelLabel ?? context.tr.cancel;
  final confirmed = await showAppDialog<bool>(
    context: context,
    variant: ShadDialogVariant.alert,
    blurSigma: blurSigma,
    builder: (dialogContext) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: ShadDialog.alert(
        constraints: const BoxConstraints(maxWidth: 420),
        radius: const BorderRadius.all(Radius.circular(16)),
        removeBorderRadiusWhenTiny: false,
        title: Text(title),
        description: Text(description),
        actions: [
          ShadButton.outline(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(effectiveCancelLabel),
          ),
          if (destructive)
            ShadButton.destructive(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(confirmLabel),
            )
          else
            ShadButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(confirmLabel),
            ),
        ],
      ),
    ),
  );

  return confirmed ?? false;
}

/// Shows Material's time picker with the app's blurred backdrop.
Future<TimeOfDay?> showAppTimePicker({
  required BuildContext context,
  required TimeOfDay initialTime,
  double blurSigma = kDefaultDialogBlurSigma,
}) {
  return showTimePicker(
    context: context,
    initialTime: initialTime,
    switchToInputEntryModeIcon: Icon(LucideIcons.keyboard),
    switchToTimerEntryModeIcon: Icon(LucideIcons.timer),
    barrierColor: kDefaultDialogBarrierColor,
    builder: (pickerContext, child) {
      if (child == null || blurSigma <= 0) {
        return child ?? const SizedBox.shrink();
      }
      return Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: ClipRect(
                child: BackdropFilter(
                  filter: ImageFilter.blur(
                    sigmaX: blurSigma,
                    sigmaY: blurSigma,
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
          Positioned.fill(child: child),
        ],
      );
    },
  );
}
