import 'package:hive_flutter/hive_flutter.dart';
import '../../core/constants/app_constants.dart';
import '../models/hive_adapters.dart';

class HiveDatabase {
  final Box<ContactModel> contactsBox;
  final Box<RecordingModel> recordingsBox;
  final Box<CampaignModel> campaignsBox;
  final Box<CampaignLogModel> campaignLogsBox;
  final Box<AppSettingsModel> settingsBox;

  const HiveDatabase._({
    required this.contactsBox,
    required this.recordingsBox,
    required this.campaignsBox,
    required this.campaignLogsBox,
    required this.settingsBox,
  });

  static Future<HiveDatabase> init({String? testDirectoryPath}) async {
    if (testDirectoryPath != null) {
      Hive.init(testDirectoryPath);
    } else {
      await Hive.initFlutter();
    }

    registerAdapters();

    final contacts =
        await Hive.openBox<ContactModel>(AppConstants.contactsBox);
    final recordings =
        await Hive.openBox<RecordingModel>(AppConstants.recordingsBox);
    final campaigns =
        await Hive.openBox<CampaignModel>(AppConstants.campaignsBox);
    final logs =
        await Hive.openBox<CampaignLogModel>(AppConstants.campaignLogsBox);
    final settings =
        await Hive.openBox<AppSettingsModel>(AppConstants.settingsBox);

    return HiveDatabase._(
      contactsBox: contacts,
      recordingsBox: recordings,
      campaignsBox: campaigns,
      campaignLogsBox: logs,
      settingsBox: settings,
    );
  }

  static void registerAdapters() {
    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(ContactModelAdapter());
    }
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(RecordingModelAdapter());
    }
    if (!Hive.isAdapterRegistered(2)) {
      Hive.registerAdapter(CampaignModelAdapter());
    }
    if (!Hive.isAdapterRegistered(3)) {
      Hive.registerAdapter(CampaignLogModelAdapter());
    }
    if (!Hive.isAdapterRegistered(4)) {
      Hive.registerAdapter(AppSettingsModelAdapter());
    }
  }
}
