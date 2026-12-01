import 'package:flutter/foundation.dart';

import '../models/insights.dart';

enum AppTab { home, dashboard, insights, budgets, invest }

/// Which bottom tab is open. Separate from data so tab switches don't reload anything.
class NavController extends ChangeNotifier {
  AppTab tab = AppTab.home;

  void go(AppTab t) {
    if (t == tab) return;
    tab = t;
    notifyListeners();
  }

  /// Insight buttons map to tabs here, so views don't decide navigation rules.
  /// Returns true when the action needs the People screen (pushed, not a tab).
  bool handle(InsightAction a) {
    switch (a) {
      case InsightAction.budgets:
        go(AppTab.budgets);
      case InsightAction.invest:
        go(AppTab.invest);
      case InsightAction.home:
        go(AppTab.home);
      case InsightAction.people:
        return true;
      case InsightAction.none:
        break;
    }
    return false;
  }
}
