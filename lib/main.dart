import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'controllers/app_controller.dart';
import 'controllers/nav_controller.dart';
import 'data/sqflite_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final repo = await SqfliteRepository.open();
  final app = AppController(repo);
  await app.loadPrefs(); // appearance, before the first frame
  app.load();
  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: app),
      ChangeNotifierProvider(create: (_) => NavController()),
    ],
    child: const BudgetApp(),
  ));
}
