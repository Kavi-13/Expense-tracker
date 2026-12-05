import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../models/pin_hash.dart';

/// Dots showing how many digits are entered (never the digits).
class PinDots extends StatelessWidget {
  final int filled;
  final int count;
  const PinDots({super.key, required this.filled, required this.count});

  @override
  Widget build(BuildContext context) => Semantics(
        label: '$filled of $count digits entered',
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < count; i++)
            Container(
              width: 14,
              height: 14,
              margin: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < filled ? AppColors.primary : Colors.transparent,
                border: Border.all(color: i < filled ? AppColors.primary : AppColors.outline, width: 1.5),
              ),
            ),
        ]),
      );
}

/// Number pad with 64px round keys: 1–9, [leading] (fingerprint / OK), 0, delete.
class PinPad extends StatelessWidget {
  final ValueChanged<String> onDigit;
  final VoidCallback onDelete;
  final Widget? leading;
  final bool enabled;
  const PinPad({super.key, required this.onDigit, required this.onDelete, this.leading, this.enabled = true});

  static const keySize = 64.0;

  Widget _key(String label, {required String semantic, required VoidCallback onTap, Widget? child}) => Semantics(
        button: true,
        label: semantic,
        excludeSemantics: true,
        child: SizedBox(
          width: keySize,
          height: keySize,
          child: Material(
            color: AppColors.surfaceHigh,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: enabled ? onTap : null,
              child: Center(
                child: child ??
                    Text(label,
                        style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w500,
                            color: enabled ? AppColors.text : AppColors.faint,
                            fontFeatures: tabular)),
              ),
            ),
          ),
        ),
      );

  Widget _digit(String d) => _key(d, semantic: d, onTap: () {
        HapticFeedback.selectionClick();
        onDigit(d);
      });

  @override
  Widget build(BuildContext context) {
    Widget row(List<Widget> keys) => Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: keys),
        );
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 320),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        row([_digit('1'), _digit('2'), _digit('3')]),
        row([_digit('4'), _digit('5'), _digit('6')]),
        row([_digit('7'), _digit('8'), _digit('9')]),
        row([
          SizedBox(width: keySize, height: keySize, child: leading),
          _digit('0'),
          _key('', semantic: 'Delete', onTap: onDelete,
              child: Icon(Icons.backspace_outlined, color: enabled ? AppColors.textSoft : AppColors.faint)),
        ]),
      ]),
    );
  }
}

/// A full-screen page asking for a PIN. [check] gets each finished PIN and returns
/// an error to show (the pad clears) or null to accept it, which closes the page.
/// With [length] set, the PIN is checked as soon as that many digits are typed;
/// otherwise an OK key submits 4–6 digits.
Future<String?> askPin(
  BuildContext context, {
  required String title,
  required String message,
  int? length,
  Future<String?> Function(String pin)? check,
}) =>
    Navigator.of(context).push<String>(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => PinEntryPage(title: title, message: message, length: length, check: check),
    ));

class PinEntryPage extends StatefulWidget {
  final String title;
  final String message;
  final int? length;
  final Future<String?> Function(String pin)? check;
  const PinEntryPage({super.key, required this.title, required this.message, this.length, this.check});

  @override
  State<PinEntryPage> createState() => _PinEntryPageState();
}

class _PinEntryPageState extends State<PinEntryPage> {
  String _pin = '';
  String? _error;
  bool _busy = false;

  int get _max => widget.length ?? PinHash.maxLength;

  void _digit(String d) {
    if (_busy || _pin.length >= _max) return;
    setState(() {
      _pin += d;
      _error = null;
    });
    if (widget.length != null && _pin.length == widget.length) _submit();
  }

  Future<void> _submit() async {
    if (widget.length == null && !PinHash.isValid(_pin)) {
      setState(() => _error = 'Use ${PinHash.minLength}–${PinHash.maxLength} digits.');
      return;
    }
    setState(() => _busy = true);
    final error = await widget.check?.call(_pin);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(_pin);
    } else {
      setState(() {
        _busy = false;
        _error = error;
        _pin = '';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ok = widget.length == null;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: c.maxHeight),
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.xl),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(widget.message, style: AppText.body, textAlign: TextAlign.center),
                  const SizedBox(height: AppSpace.xl),
                  PinDots(filled: _pin.length, count: ok ? _pin.length.clamp(PinHash.minLength, _max) : _max),
                  const SizedBox(height: AppSpace.md),
                  SizedBox(
                    height: 40,
                    child: _busy
                        ? const Center(child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)))
                        : Text(_error ?? '',
                            style: AppText.small.copyWith(color: AppColors.expense), textAlign: TextAlign.center),
                  ),
                  PinPad(
                    enabled: !_busy,
                    onDigit: _digit,
                    onDelete: () => setState(() => _pin = _pin.isEmpty ? '' : _pin.substring(0, _pin.length - 1)),
                    leading: ok
                        ? Semantics(
                            button: true,
                            label: 'Done',
                            excludeSemantics: true,
                            child: IconButton.filled(
                              onPressed: _busy || _pin.length < PinHash.minLength ? null : _submit,
                              icon: const Icon(Icons.check),
                            ),
                          )
                        : null,
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
