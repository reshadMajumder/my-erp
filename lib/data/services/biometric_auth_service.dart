import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/app_user.dart';

abstract class BiometricAuthService {
  Future<bool> isHardwareAvailable();
  Future<String> getBiometricLabel();
  Future<bool> authenticate({required String reason});
  Future<bool> isEnabled();
  Future<String?> savedUserId();
  Future<String?> savedEmail();
  Future<void> enableForUser(AppUser user);
  Future<void> disable();
}

class NoOpBiometricAuthService implements BiometricAuthService {
  @override
  Future<bool> isHardwareAvailable() async => false;

  @override
  Future<String> getBiometricLabel() async => 'Biometrics';

  @override
  Future<bool> authenticate({required String reason}) async => false;

  @override
  Future<bool> isEnabled() async => false;

  @override
  Future<String?> savedUserId() async => null;

  @override
  Future<String?> savedEmail() async => null;

  @override
  Future<void> enableForUser(AppUser user) async {}

  @override
  Future<void> disable() async {}
}

class LocalBiometricAuthService implements BiometricAuthService {
  static const String _enabledKey = 'erp_biometric_enabled';
  static const String _userIdKey = 'erp_biometric_user_id';
  static const String _emailKey = 'erp_biometric_user_email';

  final LocalAuthentication _auth = LocalAuthentication();

  bool get _platformSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.windows);

  @override
  Future<bool> isHardwareAvailable() async {
    if (!_platformSupported) return false;
    try {
      final supported = await _auth.isDeviceSupported();
      final canCheck = await _auth.canCheckBiometrics;
      return supported && canCheck;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String> getBiometricLabel() async {
    if (!_platformSupported) return 'Biometrics';
    try {
      final available = await _auth.getAvailableBiometrics();
      if (available.contains(BiometricType.face)) {
        return defaultTargetPlatform == TargetPlatform.iOS
            ? 'Face ID'
            : 'Face Unlock';
      }
      if (available.contains(BiometricType.fingerprint) ||
          available.contains(BiometricType.strong)) {
        return defaultTargetPlatform == TargetPlatform.macOS ||
                defaultTargetPlatform == TargetPlatform.iOS
            ? 'Touch ID'
            : 'Fingerprint';
      }
    } catch (_) {}
    return 'Biometrics';
  }

  @override
  Future<bool> authenticate({required String reason}) async {
    if (!_platformSupported) return false;
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> isEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_enabledKey) ?? false;
  }

  @override
  Future<String?> savedUserId() async {
    final prefs = await SharedPreferences.getInstance();
    final v = prefs.getString(_userIdKey)?.trim();
    return (v == null || v.isEmpty) ? null : v;
  }

  @override
  Future<String?> savedEmail() async {
    final prefs = await SharedPreferences.getInstance();
    final v = prefs.getString(_emailKey)?.trim();
    return (v == null || v.isEmpty) ? null : v;
  }

  @override
  Future<void> enableForUser(AppUser user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, true);
    await prefs.setString(_userIdKey, user.id);
    await prefs.setString(_emailKey, user.email);
  }

  @override
  Future<void> disable() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, false);
    await prefs.remove(_userIdKey);
    await prefs.remove(_emailKey);
  }
}
