import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'controllers/app_controller.dart';
import 'controllers/nav_controller.dart';
import 'controllers/reminder_controller.dart';
import 'data/local_notification_scheduler.dart';
import 'data/sqflite_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final repo = await SqfliteRepository.open();
  final app = AppController(repo);
  await app.loadPrefs(); // appearance, before the first frame
  final reminders = ReminderController(app, LocalNotificationScheduler());
  final loading = app.load();
  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: app),
      ChangeNotifierProvider(create: (_) => NavController()),
      ChangeNotifierProvider.value(value: reminders),
    ],
    child: const BudgetApp(),
  ));
  // Reminders need the month's data for their message, and init() emits the launching
  // notification's day on openDay — so wait for the first frame, where AppShell subscribes.
  // Neither blocks the first frame.
  loading
      .then((_) => WidgetsBinding.instance.endOfFrame)
      .then((_) => reminders.init())
      .catchError((Object e) => debugPrint('Reminder init failed: $e'));
}
