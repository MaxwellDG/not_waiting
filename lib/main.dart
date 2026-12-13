import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'theme/app_theme.dart';
import 'models/call_config.dart';
import 'services/storage_service.dart';
import 'services/voice_storage_service.dart';
import 'screens/launch_gate.dart';

// HomeScreen is shown by LaunchGate when saved data exists. The other
// earlier screens (LiveCallScreen, SavedTasksScreen,
// VoicesScreen, CreateVoiceScreen) are kept in lib/screens/ but are
// intentionally unreachable while the new app flow is being built.
// LaunchGate picks the first screen based on saved secure storage.

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => CallConfig()),
        ChangeNotifierProvider(create: (_) => StorageService()..load()),
        ChangeNotifierProvider(create: (_) => VoiceStorageService()..load()),
      ],
      child: const NotWaitingApp(),
    ),
  );
}

class NotWaitingApp extends StatelessWidget {
  const NotWaitingApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Not Waiting',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      home: const LaunchGate(),
    );
  }
}
