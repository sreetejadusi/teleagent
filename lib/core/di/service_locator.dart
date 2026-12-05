import '../../data/datasources/hive_database.dart';
import '../../data/datasources/native_telephony_datasource.dart';
import '../../data/repositories/export_repository_impl.dart';
import '../../data/repositories/hive_campaigns_repository.dart';
import '../../data/repositories/hive_contacts_repository.dart';
import '../../data/repositories/hive_logs_repository.dart';
import '../../data/repositories/hive_recordings_repository.dart';
import '../../data/repositories/hive_settings_repository.dart';
import '../../data/repositories/native_telephony_repository_impl.dart';
import '../../domain/repositories/campaigns_repository.dart';
import '../../domain/repositories/contacts_repository.dart';
import '../../domain/repositories/export_repository.dart';
import '../../domain/repositories/logs_repository.dart';
import '../../domain/repositories/native_telephony_repository.dart';
import '../../domain/repositories/recordings_repository.dart';
import '../../domain/repositories/settings_repository.dart';
import '../../domain/usecases/calculate_campaign_analytics_usecase.dart';
import '../../domain/usecases/export_data_usecase.dart';
import '../../domain/usecases/import_contacts_usecase.dart';

class ServiceLocator {
  final HiveDatabase? database;
  late final ContactsRepository contactsRepository;
  late final RecordingsRepository recordingsRepository;
  late final CampaignsRepository campaignsRepository;
  late final LogsRepository logsRepository;
  late final SettingsRepository settingsRepository;
  late final NativeTelephonyRepository nativeTelephonyRepository;
  late final ExportRepository exportRepository;

  late final ImportContactsUseCase importContactsUseCase;
  late final CalculateCampaignAnalyticsUseCase calculateAnalyticsUseCase;
  late final ExportDataUseCase exportDataUseCase;

  ServiceLocator._(HiveDatabase db) : database = db {
    contactsRepository = HiveContactsRepository(db.contactsBox);
    recordingsRepository = HiveRecordingsRepository(db.recordingsBox);
    campaignsRepository = HiveCampaignsRepository(db.campaignsBox);
    logsRepository = HiveLogsRepository(db.campaignLogsBox);
    settingsRepository = HiveSettingsRepository(db.settingsBox);
    nativeTelephonyRepository =
        NativeTelephonyRepositoryImpl(NativeTelephonyDataSource());
    exportRepository = ExportRepositoryImpl();

    importContactsUseCase = ImportContactsUseCase(contactsRepository);
    calculateAnalyticsUseCase = const CalculateCampaignAnalyticsUseCase();
    exportDataUseCase = ExportDataUseCase(
      exportRepository: exportRepository,
      campaignsRepository: campaignsRepository,
      logsRepository: logsRepository,
      contactsRepository: contactsRepository,
    );
  }

  ServiceLocator.testing({
    required this.contactsRepository,
    required this.recordingsRepository,
    required this.campaignsRepository,
    required this.logsRepository,
    required this.settingsRepository,
    required this.nativeTelephonyRepository,
    required this.exportRepository,
  }) : database = null {
    importContactsUseCase = ImportContactsUseCase(contactsRepository);
    calculateAnalyticsUseCase = const CalculateCampaignAnalyticsUseCase();
    exportDataUseCase = ExportDataUseCase(
      exportRepository: exportRepository,
      campaignsRepository: campaignsRepository,
      logsRepository: logsRepository,
      contactsRepository: contactsRepository,
    );
  }

  static Future<ServiceLocator> create({String? testHivePath}) async {
    final db = await HiveDatabase.init(testDirectoryPath: testHivePath);
    return ServiceLocator._(db);
  }
}
