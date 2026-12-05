class AppConstants {
  AppConstants._();

  static const String appName = 'TeleAgent';

  // Exact Hive box names
  static const String contactsBox = 'contacts_box';
  static const String recordingsBox = 'recordings_box';
  static const String campaignsBox = 'campaigns_box';
  static const String campaignLogsBox = 'campaign_logs_box';
  static const String settingsBox = 'settings_box';

  static const String settingsRecordKey = 'app_settings';

  // Native Platform Channels
  static const String methodChannel = 'sreeteja.dev.teleagent/telephony';
  static const String eventChannel = 'sreeteja.dev.teleagent/events';

  // Defaults
  static const int defaultCooldownSeconds = 60;
  static const int defaultWiredGainPercent = 25;
  static const int defaultSpeakerGainPercent = 80;
  static const int defaultHangupDelayMs = 1000;
  static const int defaultMaxRingTimeoutSeconds = 30;
  static const double fullListenThresholdPercent = 90.0;
}
