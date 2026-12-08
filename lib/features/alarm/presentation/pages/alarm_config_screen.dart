import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:flutter/widgets.dart';

class AlarmConfigScreen extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    return const Placeholder();
  }
}

class AlarmConfigScreenBuilder extends StatelessWidget {
  const new({super.key, this.config});
  final AlarmConfig? config;

  const AlarmConfigScreenBuilder.edit({super.key, required this.config});

  const AlarmConfigScreenBuilder.create({super.key}) : config = null;

  @override
  Widget build(BuildContext context) {
    return const Placeholder();
  }
}
