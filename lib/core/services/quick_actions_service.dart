import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:quick_actions/quick_actions.dart';

class QuickActionsService {
  final _quickActions = QuickActions();

  void _newAlarm() {
    assert(_routerConfig != null);
    _routerConfig!.push('/alarms/new');
  }

  GoRouter? _routerConfig;

  Future<void> initialize(GoRouter routerConfig) async {
    if (kIsWeb) {
      throw UnsupportedError('web platform not supported');
    }
    _routerConfig = routerConfig;
    _quickActions.initialize((String shortcutType) {
      switch (shortcutType) {
        case 'new_alarm':
          _newAlarm();
      }
    });
    await _quickActions.setShortcutItems([
      const ShortcutItem(
        type: 'new_alarm',
        localizedTitle: 'New Alarm',
        icon: 'ic_alarm_add',
      ),
    ]);
  }

  void clear() {
    _routerConfig = null;
    _quickActions.clearShortcutItems();
  }
}
