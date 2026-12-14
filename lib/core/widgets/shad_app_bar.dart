import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart'
    show LucideIcons, ShadIconButton, ShadTheme;

/// A Material-free app bar built on Shadcn widgets.
///
/// Drop it into `Scaffold.appBar` like a regular `AppBar` — it implements
/// [PreferredSizeWidget]. Shows a back button when the route can be popped
/// (unless [leading] or [automaticallyImplyLeading] overrides it).
class ShadAppBar extends StatelessWidget implements PreferredSizeWidget {
  const ShadAppBar({
    super.key,
    this.title,
    this.leading,
    this.actions = const [],
    this.automaticallyImplyLeading = true,
    this.backgroundColor,
    this.foregroundColor,
  });

  static const double height = 56;

  /// The bar's title text.
  final String? title;

  /// Replaces the default back button. Pass `SizedBox.shrink()` to hide it.
  final Widget? leading;

  /// Widgets shown at the trailing edge of the bar.
  final List<Widget> actions;

  /// Whether to show a back button when the current route can be popped.
  final bool automaticallyImplyLeading;

  /// Bar background. Defaults to `ShadTheme` background.
  final Color? backgroundColor;

  /// Title and icon color. Defaults to `ShadTheme` foreground.
  final Color? foregroundColor;

  @override
  Size get preferredSize => const Size.fromHeight(height);

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final foreground = foregroundColor ?? theme.colorScheme.foreground;
    final ModalRoute<dynamic>? parentRoute = ModalRoute.of(context);

    final effectiveLeading =
        leading ??
        (automaticallyImplyLeading &&
                (parentRoute?.impliesAppBarDismissal ??
                    Navigator.canPop(context))
            ? ShadIconButton.ghost(
                icon: const Icon(LucideIcons.arrowLeft),
                foregroundColor: foreground,
                onPressed: () => context.pop(),
              )
            : null);

    return Container(
      height: height,
      color: backgroundColor ?? theme.colorScheme.background,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              children: [
                ?effectiveLeading,
                if (title != null)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        title!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.h4.copyWith(color: foreground),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          for (final action in actions) ...[const SizedBox(width: 4), action],
        ],
      ),
    );
  }
}
