import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'core/constants/app_constants.dart';
import 'core/di/service_locator.dart';
import 'core/theme/app_theme.dart';
import 'presentation/blocs/campaigns/campaigns_bloc.dart';
import 'presentation/blocs/contacts/contacts_bloc.dart';
import 'presentation/blocs/logs/logs_bloc.dart';
import 'presentation/blocs/recordings/recordings_bloc.dart';
import 'presentation/blocs/settings/settings_bloc.dart';
import 'presentation/blocs/shell/shell_cubit.dart';
import 'presentation/pages/home_shell_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final locator = await ServiceLocator.create();
  runApp(TeleAgentApp(locator: locator));
}

class TeleAgentApp extends StatelessWidget {
  final ServiceLocator locator;

  const TeleAgentApp({super.key, required this.locator});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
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
            nativeRepo: locator.nativeTelephonyRepository,
          ),
        ),
        BlocProvider(
          create: (_) => SettingsBloc(
            settingsRepo: locator.settingsRepository,
            nativeRepo: locator.nativeTelephonyRepository,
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
            nativeRepo: locator.nativeTelephonyRepository,
          ),
        ),
        BlocProvider(
          create: (_) => LogsBloc(locator.logsRepository),
        ),
      ],
      child: MaterialApp(
        title: AppConstants.appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: ThemeMode.system,
        home: HomeShellPage(locator: locator),
      ),
    );
  }
}
