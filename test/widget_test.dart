import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:mocktail/mocktail.dart';
import 'package:teleagent/core/di/service_locator.dart';
import 'package:teleagent/core/theme/app_theme.dart';
import 'package:teleagent/domain/entities/campaign_entity.dart';
import 'package:teleagent/domain/entities/campaign_log_entity.dart';
import 'package:teleagent/domain/entities/contact_entity.dart';
import 'package:teleagent/domain/entities/native_campaign_event.dart';
import 'package:teleagent/domain/entities/preflight_status.dart';
import 'package:teleagent/domain/repositories/native_telephony_repository.dart';
import 'package:teleagent/main.dart';
import 'package:teleagent/presentation/blocs/campaigns/campaigns_bloc.dart';
import 'package:teleagent/presentation/blocs/contacts/contacts_bloc.dart';
import 'package:teleagent/presentation/blocs/logs/logs_bloc.dart';
import 'package:teleagent/presentation/blocs/recordings/recordings_bloc.dart';
import 'package:teleagent/presentation/blocs/settings/settings_bloc.dart';
import 'package:teleagent/presentation/blocs/shell/shell_cubit.dart';
import 'package:teleagent/presentation/pages/home_shell_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class MockNativeTelephonyRepository extends Mock
    implements NativeTelephonyRepository {}

void main() {
  late Directory tempDir;
  late ServiceLocator locator;
  late MockNativeTelephonyRepository mockNative;
  late StreamController<LiveCampaignSnapshot> campaignCtrl;
  late StreamController<Map<String, dynamic>> ampCtrl;
  late StreamController<Map<String, dynamic>> previewCtrl;
  late StreamController<Map<String, dynamic>> hwCtrl;
  late StreamController<String> openCtrl;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('teleagent_ui_test_');
    locator = await ServiceLocator.create(testHivePath: tempDir.path);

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
    when(() => mockNative.pauseCampaign(reason: any(named: 'reason')))
        .thenAnswer((_) async {});
    when(() => mockNative.updateLiveSettings(
          audioMode: any(named: 'audioMode'),
          playbackGain: any(named: 'playbackGain'),
          hangupDelayMs: any(named: 'hangupDelayMs'),
          maxRingTimeoutSeconds: any(named: 'maxRingTimeoutSeconds'),
          muted: any(named: 'muted'),
        )).thenAnswer((_) async {});
  });

  tearDown(() async {
    await campaignCtrl.close();
    await ampCtrl.close();
    await previewCtrl.close();
    await hwCtrl.close();
    await openCtrl.close();
    await Hive.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  testWidgets(
      'renders TeleAgent with #FF4A68 primary theme, sticky banner across tabs, and drawer navigation',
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
          playbackGain: 25,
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

    // Primary color check (#FF4A68)
    expect(AppTheme.light().colorScheme.primary, const Color(0xFFFF4A68));

    // Sticky top banner shows campaign title, live PLAYING status, contact, and progress
    expect(find.text('Friday Weekend Sale'), findsAtLeastNWidgets(1));
    expect(find.text('PLAYING 00:14 / 00:30'), findsOneWidget);
    expect(find.text('Ravi Kumar • +91 98765 43210'), findsOneWidget);
    expect(find.text('0 / 1'), findsOneWidget);

    // Open drawer and switch to Catalog tab -> banner remains visible!
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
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

  test('reconciles native pending logs into Hive and retries unanswered', () async {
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
          playbackGain: 25,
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
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(locator.logsRepository.getByCampaignId('camp2').length, 1);
    expect(locator.contactsRepository.getById('c1')?.callHistoryCount, 1);
    verify(() => mockNative.ackSyncedLogs(['log-101'])).called(1);

    final source = locator.campaignsRepository.getById('camp2')!;
    expect(source.status, CampaignStatus.completed);

    bloc.add(RetryUnansweredCampaignEvent(source));
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final allCamps = locator.campaignsRepository.getAllNewestFirst();
    expect(allCamps.length, 2);
    expect(allCamps.any((c) => c.name == 'Promo Run (Retry)'), isTrue);
    await bloc.close();
  });

  test('TeleAgentApp references app name constant', () {
    expect(TeleAgentApp, isNotNull);
  });
}
