import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/domain/repositories/alarm_repository.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

enum AlarmOverviewError { load, save, delete }

abstract final class AlarmOverviewEvent extends Equatable {
  const AlarmOverviewEvent();

  @override
  List<Object?> get props => [];
}

final class AlarmOverviewStarted extends AlarmOverviewEvent {
  const AlarmOverviewStarted();
}

final class AlarmOverviewRefreshRequested extends AlarmOverviewEvent {
  const AlarmOverviewRefreshRequested();
}

final class AlarmOverviewAlarmToggled extends AlarmOverviewEvent {
  const AlarmOverviewAlarmToggled({
    required this.alarm,
    required this.isEnabled,
  });

  final AlarmConfig alarm;
  final bool isEnabled;

  @override
  List<Object?> get props => [alarm, isEnabled];
}

final class AlarmOverviewAlarmDeleted extends AlarmOverviewEvent {
  const AlarmOverviewAlarmDeleted(this.alarmUID);

  final String alarmUID;

  @override
  List<Object?> get props => [alarmUID];
}

abstract final class AlarmOverviewState extends Equatable {
  const AlarmOverviewState();

  @override
  List<Object?> get props => [];
}

final class AlarmOverviewInitial extends AlarmOverviewState {
  const AlarmOverviewInitial();
}

final class AlarmOverviewLoading extends AlarmOverviewState {
  const AlarmOverviewLoading();
}

final class AlarmOverviewLoaded extends AlarmOverviewState {
  const AlarmOverviewLoaded({required this.alarms, this.error});

  final List<AlarmConfig> alarms;
  final AlarmOverviewError? error;

  @override
  List<Object?> get props => [alarms, error];
}

final class AlarmOverviewFailure extends AlarmOverviewState {
  const AlarmOverviewFailure({required this.error});

  final AlarmOverviewError error;

  @override
  List<Object?> get props => [error];
}

class AlarmOverviewBloc extends Bloc<AlarmOverviewEvent, AlarmOverviewState> {
  AlarmOverviewBloc({required this.alarmRepository})
    : super(const AlarmOverviewInitial()) {
    on<AlarmOverviewStarted>(_onStarted);
    on<AlarmOverviewRefreshRequested>(_onRefreshRequested);
    on<AlarmOverviewAlarmToggled>(_onAlarmToggled);
    on<AlarmOverviewAlarmDeleted>(_onAlarmDeleted);
  }

  final AlarmRepository alarmRepository;

  Future<void> _onStarted(
    AlarmOverviewStarted event,
    Emitter<AlarmOverviewState> emit,
  ) {
    return _loadAlarms(emit, showLoading: true);
  }

  Future<void> _onRefreshRequested(
    AlarmOverviewRefreshRequested event,
    Emitter<AlarmOverviewState> emit,
  ) {
    return _loadAlarms(emit, showLoading: state is! AlarmOverviewLoaded);
  }

  Future<void> _onAlarmToggled(
    AlarmOverviewAlarmToggled event,
    Emitter<AlarmOverviewState> emit,
  ) async {
    final currentState = state;
    if (currentState is! AlarmOverviewLoaded) return;

    final previousAlarms = currentState.alarms;
    final updatedAlarm = event.alarm.copyWith(isEnabled: event.isEnabled);
    final optimisticAlarms = previousAlarms
        .map((alarm) => alarm.uID == event.alarm.uID ? updatedAlarm : alarm)
        .toList();

    emit(AlarmOverviewLoaded(alarms: optimisticAlarms));

    try {
      await alarmRepository.saveAlarm(updatedAlarm);
    } catch (_) {
      if (isClosed) return;
      emit(
        AlarmOverviewLoaded(
          alarms: previousAlarms,
          error: AlarmOverviewError.save,
        ),
      );
      return;
    }

    await _loadAlarms(emit, showLoading: false);
  }

  Future<void> _onAlarmDeleted(
    AlarmOverviewAlarmDeleted event,
    Emitter<AlarmOverviewState> emit,
  ) async {
    final currentState = state;
    if (currentState is! AlarmOverviewLoaded) return;

    final previousAlarms = currentState.alarms;
    final optimisticAlarms = previousAlarms
        .where((alarm) => alarm.uID != event.alarmUID)
        .toList();

    emit(AlarmOverviewLoaded(alarms: optimisticAlarms));

    try {
      await alarmRepository.deleteAlarm(event.alarmUID);
    } catch (_) {
      if (isClosed) return;
      emit(
        AlarmOverviewLoaded(
          alarms: previousAlarms,
          error: AlarmOverviewError.delete,
        ),
      );
      return;
    }

    await _loadAlarms(emit, showLoading: false);
  }

  Future<void> _loadAlarms(
    Emitter<AlarmOverviewState> emit, {
    required bool showLoading,
  }) async {
    if (showLoading) emit(const AlarmOverviewLoading());

    try {
      final alarms = await alarmRepository.getAlarms();
      if (isClosed) return;
      emit(AlarmOverviewLoaded(alarms: alarms));
    } catch (_) {
      if (isClosed) return;
      final currentState = state;
      if (currentState is AlarmOverviewLoaded) {
        emit(
          AlarmOverviewLoaded(
            alarms: currentState.alarms,
            error: AlarmOverviewError.load,
          ),
        );
      } else {
        emit(const AlarmOverviewFailure(error: AlarmOverviewError.load));
      }
    }
  }
}
