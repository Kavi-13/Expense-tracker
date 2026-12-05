import 'package:budget_tracker/controllers/lock_controller.dart';
import 'package:budget_tracker/data/biometric_auth.dart';
import 'package:budget_tracker/data/secure_store.dart';
import 'package:budget_tracker/models/pin_hash.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late MemorySecureStore store;
  late FakeBiometricAuth bio;
  late DateTime now;

  LockController make() => LockController(store, bio,
      clock: () => now, iterations: 50, hashInBackground: false); // tiny work factor for speed

  Future<LockController> withPin([String pin = '1234']) async {
    final c = make();
    await c.init();
    expect(await c.setPin(pin, confirm: pin), isNull);
    return c;
  }

  setUp(() {
    store = MemorySecureStore();
    bio = FakeBiometricAuth();
    now = DateTime(2026, 12, 5, 10);
  });

  group('PIN hashing', () {
    test('PBKDF2-HMAC-SHA256 matches the RFC 7914 test vector', () {
      // RFC 7914 §11: P="passwd", S="salt", c=1, dkLen=64 → first 32 bytes.
      final dk = PinHash.derive('passwd', 'salt'.codeUnits, 1);
      expect(dk.map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
          '55ac046e56e3089fec1691c22544b605f94185216dde0465e68b9d57c20dacbc');
    });

    test('valid PINs are 4–6 digits', () {
      expect(PinHash.isValid('1234'), isTrue);
      expect(PinHash.isValid('123456'), isTrue);
      expect(PinHash.isValid('123'), isFalse);
      expect(PinHash.isValid('1234567'), isFalse);
      expect(PinHash.isValid('12a4'), isFalse);
      expect(PinHash.isValid('１２３４'), isFalse, reason: 'full-width digits');
    });
  });

  group('set / verify', () {
    test('no PIN: lock is off and the app starts unlocked', () async {
      final c = make();
      await c.init();
      expect(c.enabled, isFalse);
      expect(c.locked, isFalse);
      c.onBackground();
      c.onResume();
      expect(c.locked, isFalse);
    });

    test('setPin validates length, digits and confirmation', () async {
      final c = make();
      await c.init();
      expect(await c.setPin('12', confirm: '12'), contains('4–6'));
      expect(await c.setPin('abcd', confirm: 'abcd'), isNotNull);
      expect(await c.setPin('1234', confirm: '1235'), contains("don't match"));
      expect(c.enabled, isFalse);
      expect(store.values, isEmpty);
      expect(await c.setPin('123456', confirm: '123456'), isNull);
      expect(c.enabled, isTrue);
      expect(c.pinLength, 6);
      expect(c.locked, isFalse, reason: 'the user just set it');
    });

    test('verifyPin: right PIN unlocks, wrong PIN does not', () async {
      final c = await withPin('2468');
      c.lock();
      expect(c.locked, isTrue);
      expect(await c.verifyPin('1357'), PinCheck.wrong);
      expect(c.locked, isTrue);
      expect(c.attemptsLeft, 4);
      expect(await c.verifyPin('2468'), PinCheck.ok);
      expect(c.locked, isFalse);
      expect(c.failedAttempts, 0);
    });

    test('a restart (new controller) starts locked and knows the PIN', () async {
      await withPin('9999');
      final again = make();
      await again.init();
      expect(again.enabled, isTrue);
      expect(again.locked, isTrue);
      expect(again.pinLength, 4);
      expect(await again.verifyPin('9999'), PinCheck.ok);
    });

    test('the PIN is never stored raw; salt is random per PIN', () async {
      final c = await withPin('4321');
      for (final v in store.values.values) {
        expect(v.contains('4321'), isFalse, reason: 'stored: $v');
      }
      final hash1 = store.values['lock_pin_hash'], salt1 = store.values['lock_pin_salt'];
      expect(hash1, isNotNull);
      expect(salt1, isNotNull);
      expect(await c.setPin('4321', confirm: '4321', currentPin: '4321'), isNull);
      expect(store.values['lock_pin_salt'], isNot(salt1));
      expect(store.values['lock_pin_hash'], isNot(hash1), reason: 'same PIN, new salt → new hash');
    });

    test('changing the PIN needs the current one', () async {
      final c = await withPin('1111');
      expect(await c.setPin('2222', confirm: '2222'), contains('Current PIN'));
      expect(await c.setPin('2222', confirm: '2222', currentPin: '0000'), contains('Current PIN'));
      expect(await c.setPin('2222', confirm: '2222', currentPin: '1111'), isNull);
      c.lock();
      expect(await c.verifyPin('1111'), PinCheck.wrong);
      expect(await c.verifyPin('2222'), PinCheck.ok);
    });
  });

  group('wrong attempts → cooldown', () {
    test('5 wrong tries block every PIN for 30 s, then it works again', () async {
      final c = await withPin();
      c.lock();
      for (var i = 0; i < 4; i++) {
        expect(await c.verifyPin('0000'), PinCheck.wrong);
      }
      expect(c.coolingDown, isFalse);
      expect(await c.verifyPin('0000'), PinCheck.wrong);
      expect(c.coolingDown, isTrue);
      expect(c.cooldownLeft, const Duration(seconds: 30));
      expect(await c.verifyPin('1234'), PinCheck.coolingDown, reason: 'even the right PIN');
      expect(c.locked, isTrue);
      now = now.add(const Duration(seconds: 29));
      expect(await c.verifyPin('1234'), PinCheck.coolingDown);
      now = now.add(const Duration(seconds: 1));
      expect(c.coolingDown, isFalse);
      expect(await c.verifyPin('1234'), PinCheck.ok);
      expect(c.locked, isFalse);
    });

    test('the cooldown survives a restart', () async {
      final c = await withPin();
      for (var i = 0; i < 5; i++) {
        await c.verifyPin('0000');
      }
      final again = make();
      await again.init();
      expect(again.coolingDown, isTrue);
      expect(await again.verifyPin('1234'), PinCheck.coolingDown);
    });

    test('wrong tries also survive a restart (no free retries by killing the app)', () async {
      final c = await withPin();
      for (var i = 0; i < 3; i++) {
        await c.verifyPin('0000');
      }
      final again = make();
      await again.init();
      expect(again.failedAttempts, 3);
      await again.verifyPin('0000');
      await again.verifyPin('0000');
      expect(again.coolingDown, isTrue);
    });

    test('a right PIN resets the counter', () async {
      final c = await withPin();
      await c.verifyPin('0000');
      await c.verifyPin('0000');
      await c.verifyPin('1234');
      expect(c.failedAttempts, 0);
      expect(store.values.containsKey('lock_failed_attempts'), isFalse);
    });
  });

  group('biometrics', () {
    test('unlocks when enabled and the fingerprint matches', () async {
      final c = await withPin();
      expect(c.biometricsAvailable, isTrue);
      expect(await c.setBiometricsEnabled(true), isTrue);
      expect(bio.prompts, 1, reason: 'confirmed once when turned on');
      c.lock();
      expect(await c.unlockWithBiometrics(), isTrue);
      expect(c.locked, isFalse);
    });

    test('a failed fingerprint keeps the app locked', () async {
      final c = await withPin();
      await c.setBiometricsEnabled(true);
      c.lock();
      bio.succeed = false;
      expect(await c.unlockWithBiometrics(), isFalse);
      expect(c.locked, isTrue);
    });

    test('not offered when the phone has no biometrics, or before it is enabled', () async {
      final c = await withPin();
      c.lock();
      expect(await c.unlockWithBiometrics(), isFalse, reason: 'not enabled');
      expect(bio.prompts, 0);
      bio.available = false;
      expect(await c.setBiometricsEnabled(true), isFalse);
      expect(c.biometricsEnabled, isFalse);
      expect(c.canUseBiometrics, isFalse);
    });

    test('turning it on fails if the confirming fingerprint fails', () async {
      final c = await withPin();
      bio.succeed = false;
      expect(await c.setBiometricsEnabled(true), isFalse);
      expect(c.biometricsEnabled, isFalse);
    });

    test('needs a PIN first', () async {
      final c = make();
      await c.init();
      expect(await c.setBiometricsEnabled(true), isFalse);
    });

    test('coming back from the background offers the fingerprint once', () async {
      final c = await withPin();
      await c.setBiometricsEnabled(true);
      bio.prompts = 0;
      bio.succeed = false;
      c.onBackground();
      c.onResume();
      expect(bio.prompts, 1);
      c.onResume(); // e.g. back from the (cancelled) fingerprint dialog itself
      expect(bio.prompts, 1, reason: 'no prompt loop');
    });
  });

  group('lock on background', () {
    test('immediately (default): locks as soon as the app is hidden', () async {
      final c = await withPin();
      expect(c.lockAfter, LockAfter.immediately);
      c.onBackground();
      expect(c.locked, isTrue);
    });

    test('1 minute grace: short trips stay unlocked, long ones lock', () async {
      final c = await withPin();
      await c.setLockAfter(LockAfter.oneMinute);
      c.onBackground();
      expect(c.locked, isFalse);
      now = now.add(const Duration(seconds: 59));
      c.onResume();
      expect(c.locked, isFalse);
      c.onBackground();
      now = now.add(const Duration(minutes: 1));
      c.onResume();
      expect(c.locked, isTrue);
    });

    test('5 minute grace is saved', () async {
      final c = await withPin();
      await c.setLockAfter(LockAfter.fiveMinutes);
      final again = make();
      await again.init();
      expect(again.lockAfter, LockAfter.fiveMinutes);
      expect(await again.verifyPin('1234'), PinCheck.ok);
      again.onBackground();
      now = now.add(const Duration(minutes: 4, seconds: 59));
      again.onResume();
      expect(again.locked, isFalse);
    });

    test('file picker / share sheet trips do not lock', () async {
      final c = await withPin();
      await c.whileExternal(() async {
        c.onBackground();
        now = now.add(const Duration(minutes: 10));
        c.onResume();
      });
      expect(c.locked, isFalse);
      c.onBackground();
      expect(c.locked, isTrue, reason: 'normal again afterwards');
    });

    test('the fingerprint dialog itself does not lock the app', () async {
      await withPin(); // saved in [store]
      final auth = _PausingAuth();
      final c = LockController(store, auth, clock: () => now, iterations: 50, hashInBackground: false);
      auth.controller = c;
      await c.init();
      expect(await c.verifyPin('1234'), PinCheck.ok);
      expect(await c.setBiometricsEnabled(true), isTrue);
      expect(auth.calls, 1);
      expect(c.locked, isFalse, reason: 'background events during the prompt are ignored');
      c.lock();
      expect(await c.unlockWithBiometrics(), isTrue);
      expect(c.locked, isFalse);
      expect(auth.calls, 2, reason: 'no extra prompt from the resume during the prompt');
    });
  });

  group('disable', () {
    test('requires the PIN', () async {
      final c = await withPin();
      expect(await c.disable('0000'), isFalse);
      expect(c.enabled, isTrue);
      expect(c.failedAttempts, 1, reason: 'counts as a wrong try');
      expect(await c.disable('1234'), isTrue);
      expect(c.enabled, isFalse);
      expect(c.locked, isFalse);
      expect(store.values, isNot(contains('lock_pin_hash')));
      c.onBackground();
      expect(c.locked, isFalse);
    });

    test('blocked during a cooldown', () async {
      final c = await withPin();
      for (var i = 0; i < 5; i++) {
        await c.verifyPin('0000');
      }
      expect(await c.disable('1234'), isFalse);
      expect(c.enabled, isTrue);
    });

    test('also turns fingerprint off', () async {
      final c = await withPin();
      await c.setBiometricsEnabled(true);
      await c.disable('1234');
      expect(c.biometricsEnabled, isFalse);
      expect(store.values, isEmpty);
    });
  });
}

/// Biometric fake that reports the app going to the background while its prompt is up.
class _PausingAuth implements BiometricAuth {
  LockController? controller;
  int calls = 0;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<bool> authenticate(String reason) async {
    calls++;
    controller?.onBackground();
    controller?.onResume();
    return true;
  }
}
