import 'package:flutter/services.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/app_controller.dart';
import '../../controllers/quick_entry_controller.dart' show PersonRef;
import 'common.dart';

/// Opens the phone's contact picker: the contact's name and first phone number.
/// Null when cancelled or contacts permission is denied.
Future<({String name, String? phone})?> pickContact(BuildContext context) async {
  void denied() {
    if (context.mounted) toast(context, 'Contacts permission denied — type the name instead');
  }

  try {
    final status = await FlutterContacts.permissions.request(PermissionType.read);
    if (status != PermissionStatus.granted && status != PermissionStatus.limited) {
      denied();
      return null;
    }
    final contact = await FlutterContacts.native.showPicker(properties: {ContactProperty.phone});
    final name = contact?.displayName?.trim() ?? '';
    if (contact == null || name.isEmpty) return null;
    final phone = contact.phones.map((p) => p.number.trim()).where((n) => n.isNotEmpty).firstOrNull;
    return (name: name, phone: phone);
  } on PlatformException {
    denied();
    return null;
  }
}

/// [pickContact] as a person for an entry: the existing person with that name or
/// number (a missing number is filled in), else a new one saved with the entry.
Future<PersonRef?> pickContactPerson(BuildContext context) async {
  final app = context.read<AppController>();
  final c = await pickContact(context);
  return c == null ? null : app.personFromContact(c.name, c.phone);
}
