import 'package:hive/hive.dart';
import '../../core/constants/app_constants.dart';
import '../../domain/entities/app_settings_entity.dart';
import '../../domain/repositories/settings_repository.dart';
import '../models/hive_adapters.dart';

class HiveSettingsRepository implements SettingsRepository {
  final Box<AppSettingsModel> _box;

  HiveSettingsRepository(this._box);

  @override
  AppSettingsEntity getSettings() {
    final stored = _box.get(AppConstants.settingsRecordKey);
    return stored?.toEntity() ?? const AppSettingsEntity();
  }

  @override
  Future<void> saveSettings(AppSettingsEntity settings) async {
    await _box.put(
      AppConstants.settingsRecordKey,
      AppSettingsModel.fromEntity(settings),
    );
  }
}
