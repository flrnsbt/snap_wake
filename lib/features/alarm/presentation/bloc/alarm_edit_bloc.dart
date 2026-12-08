import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/domain/repositories/alarm_repository.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class AlarmEditBloc extends Bloc<AlarmEditEvent, AlarmEditState> {
  final AlarmRepository alarmRepository;
  final String _alarmId;
  final AlarmConfig? _initialConfig;

  AlarmEditBloc({
    required this.alarmRepository,
    required this._alarmId,
    this._initialConfig,
  }) : super(AlarmEditInitial()) {
    
  }
}

abstract final class AlarmEditEvent {
  const AlarmEditEvent();
}

abstract final class AlarmEditState extends Equatable {
  const AlarmEditState();

  @override
  List<Object?> get props => [];
}

final class  AlarmEditInitial extends AlarmEditState {}