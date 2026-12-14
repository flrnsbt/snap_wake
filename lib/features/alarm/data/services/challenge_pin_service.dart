import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Stores the optional safety PIN that lets the user cancel an alarm
/// challenge they cannot complete.
///
/// The PIN lives in platform secure storage (Keychain / Keystore /
/// WebCrypto-backed storage) and is never written to plain preferences.
class ChallengePinService {
  ChallengePinService([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const _pinKey = 'challenge_safety_pin';
  static const int minPinLength = 4;
  static const int maxPinLength = 8;

  final FlutterSecureStorage _storage;
  bool _updating = false;

  /// Whether the PIN is made of digits only and within the allowed length.
  static bool isValidPin(String pin) {
    return RegExp('^\\d{$minPinLength,$maxPinLength}\$').hasMatch(pin);
  }

  Future<bool> hasPin() async {
    final pin = await _storage.read(key: _pinKey);
    return pin != null && pin.isNotEmpty;
  }

  /// Stores [pin] after verifying [currentPin] if a PIN already exists.
  Future<bool> setPin(String pin, {String? currentPin}) async {
    if (!isValidPin(pin) || _updating) return false;
    _updating = true;
    try {
      final stored = await _storage.read(key: _pinKey);
      if (stored != null && stored.isNotEmpty && stored != currentPin) {
        return false;
      }
      await _storage.write(key: _pinKey, value: pin);
      return true;
    } finally {
      _updating = false;
    }
  }

  /// Discards an iOS Keychain entry left over from an uninstalled copy.
  /// Call only before opening the preferences for a fresh installation.
  Future<void> discardPinFromPreviousInstall() async {
    await _storage.delete(key: _pinKey);
  }

  /// Returns true when [pin] matches the stored PIN.
  Future<bool> verifyPin(String pin) async {
    final stored = await _storage.read(key: _pinKey);
    return stored != null && stored == pin;
  }
}
