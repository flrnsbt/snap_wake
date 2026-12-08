import 'package:ai_alarm/core/services/storage_service.dart';
import 'package:ai_alarm/features/alarm/domain/repositories/alarm_repository.dart';

class AlarmRepositoryImpl implements AlarmRepository {
  @override
  final StorageService storageService;

  new(this.storageService);
}
