import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';

/// Rupee amount input: digits and up to 2 decimals, numeric keyboard.
class AmountField extends StatefulWidget {
  final String initial;
  final ValueChanged<String> onChanged;
  final String hint;
  final String? errorText;
  final bool autofocus;
  const AmountField({super.key, this.initial = '', required this.onChanged, this.hint = '0', this.errorText, this.autofocus = false});

  @override
  State<AmountField> createState() => _AmountFieldState();
}

class _AmountFieldState extends State<AmountField> {
  late final _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: _c,
        autofocus: widget.autofocus,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,9}(\.\d{0,2})?'))],
        decoration: InputDecoration(hintText: widget.hint, prefixText: '₹ ', errorText: widget.errorText),
        onChanged: widget.onChanged,
      );
}

/// Dialog to set one amount (budget limit, investment goal). Empty = remove (returns 0).
/// Returns null if cancelled.
Future<int?> askAmount(BuildContext context, {required String title, int current = 0, String helper = 'Leave empty to remove'}) {
  var text = current > 0 ? (current / 100).toStringAsFixed(current % 100 == 0 ? 0 : 2) : '';
  return showDialog<int>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final valid = text.trim().isEmpty || parsePaise(text) != null;
        return AlertDialog(
          title: Text(title),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            AmountField(initial: text, autofocus: true, onChanged: (v) => setState(() => text = v)),
            const SizedBox(height: AppSpace.sm),
            Text(helper, style: AppText.label),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            TextButton(
              onPressed: valid ? () => Navigator.pop(ctx, parsePaise(text) ?? 0) : null,
              child: const Text('Save'),
            ),
          ],
        );
      },
    ),
  );
}
