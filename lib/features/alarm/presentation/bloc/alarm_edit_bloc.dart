import 'package:ai_alarm/features/alarm/data/models/alarm_challenge.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/domain/repositories/alarm_repository.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

enum AlarmEditError { load, save, delete }

abstract final class AlarmEditEvent extends Equatable {
  const AlarmEditEvent();

  @override
  List<Object?> get props => [];
}

final class AlarmEditStarted extends AlarmEditEvent {
  const AlarmEditStarted();
}

final class AlarmEditLabelChanged extends AlarmEditEvent {
  const AlarmEditLabelChanged(this.label);

  final String label;

  @override
  List<Object?> get props => [label];
}

final class AlarmEditTimeChanged extends AlarmEditEvent {
  const AlarmEditTimeChanged({required this.hour, required this.minute});

  final int hour;
  final int minute;

  @override
  List<Object?> get props => [hour, minute];
}

final class AlarmEditRepeatDaysChanged extends AlarmEditEvent {
  const AlarmEditRepeatDaysChanged(this.repeatDays);

  final Set<int> repeatDays;

  @override
  List<Object?> get props => [repeatDays];
}

final class AlarmEditChallengesChanged extends AlarmEditEvent {
  const AlarmEditChallengesChanged(this.challenges);

  final List<AlarmChallenge> challenges;

  @override
  List<Object?> get props => [challenges];
}

final class AlarmEditRingtoneChanged extends AlarmEditEvent {
  const AlarmEditRingtoneChanged(this.ringtoneId);

  /// Null selects the default ringtone.
  final String? ringtoneId;

  @override
  List<Object?> get props => [ringtoneId];
}

final class AlarmEditVibrateChanged extends AlarmEditEvent {
  const AlarmEditVibrateChanged(this.vibrate);

  final bool vibrate;

  @override
  List<Object?> get props => [vibrate];
}

final class AlarmEditVibrationPatternChanged extends AlarmEditEvent {
  const AlarmEditVibrationPatternChanged(this.patternId);

  /// Null selects the default vibration pattern.
  final String? patternId;

  @override
  List<Object?> get props => [patternId];
}

final class AlarmEditFadeInChanged extends AlarmEditEvent {
  const AlarmEditFadeInChanged(this.fadeIn);

  final bool fadeIn;

  @override
  List<Object?> get props => [fadeIn];
}

final class AlarmEditEnabledChanged extends AlarmEditEvent {
  const AlarmEditEnabledChanged(this.isEnabled);

  final bool isEnabled;

  @override
  List<Object?> get props => [isEnabled];
}

final class AlarmEditSubmitted extends AlarmEditEvent {
  const AlarmEditSubmitted();
}

final class AlarmEditDeleteRequested extends AlarmEditEvent {
  const AlarmEditDeleteRequested();
}

abstract final class AlarmEditState extends Equatable {
  const AlarmEditState();

  @override
  List<Object?> get props => [];
}

final class AlarmEditLoading extends AlarmEditState {
  const AlarmEditLoading();
}

final class AlarmEditReady extends AlarmEditState {
  const AlarmEditReady({
    required this.alarm,
    required this.isEditing,
    this.isSaving = false,
    this.isDeleting = false,
    this.error,
  });

  final AlarmConfig alarm;
  final bool isEditing;
  final bool isSaving;
  final bool isDeleting;
  final AlarmEditError? error;

  AlarmEditReady copyWith({
    AlarmConfig? alarm,
    bool? isEditing,
    bool? isSaving,
    bool? isDeleting,
    AlarmEditError? error,
    bool clearError = false,
  }) {
    return AlarmEditReady(
      alarm: alarm ?? this.alarm,
      isEditing: isEditing ?? this.isEditing,
      isSaving: isSaving ?? this.isSaving,
      isDeleting: isDeleting ?? this.isDeleting,
      error: clearError ? null : error ?? this.error,
    );
  }

  @override
  List<Object?> get props => [alarm, isEditing, isSaving, isDeleting, error];
}

final class AlarmEditSaveSuccess extends AlarmEditState {
  const AlarmEditSaveSuccess(this.alarm);

  final AlarmConfig alarm;

  @override
  List<Object?> get props => [alarm];
}

final class AlarmEditDeleteSuccess extends AlarmEditState {
  const AlarmEditDeleteSuccess();
}

final class AlarmEditLoadFailure extends AlarmEditState {
  const AlarmEditLoadFailure();
}

class AlarmEditBloc extends Bloc<AlarmEditEvent, AlarmEditState> {
  AlarmEditBloc({
    required this.alarmRepository,
    this.alarmUID,
    this.initialConfig,
  }) : super(const AlarmEditLoading()) {
    on<AlarmEditStarted>(_onStarted);
    on<AlarmEditLabelChanged>(_onLabelChanged);
    on<AlarmEditTimeChanged>(_onTimeChanged);
    on<AlarmEditRepeatDaysChanged>(_onRepeatDaysChanged);
    on<AlarmEditChallengesChanged>(_onChallengesChanged);
    on<AlarmEditRingtoneChanged>(_onRingtoneChanged);
    on<AlarmEditVibrateChanged>(_onVibrateChanged);
    on<AlarmEditVibrationPatternChanged>(_onVibrationPatternChanged);
    on<AlarmEditFadeInChanged>(_onFadeInChanged);
    on<AlarmEditEnabledChanged>(_onEnabledChanged);
    on<AlarmEditSubmitted>(_onSubmitted);
    on<AlarmEditDeleteRequested>(_onDeleteRequested);
  }

  final AlarmRepository alarmRepository;
  final String? alarmUID;
  final AlarmConfig? initialConfig;

  Future<void> _onStarted(
    AlarmEditStarted event,
    Emitter<AlarmEditState> emit,
  ) async {
    AlarmConfig? alarm = initialConfig;
    final storedUID = alarmUID;

    if (alarm == null && storedUID != null) {
      try {
        alarm = await alarmRepository.getAlarm(storedUID);
      } catch (_) {
        if (!isClosed) emit(const AlarmEditLoadFailure());
        return;
      }
      if (alarm == null) {
        if (!isClosed) emit(const AlarmEditLoadFailure());
        return;
      }
    }

    alarm ??= _createAlarm();
    if (isClosed) return;

    emit(
      AlarmEditReady(
        alarm: alarm,
        isEditing: initialConfig != null || alarmUID != null,
      ),
    );
  }

  void _onLabelChanged(
    AlarmEditLabelChanged event,
    Emitter<AlarmEditState> emit,
  ) {
    final currentState = state;
    if (currentState is! AlarmEditReady) return;

    emit(
      currentState.copyWith(
        alarm: currentState.alarm.copyWith(label: event.label),
      ),
    );
  }

  void _onTimeChanged(
    AlarmEditTimeChanged event,
    Emitter<AlarmEditState> emit,
  ) {
    if (event.hour < 0 ||
        event.hour > 23 ||
        event.minute < 0 ||
        event.minute > 59) {
      return;
    }

    final currentState = state;
    if (currentState is! AlarmEditReady) return;

    emit(
      currentState.copyWith(
        alarm: currentState.alarm.copyWith(
          hour: event.hour,
          minute: event.minute,
        ),
      ),
    );
  }

  void _onRepeatDaysChanged(
    AlarmEditRepeatDaysChanged event,
    Emitter<AlarmEditState> emit,
  ) {
    final currentState = state;
    if (currentState is! AlarmEditReady) return;

    emit(
      currentState.copyWith(
        alarm: currentState.alarm.copyWith(
          repeatDays: event.repeatDays.toList(),
        ),
      ),
    );
  }

  void _onChallengesChanged(
    AlarmEditChallengesChanged event,
    Emitter<AlarmEditState> emit,
  ) {
    final currentState = state;
    if (currentState is! AlarmEditReady) return;

    emit(
      currentState.copyWith(
        alarm: currentState.alarm.copyWith(challenges: event.challenges),
      ),
    );
  }

  void _onRingtoneChanged(
    AlarmEditRingtoneChanged event,
    Emitter<AlarmEditState> emit,
  ) {
    final currentState = state;
    if (currentState is! AlarmEditReady) return;

    emit(
      currentState.copyWith(
        alarm: currentState.alarm.copyWith(ringtoneId: event.ringtoneId),
      ),
    );
  }

  void _onVibrateChanged(
    AlarmEditVibrateChanged event,
    Emitter<AlarmEditState> emit,
  ) {
    final currentState = state;
    if (currentState is! AlarmEditReady) return;

    emit(
      currentState.copyWith(
        alarm: currentState.alarm.copyWith(vibrate: event.vibrate),
      ),
    );
  }

  void _onVibrationPatternChanged(
    AlarmEditVibrationPatternChanged event,
    Emitter<AlarmEditState> emit,
  ) {
    final currentState = state;
    if (currentState is! AlarmEditReady) return;

    emit(
      currentState.copyWith(
        alarm: currentState.alarm.copyWith(vibrationPatternId: event.patternId),
      ),
    );
  }

  void _onFadeInChanged(
    AlarmEditFadeInChanged event,
    Emitter<AlarmEditState> emit,
  ) {
    final currentState = state;
    if (currentState is! AlarmEditReady) return;

    emit(
      currentState.copyWith(
        alarm: currentState.alarm.copyWith(fadeIn: event.fadeIn),
      ),
    );
  }

  void _onEnabledChanged(
    AlarmEditEnabledChanged event,
    Emitter<AlarmEditState> emit,
  ) {
    final currentState = state;
    if (currentState is! AlarmEditReady) return;

    emit(
      currentState.copyWith(
        alarm: currentState.alarm.copyWith(isEnabled: event.isEnabled),
      ),
    );
  }

  Future<void> _onSubmitted(
    AlarmEditSubmitted event,
    Emitter<AlarmEditState> emit,
  ) async {
    final currentState = state;
    if (currentState is! AlarmEditReady ||
        currentState.isSaving ||
        currentState.isDeleting) {
      return;
    }

    emit(currentState.copyWith(isSaving: true, clearError: true));

    try {
      final alarm = currentState.alarm.copyWith(
        label: currentState.alarm.label.trim(),
      );
      final savedAlarm = await alarmRepository.saveAlarm(
        alarm,
        previousUID: alarmUID ?? initialConfig?.uID,
      );
      if (isClosed) return;
      emit(AlarmEditSaveSuccess(savedAlarm));
    } catch (_) {
      if (isClosed) return;
      final latestState = state;
      if (latestState is AlarmEditReady) {
        emit(latestState.copyWith(isSaving: false, error: AlarmEditError.save));
      }
    }
  }

  Future<void> _onDeleteRequested(
    AlarmEditDeleteRequested event,
    Emitter<AlarmEditState> emit,
  ) async {
    final currentState = state;
    if (currentState is! AlarmEditReady ||
        !currentState.isEditing ||
        currentState.isSaving ||
        currentState.isDeleting) {
      return;
    }

    emit(currentState.copyWith(isDeleting: true, clearError: true));

    try {
      await alarmRepository.deleteAlarm(
        alarmUID ?? initialConfig?.uID ?? currentState.alarm.uID,
      );
      if (isClosed) return;
      emit(const AlarmEditDeleteSuccess());
    } catch (_) {
      if (isClosed) return;
      final latestState = state;
      if (latestState is AlarmEditReady) {
        emit(
          latestState.copyWith(isDeleting: false, error: AlarmEditError.delete),
        );
      }
    }
  }

  AlarmConfig _createAlarm() {
    final now = DateTime.now();
    return AlarmConfig(hour: now.hour, minute: now.minute);
  }
}
