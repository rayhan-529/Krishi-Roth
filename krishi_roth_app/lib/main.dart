import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app_theme.dart';
import 'core/auth_controller.dart';
import 'core/language.dart';
import 'core/lookup_data.dart';
import 'core/push_messaging.dart';
import 'core/unread_counter.dart';
import 'screens/home_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final lang = LangController();
  await lang.load();
  final auth = AuthController(lang);
  final lookups = Lookups();
  final unread = UnreadCounter();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: lang),
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider.value(value: lookups),
        ChangeNotifierProvider.value(value: unread),
      ],
      child: const KrishiRothApp(),
    ),
  );

  // Restore the saved login and load the reference lists in the background.
  auth.restore();
  lookups.load();
  // Phone notifications (does nothing if Firebase is not set up).
  PushMessaging.init(auth: auth, lang: lang, unread: unread);
}

class KrishiRothApp extends StatelessWidget {
  const KrishiRothApp({super.key});

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LangController>();
    return MaterialApp(
      title: lang.tr('কৃষি রথ', 'Krishi Roth'),
      debugShowCheckedModeBanner: false,
      navigatorKey: PushMessaging.navigatorKey,
      scaffoldMessengerKey: PushMessaging.messengerKey,
      theme: buildTheme(),
      home: const AppGate(),
    );
  }
}
