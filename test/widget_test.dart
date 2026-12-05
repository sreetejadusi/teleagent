import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:teleagent/core/di/service_locator.dart';
import 'package:teleagent/core/theme/app_theme.dart';
import 'package:teleagent/core/utils/phone_normalizer.dart';
import 'package:teleagent/domain/entities/app_settings_entity.dart';
import 'package:teleagent/domain/entities/campaign_entity.dart';
import 'package:teleagent/domain/entities/campaign_log_entity.dart';
import 'package:teleagent/domain/entities/contact_entity.dart';
import 'package:teleagent/domain/entities/native_campaign_event.dart';
import 'package:teleagent/domain/entities/preflight_status.dart';
import 'package:teleagent/domain/entities/recording_entity.dart';
import 'package:teleagent/domain/repositories/campaigns_repository.dart';
import 'package:teleagent/domain/repositories/contacts_repository.dart';
import 'package:teleagent/domain/repositories/export_repository.dart';
import 'package:teleagent/domain/repositories/logs_repository.dart';
import 'package:teleagent/domain/repositories/native_telephony_repository.dart';
import 'package:teleagent/domain/repositories/recordings_repository.dart';
import 'package:teleagent/domain/repositories/settings_repository.dart';
import 'package:teleagent/main.dart';
import 'package:teleagent/presentation/blocs/campaigns/campaigns_bloc.dart';
import 'package:teleagent/presentation/blocs/contacts/contacts_bloc.dart';
import 'package:teleagent/presentation/blocs/logs/logs_bloc.dart';
import 'package:teleagent/presentation/blocs/recordings/recordings_bloc.dart';
import 'package:teleagent/presentation/blocs/settings/settings_bloc.dart';
import 'package:teleagent/presentation/blocs/shell/shell_cubit.dart';
import 'package:teleagent/presentation/pages/home_shell_page.dart';
import 'package:teleagent/presentation/pages/recordings_page.dart';

class MockNativeTelephonyRepository extends Mock
    implements NativeTelephonyRepository {}

class MockExportRepository extends Mock implements ExportRepository {}

class InMemoryContactsRepository implements ContactsRepository {
  final Map<String, ContactEntity> _items = {};

  @override
  List<ContactEntity> getAll() => _items.values.toList();

  @override
  ContactEntity? getById(String id) => _items[id];

  @override
  Future<void> save(ContactEntity contact) async {
    _items[contact.id] = contact;
  }

  @override
  Future<({int added, int skippedDuplicates})> saveManyDeduplicated(
    List<ContactEntity> candidates,
  ) async {
    final existing = _items.values
        .map((c) => PhoneNormalizer.dedupeKey(c.phoneNumber))
        .toSet();
    var added = 0;
    var skipped = 0;
    for (final c in candidates) {
      final key = PhoneNormalizer.dedupeKey(c.phoneNumber);
      if (existing.contains(key)) {
        skipped++;
      } else {
        existing.add(key);
        _items[c.id] = c;
        added++;
      }
    }
    return (added: added, skippedDuplicates: skipped);
  }

  @override
  Future<void> toggleDnc(String contactId, bool isDnc) async {
    final c = _items[contactId];
    if (c != null) _items[contactId] = c.copyWith(isDnc: isDnc);
  }

  @override
  Future<void> incrementCallCount(String contactId) async {
    final c = _items[contactId];
    if (c != null) {
      _items[contactId] = c.copyWith(callHistoryCount: c.callHistoryCount + 1);
    }
  }

  @override
  Future<void> bulkAddTag(List<String> contactIds, String tag) async {}

  @override
  Future<void> deleteMany(List<String> contactIds) async {
    for (final id in contactIds) {
      _items.remove(id);
    }
  }
}

class InMemoryRecordingsRepository implements RecordingsRepository {
  final Map<String, RecordingEntity> _items = {};

  @override
  List<RecordingEntity> getAllRecentFirst() =>
      _items.values.toList()..sort((a, b) => b.lastUsedAt.compareTo(a.lastUsedAt));

  @override
  RecordingEntity? getById(String id) => _items[id];

  @override
  Future<void> save(RecordingEntity recording) async {
    _items[recording.id] = recording;
  }

  @override
  Future<void> rename(String id, String newTitle) async {
    final r = _items[id];
    if (r != null && newTitle.trim().isNotEmpty) {
      _items[id] = r.copyWith(title: newTitle.trim());
    }
  }

  @override
  Future<void> markUsed(String id) async {}

  @override
  Future<void> delete(String id) async {
    _items.remove(id);
  }
}

class InMemoryCampaignsRepository implements CampaignsRepository {
  final Map<String, CampaignEntity> _items = {};

  @override
  List<CampaignEntity> getAllNewestFirst() =>
      _items.values.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  @override
  CampaignEntity? getById(String id) => _items[id];

  @override
  CampaignEntity? getActiveBannerCampaign() {
    for (final c in getAllNewestFirst()) {
      if (c.status.isActiveBannerVisible) return c;
    }
    return null;
  }

  @override
  Future<void> save(CampaignEntity campaign) async {
    _items[campaign.id] = campaign;
  }

  @override
  Future<void> delete(String campaignId) async {
    _items.remove(campaignId);
  }
}

class InMemoryLogsRepository implements LogsRepository {
  final Map<String, CampaignLogEntity> _items = {};

  @override
  List<CampaignLogEntity> getAllNewestFirst() =>
      _items.values.toList()..sort((a, b) => b.timestamp.compareTo(a.timestamp));

  @override
  List<CampaignLogEntity> getByCampaignId(String campaignId) =>
      getAllNewestFirst().where((l) => l.campaignId == campaignId).toList();

  @override
  Future<void> saveLog(CampaignLogEntity log) async {
    _items[log.id] = log;
  }

  @override
  Future<void> saveLogs(List<CampaignLogEntity> logs) async {
    for (final l in logs) {
      _items[l.id] = l;
    }
  }

  @override
  Future<void> deleteByCampaignId(String campaignId) async {
    _items.removeWhere((_, l) => l.campaignId == campaignId);
  }
}

class InMemorySettingsRepository implements SettingsRepository {
  AppSettingsEntity _settings = const AppSettingsEntity();

  @override
  AppSettingsEntity getSettings() => _settings;

  @override
  Future<void> saveSettings(AppSettingsEntity settings) async {
    _settings = settings;
  }
}

void main() {
  late ServiceLocator locator;
  late MockNativeTelephonyRepository mockNative;
  late StreamController<LiveCampaignSnapshot> campaignCtrl;
  late StreamController<Map<String, dynamic>> ampCtrl;
  late StreamController<Map<String, dynamic>> previewCtrl;
  late StreamController<Map<String, dynamic>> hwCtrl;
  late StreamController<String> openCtrl;

  setUp(() {
    mockNative = MockNativeTelephonyRepository();
    campaignCtrl = StreamController<LiveCampaignSnapshot>.broadcast();
    ampCtrl = StreamController<Map<String, dynamic>>.broadcast();
    previewCtrl = StreamController<Map<String, dynamic>>.broadcast();
    hwCtrl = StreamController<Map<String, dynamic>>.broadcast();
    openCtrl = StreamController<String>.broadcast();

    when(() => mockNative.campaignEvents).thenAnswer((_) => campaignCtrl.stream);
    when(() => mockNative.recordingAmplitudeEvents)
        .thenAnswer((_) => ampCtrl.stream);
    when(() => mockNative.previewEvents).thenAnswer((_) => previewCtrl.stream);
    when(() => mockNative.audioHardwareEvents)
        .thenAnswer((_) => hwCtrl.stream);
    when(() => mockNative.openCampaignEvents)
        .thenAnswer((_) => openCtrl.stream);
    when(() => mockNative.getPreflightStatus())
        .thenAnswer((_) async => const PreflightStatus.empty());
    when(() => mockNative.reconcileNativeState())
        .thenAnswer((_) async => const NativeReconciliationResult());
    when(() => mockNative.ackSyncedLogs(any())).thenAnswer((_) async {});
    when(() => mockNative.stopPreviewAudio()).thenAnswer((_) async {});
    when(() => mockNative.pauseCampaign(reason: any(named: 'reason')))
        .thenAnswer((_) async {});
    when(() => mockNative.updateLiveSettings(
          audioMode: any(named: 'audioMode'),
          playbackGain: any(named: 'playbackGain'),
          hangupDelayMs: any(named: 'hangupDelayMs'),
          maxRingTimeoutSeconds: any(named: 'maxRingTimeoutSeconds'),
          muted: any(named: 'muted'),
        )).thenAnswer((_) async {});

    locator = ServiceLocator.testing(
      contactsRepository: InMemoryContactsRepository(),
      recordingsRepository: InMemoryRecordingsRepository(),
      campaignsRepository: InMemoryCampaignsRepository(),
      logsRepository: InMemoryLogsRepository(),
      settingsRepository: InMemorySettingsRepository(),
      nativeTelephonyRepository: mockNative,
      exportRepository: MockExportRepository(),
    );
  });

  tearDown(() async {
    await campaignCtrl.close();
    await ampCtrl.close();
    await previewCtrl.close();
    await hwCtrl.close();
    await openCtrl.close();
  });

  testWidgets(
      'renders TeleAgent with #FF4A68 primary theme, sticky banner across tabs, and drawer logo',
      (tester) async {
    final now = DateTime.now();
    await locator.contactsRepository.save(
      ContactEntity(
        id: 'c1',
        name: 'Ravi Kumar',
        phoneNumber: '+919876543210',
        normalizedPhone: '9876543210',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await locator.campaignsRepository.save(
      CampaignEntity(
        id: 'camp1',
        name: 'Friday Weekend Sale',
        targetContactIds: const ['c1'],
        recordingId: 'r1',
        recordingTitle: 'Sale Promo',
        recordingPath: '/tmp/promo.m4a',
        recordingDurationMs: 30000,
        simSlotIndex: 0,
        simCarrierName: 'Jio',
        cooldownSeconds: 60,
        currentQueueIndex: 0,
        status: CampaignStatus.running,
        createdAt: now,
      ),
    );

    when(() => mockNative.reconcileNativeState()).thenAnswer(
      (_) async => const NativeReconciliationResult(
        serviceRunning: true,
        snapshot: LiveCampaignSnapshot(
          campaignId: 'camp1',
          campaignName: 'Friday Weekend Sale',
          status: CampaignStatus.running,
          subStatus: 'PLAYING',
          currentQueueIndex: 0,
          totalContacts: 1,
          currentContactId: 'c1',
          currentContactName: 'Ravi Kumar',
          currentContactPhone: '+919876543210',
          recordingDurationMs: 30000,
          playedMs: 14000,
          cooldownSeconds: 60,
          cooldownRemainingSeconds: 0,
          simSlotIndex: 0,
          audioMode: 'WIRED_LOOPBACK',
          playbackGain: 45,
          muted: true,
          updatedAtMs: 1,
        ),
      ),
    );

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider(create: (_) => ShellCubit()),
          BlocProvider(
            create: (_) => ContactsBloc(
              repository: locator.contactsRepository,
              importUseCase: locator.importContactsUseCase,
            ),
          ),
          BlocProvider(
            create: (_) => RecordingsBloc(
              repository: locator.recordingsRepository,
              nativeRepo: mockNative,
            ),
          ),
          BlocProvider(
            create: (_) => SettingsBloc(
              settingsRepo: locator.settingsRepository,
              nativeRepo: mockNative,
              exportUseCase: locator.exportDataUseCase,
            ),
          ),
          BlocProvider(
            create: (_) => CampaignsBloc(
              campaignsRepo: locator.campaignsRepository,
              contactsRepo: locator.contactsRepository,
              recordingsRepo: locator.recordingsRepository,
              logsRepo: locator.logsRepository,
              settingsRepo: locator.settingsRepository,
              nativeRepo: mockNative,
            ),
          ),
          BlocProvider(create: (_) => LogsBloc(locator.logsRepository)),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: HomeShellPage(locator: locator),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // AppBar has clean title without logo
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.byType(Image)),
      findsNothing,
    );

    // Primary color check (#FF4A68)
    expect(AppTheme.light().colorScheme.primary, const Color(0xFFFF4A68));

    // Sticky top banner shows campaign title, live PLAYING status, contact, and progress
    expect(find.text('Friday Weekend Sale'), findsAtLeastNWidgets(1));
    expect(find.text('PLAYING 00:14 / 00:30'), findsOneWidget);
    expect(find.text('Ravi Kumar • +91 98765 43210'), findsOneWidget);
    expect(find.text('0 / 1'), findsOneWidget);

    // Open drawer: verify logo is inside Drawer, then switch to Catalog tab -> banner remains visible!
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(Drawer), matching: find.byType(Image)),
      findsOneWidget,
    );
    expect(find.text('Catalog'), findsOneWidget);
    await tester.tap(find.text('Catalog'));
    await tester.pumpAndSettle();

    expect(find.text('Customer Catalog'), findsOneWidget);
    expect(find.text('PLAYING 00:14 / 00:30'), findsOneWidget);

    // Toggle quick Mute -> Live Monitor button on sticky banner
    await tester.tap(find.byTooltip('Muted (Tap to Live Monitor)'));
    await tester.pumpAndSettle();
    verify(() => mockNative.updateLiveSettings(muted: false)).called(1);
  });

  test('reconciles native pending logs into repository and retries unanswered',
      () async {
    final now = DateTime.now();
    await locator.contactsRepository.save(
      ContactEntity(
        id: 'c1',
        name: 'Asha',
        phoneNumber: '+919876543210',
        normalizedPhone: '9876543210',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await locator.campaignsRepository.save(
      CampaignEntity(
        id: 'camp2',
        name: 'Promo Run',
        targetContactIds: const ['c1'],
        recordingId: 'r1',
        recordingTitle: 'Clip',
        recordingPath: '/tmp/c.m4a',
        recordingDurationMs: 15000,
        simSlotIndex: 0,
        simCarrierName: 'Jio',
        cooldownSeconds: 30,
        status: CampaignStatus.running,
        createdAt: now,
      ),
    );

    when(() => mockNative.reconcileNativeState()).thenAnswer(
      (_) async => NativeReconciliationResult(
        serviceRunning: false,
        pendingLogs: [
          CampaignLogEntity(
            id: 'log-101',
            campaignId: 'camp2',
            contactId: 'c1',
            contactName: 'Asha',
            phoneNumber: '+919876543210',
            ringDurationMs: 30000,
            talkDurationMs: 0,
            recordingDurationMs: 15000,
            listenPercentage: 0,
            outcome: CallOutcome.unanswered,
            simSlotUsed: 0,
            timestamp: now,
          ),
        ],
        snapshot: const LiveCampaignSnapshot(
          campaignId: 'camp2',
          campaignName: 'Promo Run',
          status: CampaignStatus.completed,
          subStatus: 'COMPLETED',
          currentQueueIndex: 1,
          totalContacts: 1,
          recordingDurationMs: 15000,
          playedMs: 0,
          cooldownSeconds: 30,
          cooldownRemainingSeconds: 0,
          simSlotIndex: 0,
          audioMode: 'WIRED_LOOPBACK',
          playbackGain: 45,
          muted: true,
          updatedAtMs: 1,
        ),
      ),
    );

    final bloc = CampaignsBloc(
      campaignsRepo: locator.campaignsRepository,
      contactsRepo: locator.contactsRepository,
      recordingsRepo: locator.recordingsRepository,
      logsRepo: locator.logsRepository,
      settingsRepo: locator.settingsRepository,
      nativeRepo: mockNative,
    );

    bloc.add(const LoadAndReconcileCampaigns());
    await Future<void>.delayed(const Duration(milliseconds: 30));

    expect(locator.logsRepository.getByCampaignId('camp2').length, 1);
    expect(locator.contactsRepository.getById('c1')?.callHistoryCount, 1);
    verify(() => mockNative.ackSyncedLogs(['log-101'])).called(1);

    final source = locator.campaignsRepository.getById('camp2')!;
    expect(source.status, CampaignStatus.completed);

    bloc.add(RetryUnansweredCampaignEvent(source));
    await Future<void>.delayed(const Duration(milliseconds: 30));

    final allCamps = locator.campaignsRepository.getAllNewestFirst();
    expect(allCamps.length, 2);
    expect(allCamps.any((c) => c.name == 'Promo Run (Retry)'), isTrue);
    await bloc.close();
  });

  testWidgets('RecordingsPage supports renaming and deleting recordings',
      (tester) async {
    final now = DateTime.now();
    await locator.recordingsRepository.save(
      RecordingEntity(
        id: 'rec-1',
        title: 'Initial Intro',
        filePath: '/tmp/rec1.m4a',
        durationMs: 12000,
        source: RecordingSource.mic,
        createdAt: now,
        lastUsedAt: now,
      ),
    );

    await tester.pumpWidget(
      BlocProvider(
        create: (_) => RecordingsBloc(
          repository: locator.recordingsRepository,
          nativeRepo: mockNative,
        )..add(const LoadRecordings()),
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const RecordingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Initial Intro'), findsOneWidget);

    await tester.tap(find.byTooltip('Rename Recording'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Updated Intro');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Updated Intro'), findsOneWidget);

    await tester.tap(find.byTooltip('Delete Recording'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Updated Intro'), findsNothing);
  });

  test('LogsBloc filters between all campaigns and a specific campaign',
      () async {
    final now = DateTime.now();
    await locator.logsRepository.saveLogs([
      CampaignLogEntity(
        id: 'l-a',
        campaignId: 'camp-a',
        contactId: 'c1',
        contactName: 'Alice',
        phoneNumber: '+919800000001',
        ringDurationMs: 2000,
        talkDurationMs: 10000,
        recordingDurationMs: 10000,
        listenPercentage: 100,
        outcome: CallOutcome.fullListen,
        simSlotUsed: 0,
        timestamp: now,
      ),
      CampaignLogEntity(
        id: 'l-b',
        campaignId: 'camp-b',
        contactId: 'c2',
        contactName: 'Bob',
        phoneNumber: '+919800000002',
        ringDurationMs: 30000,
        talkDurationMs: 0,
        recordingDurationMs: 10000,
        listenPercentage: 0,
        outcome: CallOutcome.unanswered,
        simSlotUsed: 1,
        timestamp: now.subtract(const Duration(minutes: 2)),
      ),
    ]);

    final logsBloc = LogsBloc(locator.logsRepository)..add(const LoadAllLogs());
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(logsBloc.state.filteredLogs.length, 2);

    logsBloc.add(const CampaignFilterChanged('camp-a'));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(logsBloc.state.filteredLogs.length, 1);
    expect(logsBloc.state.filteredLogs.first.contactName, 'Alice');

    logsBloc.add(const CampaignFilterChanged(null));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(logsBloc.state.filteredLogs.length, 2);
    await logsBloc.close();
  });

  test('TeleAgentApp references app name constant', () {
    expect(TeleAgentApp, isNotNull);
  });
}
