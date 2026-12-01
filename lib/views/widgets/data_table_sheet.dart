import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';

/// Opens a bottom sheet with the chart's numbers as a table (accessibility:
/// every chart can be read without seeing the bars).
Future<void> showTable(BuildContext context, {required String title, required List<String> columns, required List<List<String>> rows}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.9,
      builder: (ctx, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(AppSpace.lg, 0, AppSpace.lg, AppSpace.xl + AppSpace.xs),
        children: [
          Text(title, style: AppText.cardTitle),
          const SizedBox(height: AppSpace.sm),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingTextStyle: AppText.label,
              dataTextStyle: AppText.num,
              columns: [
                for (var i = 0; i < columns.length; i++) DataColumn(label: Text(columns[i]), numeric: i > 0),
              ],
              rows: [
                for (final r in rows) DataRow(cells: [for (final c in r) DataCell(Text(c))]),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// "View as table" link placed under a chart.
class ViewAsTable extends StatelessWidget {
  final String title;
  final List<String> columns;
  final List<List<String>> rows;
  const ViewAsTable({super.key, required this.title, required this.columns, required this.rows});

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          onPressed: () => showTable(context, title: title, columns: columns, rows: rows),
          child: const Text('View as table'),
        ),
      );
}
