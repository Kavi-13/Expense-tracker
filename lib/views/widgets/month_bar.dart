import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/app_controller.dart';
import '../../core/format.dart';

/// App bar with ‹ Month Year › used by every month-based screen.
class MonthAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String? prefix; // e.g. "Budgets ·"
  const MonthAppBar({super.key, this.prefix});

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final title = monthTitle.format(app.month);
    return AppBar(
      toolbarHeight: 64,
      leading: IconButton(
        tooltip: 'Previous month',
        icon: const Icon(Icons.chevron_left),
        onPressed: () => app.changeMonth(-1),
      ),
      title: Text(prefix == null ? title : '$prefix $title'),
      actions: [
        IconButton(
          tooltip: 'Next month',
          icon: const Icon(Icons.chevron_right),
          onPressed: app.canGoForward ? () => app.changeMonth(1) : null,
        ),
      ],
    );
  }
}
