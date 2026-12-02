import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'controllers/app_controller.dart';
import 'controllers/nav_controller.dart';
import 'core/theme.dart';
import 'views/budgets_view.dart';
import 'views/dashboard_view.dart';
import 'views/home_view.dart';
import 'views/insights_view.dart';
import 'views/invest_view.dart';

/// Follows the phone's light/dark setting with the TechInsight AI palettes.
class BudgetApp extends StatefulWidget {
  const BudgetApp({super.key});

  @override
  State<BudgetApp> createState() => _BudgetAppState();
}

class _BudgetAppState extends State<BudgetApp> with WidgetsBindingObserver {
  Brightness get _brightness => WidgetsBinding.instance.platformDispatcher.platformBrightness;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final pref = context.select<AppController, ThemePref>((a) => a.themePref);
    final b = switch (pref) {
      ThemePref.light => Brightness.light,
      ThemePref.dark => Brightness.dark,
      ThemePref.system => _brightness,
    };
    return MaterialApp(
      title: 'Budget Tracker',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(b), // also points AppColors at this palette
      // Keyed so every screen rebuilds with the new palette (controllers live above, no data lost).
      home: KeyedSubtree(key: ValueKey(b), child: const AppShell()),
    );
  }
}

/// Bottom-nav shell: Home · Dashboard · Insights · Budgets · Invest.
class AppShell extends StatelessWidget {
  const AppShell({super.key});

  static const _pages = <AppTab, Widget>{
    AppTab.home: HomeView(),
    AppTab.dashboard: DashboardView(),
    AppTab.insights: InsightsView(),
    AppTab.budgets: BudgetsView(),
    AppTab.invest: InvestView(),
  };

  @override
  Widget build(BuildContext context) {
    final nav = context.watch<NavController>();
    final ready = context.select<AppController, bool>((a) => a.hasData);
    return Scaffold(
      body: !ready
          ? const Center(child: CircularProgressIndicator())
          : IndexedStack(index: nav.tab.index, children: [for (final t in AppTab.values) _pages[t]!]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: nav.tab.index,
        onDestinationSelected: (i) => nav.go(AppTab.values[i]),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.bar_chart_outlined), selectedIcon: Icon(Icons.bar_chart), label: 'Dashboard'),
          NavigationDestination(icon: Icon(Icons.lightbulb_outline), selectedIcon: Icon(Icons.lightbulb), label: 'Insights'),
          NavigationDestination(icon: Icon(Icons.pie_chart_outline), selectedIcon: Icon(Icons.pie_chart), label: 'Budgets'),
          NavigationDestination(icon: Icon(Icons.trending_up), label: 'Invest'),
        ],
      ),
    );
  }
}
