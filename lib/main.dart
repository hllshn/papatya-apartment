import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'core/notifications.dart';
import 'core/push.dart';
import 'core/theme.dart';
import 'core/update_check.dart';
import 'data/demo_repository.dart';
import 'data/firestore_repository.dart';
import 'data/providers.dart';
import 'data/repository.dart';
import 'features/auth/auth_gate.dart';
import 'firebase_options.dart';

/// `flutter run --dart-define=DEMO=true` → Firebase'i atlayıp örnek verilerle açar.
const _forceDemo = bool.fromEnvironment('DEMO');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('tr_TR');

  Repository repo;
  if (_forceDemo) {
    repo = DemoRepository();
  } else {
    try {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
      repo = FirestoreRepository();
    } catch (e) {
      debugPrint('Firebase başlatılamadı, demo moduna geçiliyor: $e');
      repo = DemoRepository();
    }
  }
  await ReminderService.instance.init();

  runApp(ProviderScope(
    overrides: [repositoryProvider.overrideWithValue(repo)],
    child: const PapatyaApp(),
  ));
}

class PapatyaApp extends StatelessWidget {
  const PapatyaApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Papatya Apartmanı',
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: PushService.instance.messengerKey,
        theme: buildTheme(),
        locale: const Locale('tr', 'TR'),
        supportedLocales: const [Locale('tr', 'TR')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const UpdateGate(child: AuthGate()),
      );
}
