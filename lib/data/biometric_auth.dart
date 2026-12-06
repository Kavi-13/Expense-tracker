import 'package:local_auth/local_auth.dart';

/// Fingerprint / face unlock. [DeviceBiometricAuth] uses local_auth;
/// [FakeBiometricAuth] is for tests and screenshots.
abstract class BiometricAuth {
  /// True when the phone has biometrics enrolled that the app can use.
  Future<bool> isAvailable();

  /// Shows the system prompt. True only on a successful biometric match.
  Future<bool> authenticate(String reason);
}

class DeviceBiometricAuth implements BiometricAuth {
  final _auth = LocalAuthentication();

  @override
  Future<bool> isAvailable() async {
    try {
      return await _auth.canCheckBiometrics && (await _auth.getAvailableBiometrics()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> authenticate(String reason) async {
    try {
      // biometricOnly: the app PIN is the fallback, not the phone's screen lock.
      return await _auth.authenticate(localizedReason: reason, biometricOnly: true);
    } on LocalAuthException {
      return false; // cancelled, locked out, not enrolled… the PIN pad stays
    }
  }
}

class FakeBiometricAuth implements BiometricAuth {
  bool available;
  bool succeed;
  int prompts = 0;
  FakeBiometricAuth({this.available = true, this.succeed = true});

  @override
  Future<bool> isAvailable() async => available;
  @override
  Future<bool> authenticate(String reason) async {
    prompts++;
    return available && succeed;
  }
}
