import 'dart:typed_data';

import 'package:ai_alarm/features/ringtone/data/models/ringtone.dart';
import 'package:ai_alarm/features/ringtone/domain/repositories/ringtone_repository.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

abstract final class RingtoneEvent extends Equatable {
  const RingtoneEvent();

  @override
  List<Object?> get props => [];
}

final class RingtoneStarted extends RingtoneEvent {
  const RingtoneStarted();
}

final class RingtoneRefreshed extends RingtoneEvent {
  const RingtoneRefreshed();
}

final class RingtoneCustomAdded extends RingtoneEvent {
  const RingtoneCustomAdded({
    required this.name,
    required this.bytes,
    this.trimStartMs,
    this.trimEndMs,
  });

  final String name;
  final Uint8List bytes;
  final int? trimStartMs;
  final int? trimEndMs;

  @override
  List<Object?> get props => [name, bytes, trimStartMs, trimEndMs];
}

final class RingtoneDeleted extends RingtoneEvent {
  const RingtoneDeleted(this.id);

  final String id;

  @override
  List<Object?> get props => [id];
}

final class RingtoneDefaultChanged extends RingtoneEvent {
  const RingtoneDefaultChanged(this.id);

  /// Null resets to the built-in fallback.
  final String? id;

  @override
  List<Object?> get props => [id];
}

abstract final class RingtoneState extends Equatable {
  const RingtoneState();

  @override
  List<Object?> get props => [];
}

final class RingtoneLoading extends RingtoneState {
  const RingtoneLoading();
}

final class RingtoneLoaded extends RingtoneState {
  const RingtoneLoaded({
    required this.ringtones,
    required this.defaultRingtoneId,
    this.isMutating = false,
    this.error,
  });

  final List<Ringtone> ringtones;

  /// Effective default ID: the stored override or the first built-in.
  final String defaultRingtoneId;

  final bool isMutating;
  final Object? error;

  Ringtone? get defaultRingtone {
    for (final ringtone in ringtones) {
      if (ringtone.id == defaultRingtoneId) return ringtone;
    }
    return ringtones.isEmpty ? null : ringtones.first;
  }

  RingtoneLoaded copyWith({
    List<Ringtone>? ringtones,
    String? defaultRingtoneId,
    bool? isMutating,
    Object? error,
    bool clearError = false,
  }) {
    return RingtoneLoaded(
      ringtones: ringtones ?? this.ringtones,
      defaultRingtoneId: defaultRingtoneId ?? this.defaultRingtoneId,
      isMutating: isMutating ?? this.isMutating,
      error: clearError ? null : error ?? this.error,
    );
  }

  @override
  List<Object?> get props => [
    ringtones,
    defaultRingtoneId,
    isMutating,
    error,
  ];
}

final class RingtoneFailure extends RingtoneState {
  const RingtoneFailure(this.error);

  final Object error;

  @override
  List<Object?> get props => [error];
}

/// Root-level bloc managing the ringtone catalog: built-ins plus
/// user-added audio, and which one is the default.
class RingtoneBloc extends Bloc<RingtoneEvent, RingtoneState> {
  RingtoneBloc({required RingtoneRepository ringtoneRepository})
    : _repository = ringtoneRepository,
      super(const RingtoneLoading()) {
    on<RingtoneStarted>(_onStarted);
    on<RingtoneRefreshed>(_onRefreshed);
    on<RingtoneCustomAdded>(_onCustomAdded);
    on<RingtoneDeleted>(_onDeleted);
    on<RingtoneDefaultChanged>(_onDefaultChanged);
  }

  final RingtoneRepository _repository;

  Future<void> _onStarted(
    RingtoneStarted event,
    Emitter<RingtoneState> emit,
  ) {
    return _load(emit);
  }

  Future<void> _onRefreshed(
    RingtoneRefreshed event,
    Emitter<RingtoneState> emit,
  ) {
    return _load(emit);
  }

  Future<void> _load(Emitter<RingtoneState> emit) async {
    try {
      final ringtones = await _repository.getRingtones();
      final storedDefault = await _repository.getDefaultRingtoneID();
      final defaultId =
          storedDefault ?? (ringtones.isEmpty ? '' : ringtones.first.id);
      if (isClosed) return;
      emit(
        RingtoneLoaded(ringtones: ringtones, defaultRingtoneId: defaultId),
      );
    } catch (error) {
      if (isClosed) return;
      emit(RingtoneFailure(error));
    }
  }

  Future<void> _onCustomAdded(
    RingtoneCustomAdded event,
    Emitter<RingtoneState> emit,
  ) async {
    final current = state;
    if (current is! RingtoneLoaded) return;

    emit(current.copyWith(isMutating: true, clearError: true));
    try {
      await _repository.addCustomRingtone(
        name: event.name,
        bytes: event.bytes,
        trimStartMs: event.trimStartMs,
        trimEndMs: event.trimEndMs,
      );
      await _load(emit);
    } catch (error) {
      if (isClosed) return;
      final latest = state;
      if (latest is RingtoneLoaded) {
        emit(latest.copyWith(isMutating: false, error: error));
      }
    }
  }

  Future<void> _onDeleted(
    RingtoneDeleted event,
    Emitter<RingtoneState> emit,
  ) async {
    final current = state;
    if (current is! RingtoneLoaded) return;

    emit(current.copyWith(isMutating: true, clearError: true));
    try {
      await _repository.deleteRingtone(event.id);
      await _load(emit);
    } catch (error) {
      if (isClosed) return;
      final latest = state;
      if (latest is RingtoneLoaded) {
        emit(latest.copyWith(isMutating: false, error: error));
      }
    }
  }

  Future<void> _onDefaultChanged(
    RingtoneDefaultChanged event,
    Emitter<RingtoneState> emit,
  ) async {
    final current = state;
    if (current is! RingtoneLoaded) return;

    emit(current.copyWith(isMutating: true, clearError: true));
    try {
      await _repository.setDefaultRingtone(event.id);
      final storedDefault = await _repository.getDefaultRingtoneID();
      final defaultId =
          storedDefault ??
          (current.ringtones.isEmpty ? '' : current.ringtones.first.id);
      if (isClosed) return;
      emit(
        RingtoneLoaded(
          ringtones: current.ringtones,
          defaultRingtoneId: defaultId,
          isMutating: false,
        ),
      );
    } catch (error) {
      if (isClosed) return;
      emit(current.copyWith(isMutating: false, error: error));
    }
  }
}
