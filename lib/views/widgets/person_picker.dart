import 'package:flutter/services.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/app_controller.dart';
import '../../controllers/quick_entry_controller.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../models/entry.dart';
import 'common.dart';

/// Pick an existing person, type a new name, or pick from phone contacts.
/// Shows the chosen person (Avatar + name) with a clear button once picked.
class PersonPicker extends StatelessWidget {
  final PersonRef? value;
  final ValueChanged<PersonRef> onChanged;
  final VoidCallback onClear;
  /// Width of the suggestion list (it may be wider than the field itself).
  final double? optionsWidth;

  const PersonPicker({super.key, required this.value, required this.onChanged, required this.onClear, this.optionsWidth});

  static const _height = 48.0;

  @override
  Widget build(BuildContext context) {
    final v = value;
    if (v != null) {
      return Container(
        height: _height,
        padding: const EdgeInsets.only(left: AppSpace.md),
        decoration: BoxDecoration(
          color: AppColors.field,
          border: Border.all(color: AppColors.outline),
          borderRadius: BorderRadius.circular(AppSpace.fieldRadius),
        ),
        child: Row(children: [
          Avatar(Person(name: v.name).initials, size: 26),
          const SizedBox(width: AppSpace.sm),
          Expanded(child: Text(v.name, overflow: TextOverflow.ellipsis, style: AppText.num.copyWith(fontSize: 15))),
          IconButton(
            tooltip: 'Clear person',
            icon: const Icon(Icons.close, size: 18, color: AppColors.muted),
            onPressed: onClear,
          ),
        ]),
      );
    }
    return _PersonSearch(onChanged: onChanged, optionsWidth: optionsWidth);
  }
}

class _PersonSearch extends StatelessWidget {
  final ValueChanged<PersonRef> onChanged;
  final double? optionsWidth;
  const _PersonSearch({required this.onChanged, this.optionsWidth});

  Iterable<PersonRef> _options(AppController app, String text) {
    final q = text.trim();
    if (q.isEmpty) return const [];
    final lower = q.toLowerCase();
    final matches = [
      for (final p in app.people)
        if (p.name.toLowerCase().contains(lower)) PersonRef(id: p.id, name: p.name, phone: p.phone),
    ];
    final exact = matches.any((p) => p.name.toLowerCase() == lower);
    return [...matches.take(5), if (!exact) PersonRef(name: q)];
  }

  Future<void> _pickContact(BuildContext context, AppController app) async {
    try {
      final status = await FlutterContacts.permissions.request(PermissionType.read);
      if (status != PermissionStatus.granted && status != PermissionStatus.limited) {
        if (context.mounted) toast(context, 'Contacts permission denied — type the name instead');
        return;
      }
      final c = await FlutterContacts.native.showPicker(properties: {ContactProperty.phone});
      final name = c?.displayName?.trim() ?? '';
      if (c == null || name.isEmpty) return;
      final existing = app.people.where((p) => p.name.toLowerCase() == name.toLowerCase()).firstOrNull;
      onChanged(existing != null
          ? PersonRef(id: existing.id, name: existing.name, phone: existing.phone)
          : PersonRef(name: name, phone: c.phones.firstOrNull?.number));
    } on PlatformException {
      if (context.mounted) toast(context, 'Contacts permission denied — type the name instead');
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppController>();
    return Autocomplete<PersonRef>(
      optionsBuilder: (t) => _options(app, t.text),
      displayStringForOption: (p) => p.name,
      onSelected: onChanged,
      fieldViewBuilder: (context, controller, focus, onSubmit) => TextField(
        controller: controller,
        focusNode: focus,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(
          hintText: 'Name',
          prefixIcon: const Icon(Icons.search, size: 20, color: AppColors.muted),
          suffixIcon: IconButton(
            tooltip: 'Pick from contacts',
            icon: const Icon(Icons.contacts_outlined, size: 20, color: AppColors.muted),
            onPressed: () => _pickContact(context, app),
          ),
        ),
        onSubmitted: (_) => onSubmit(),
      ),
      optionsViewBuilder: (context, onSelect, options) => Align(
        alignment: Alignment.topLeft,
        child: Padding(
          padding: const EdgeInsets.only(top: AppSpace.xs),
          child: Material(
            color: AppColors.surfaceHigh,
            elevation: 8,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: AppColors.outline),
            ),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              width: optionsWidth,
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
                shrinkWrap: true,
                children: [for (final p in options) _option(app, p, () => onSelect(p))],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _option(AppController app, PersonRef p, VoidCallback onTap) {
    if (p.isNew) {
      return InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.outline))),
          child: Row(children: [
            const Icon(Icons.person_add_alt, size: 20, color: AppColors.accent),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Add “${p.name}” as new person',
                  style: AppText.num.copyWith(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.accent)),
            ),
          ]),
        ),
      );
    }
    final b = app.ledger.of(p.id);
    final balance = b == null
        ? ''
        : b.owesYou > 0
            ? 'Already owes you ${inr(b.owesYou)}'
            : (b.youOwe > 0 ? 'You owe ${inr(b.youOwe)}' : '');
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.xs),
        child: Row(children: [
          Avatar(Person(name: p.name).initials),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(p.name, style: AppText.num.copyWith(fontSize: 15, color: AppColors.text)),
              if (balance.isNotEmpty) Text(balance, style: AppText.label),
            ]),
          ),
        ]),
      ),
    );
  }
}
