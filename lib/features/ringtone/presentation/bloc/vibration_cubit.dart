import 'package:ai_alarm/features/ringtone/data/repositories/vibration_repository.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class VibrationCubit extends Cubit<bool> {
  VibrationCubit(this._repository) : super(_repository.enabled);

  final VibrationRepository _repository;

  Future<void> setEnabled(bool enabled) async {
    await _repository.setEnabled(enabled);
    emit(enabled);
  }
}
