import 'package:flutter/services.dart';

/// A UPI app installed on the phone.
class UpiApp {
  final String package;
  final String name;
  const UpiApp(this.package, this.name);

  static const paytmPackage = 'net.one97.paytm';
  bool get isPaytm => package == paytmPackage;
}

/// Why a UPI app could not be opened. [message] is shown as is.
class UpiLaunchError implements Exception {
  final String message;
  const UpiLaunchError(this.message);
  @override
  String toString() => message;
}

/// Opens a UPI app with a `upi://pay` link and returns its raw reply.
abstract class UpiLauncher {
  Future<List<UpiApp>> apps();

  /// Null when the app sent nothing back (user pressed back, or app gives no result).
  Future<String?> pay(Uri uri, {String? package});
}

/// Android implementation (MainActivity.kt, channel `budget_tracker/upi`).
class DeviceUpiLauncher implements UpiLauncher {
  static const _ch = MethodChannel('budget_tracker/upi');

  @override
  Future<List<UpiApp>> apps() async {
    try {
      final list = await _ch.invokeListMethod<Map<Object?, Object?>>('apps') ?? const [];
      return [for (final m in list) UpiApp('${m['package']}', '${m['name']}')];
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }

  @override
  Future<String?> pay(Uri uri, {String? package}) async {
    try {
      return await _ch.invokeMethod<String>('pay', {'uri': uri.toString(), 'package': package});
    } on PlatformException catch (e) {
      throw UpiLaunchError(e.code == 'no_app' ? 'No UPI app found on this phone.' : (e.message ?? 'Could not open the UPI app.'));
    } on MissingPluginException {
      throw const UpiLaunchError('Payments work only on an Android phone.');
    }
  }
}

/// For tests and screenshots: replies with [reply] and records what was asked.
class FakeUpiLauncher implements UpiLauncher {
  String? reply;
  List<UpiApp> installed;
  final List<Uri> calls = [];
  FakeUpiLauncher({this.reply, this.installed = const [UpiApp(UpiApp.paytmPackage, 'Paytm'), UpiApp('com.phonepe.app', 'PhonePe')]});

  @override
  Future<List<UpiApp>> apps() async => installed;

  @override
  Future<String?> pay(Uri uri, {String? package}) async {
    calls.add(uri);
    return reply;
  }
}
