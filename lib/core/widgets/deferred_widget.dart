import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/core/widgets/shad_scaffold.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show CircularProgressIndicator;

/// Builds [builder] only after [loader] completes, so a Dart library imported
/// with `deferred as` stays unloaded until its UI is actually needed.
///
/// ```dart
/// DeferredWidget(
///   loader: myFeature.loadLibrary,
///   builder: (context) => myFeature.MyScreen(),
/// )
/// ```
class DeferredWidget extends StatefulWidget {
  const DeferredWidget({
    super.key,
    required this.loader,
    required this.builder,
  });

  /// Loads the deferred library (the generated `load` function of a
  /// `deferred as` import).
  final Future<void> Function() loader;

  /// Builds the deferred content. Only invoked after [loader] completes.
  final WidgetBuilder builder;

  @override
  State<DeferredWidget> createState() => _DeferredWidgetState();
}

class _DeferredWidgetState extends State<DeferredWidget> {
  bool _loaded = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await widget.loader();
      if (!mounted) return;
      setState(() {
        _loaded = true;
        _failed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loaded) return widget.builder(context);

    return ShadScaffold(
      body: Center(
        child: _failed
            ? Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 12,
                children: [
                  Text(context.tr.deferredLoadFailed),
                  GestureDetector(
                    onTap: () {
                      setState(() => _failed = false);
                      _load();
                    },
                    child: Text(context.tr.retry),
                  ),
                ],
              )
            : const CircularProgressIndicator(),
      ),
    );
  }
}
