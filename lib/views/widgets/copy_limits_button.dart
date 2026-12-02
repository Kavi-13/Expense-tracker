import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/app_controller.dart';
import '../../controllers/view_models.dart';
import 'common.dart';

/// "Copy from October": copies the latest earlier month's limits into the viewed month.
/// Used by Home and Budgets. Renders nothing when there is nothing to copy.
class CopyLimitsButton extends StatelessWidget {
  final bool filled;
  const CopyLimitsButton({super.key, this.filled = false});

  Future<void> _copy(BuildContext context, AppController app) async {
    final n = await app.copyPreviousBudgets();
    if (!context.mounted) return;
    toast(context, n == 0 ? 'Nothing to copy' : (n == 1 ? 'Copied 1 limit' : 'Copied $n limits'));
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final from = app.previousBudgetMonthName;
    if (from == null) return const SizedBox.shrink();
    final label = Text('Copy from $from');
    return filled
        ? FilledButton.icon(onPressed: () => _copy(context, app), icon: const Icon(Icons.content_copy, size: 18), label: label)
        : TextButton(onPressed: () => _copy(context, app), child: label);
  }
}
