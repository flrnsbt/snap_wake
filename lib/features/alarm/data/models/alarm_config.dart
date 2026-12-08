import 'package:ai_alarm/features/alarm/data/models/alarm_challenge.dart';
import 'package:equatable/equatable.dart';

class AlarmConfig extends Equatable {
  const AlarmConfig({
    this.label = '',
    required this.hour,
    required this.minute,
    this.isEnabled = true,
    this.repeatDays = const [],
    this.challenges = const [],
  }) : assert(hour >= 0 && hour < 24),
       assert(minute >= 0 && minute < 60);

  final String label;
  final int hour;
  final int minute;
  final bool isEnabled;
  final List<int> repeatDays;

  /// Tasks that must all be completed, in order, to snooze the alarm.
  final List<AlarmChallenge> challenges;

  String get uID =>
      '$hour:$minute:${_normalizeRepeatDays(repeatDays).join('')}';

  AlarmConfig copyWith({
    String? label,
    int? hour,
    int? minute,
    bool? isEnabled,
    List<int>? repeatDays,
    List<AlarmChallenge>? challenges,
  }) {
    return AlarmConfig(
      label: label ?? this.label,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      isEnabled: isEnabled ?? this.isEnabled,
      repeatDays: repeatDays == null
          ? this.repeatDays
          : _normalizeRepeatDays(repeatDays),
      challenges: challenges ?? this.challenges,
    );
  }

  Map<String, Object?> toJson() {
    return {
      'label': label,
      'hour': hour,
      'minute': minute,
      'isEnabled': isEnabled,
      'repeatDays': _normalizeRepeatDays(repeatDays),
      'challenges': [for (final challenge in challenges) challenge.toJson()],
    };
  }

  factory AlarmConfig.fromJson(Map<String, Object?> json) {
    final hour = _requiredInt(json, 'hour');
    final minute = _requiredInt(json, 'minute');
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
      throw const FormatException('Invalid alarm time');
    }

    return AlarmConfig(
      label: json['label'] is String ? json['label']! as String : '',
      hour: hour,
      minute: minute,
      isEnabled: json['isEnabled'] is bool ? json['isEnabled']! as bool : true,
      repeatDays: _normalizeRepeatDays(_repeatDaysFromJson(json['repeatDays'])),
      challenges: _challengesFromJson(json['challenges']),
    );
  }

  static List<AlarmChallenge> _challengesFromJson(Object? value) {
    if (value is! List) return const [];
    final challenges = <AlarmChallenge>[];
    for (final item in value) {
      if (item is! Map) continue;
      try {
        challenges.add(AlarmChallenge.fromJson(Map<String, Object?>.from(item)));
      } on FormatException {
        continue;
      } on TypeError {
        continue;
      }
    }
    return challenges;
  }

  static int _requiredInt(Map<String, Object?> json, String key) {
    final value = json[key];
    if (value is num) return value.toInt();
    throw FormatException('Missing or invalid alarm field: $key');
  }

  static List<int> _repeatDaysFromJson(Object? value) {
    if (value is! List) return const [];
    return value.whereType<num>().map((day) => day.toInt()).toList();
  }

  static List<int> _normalizeRepeatDays(Iterable<int> days) {
    return days.where((day) => day >= 1 && day <= 7).toSet().toList()..sort();
  }

  @override
  List<Object?> get props => [
    label,
    hour,
    minute,
    isEnabled,
    repeatDays,
    challenges,
  ];
}
