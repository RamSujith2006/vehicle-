import '../models/vanet_data.dart';

class _SecureRandom {
  int nextInt(int max) {
    return (DateTime.now().millisecondsSinceEpoch + DateTime.now().microsecond) % max;
  }
}

class KeyGenerationService {
  final _random = _SecureRandom();
  final Map<String, EncryptionKey> _activeKeys = {};

  EncryptionKey generateKey({
    required AuthMethod method,
    Duration? validityPeriod,
  }) {
    final keyId = 'key_${DateTime.now().millisecondsSinceEpoch}_${_random.nextInt(10000)}';
    final keyValue = _generateKeyValue(method);
    
    final key = EncryptionKey(
      keyId: keyId,
      keyValue: keyValue,
      method: method,
      createdAt: DateTime.now(),
      expiresAt: DateTime.now().add(validityPeriod ?? const Duration(hours: 1)),
    );
    
    _activeKeys[keyId] = key;
    return key;
  }

  String _generateKeyValue(AuthMethod method) {
    switch (method) {
      case AuthMethod.postQuantum:
        return _generatePostQuantumKey();
      case AuthMethod.lightweight:
        return _generateLightweightKey();
    }
  }

  String _generatePostQuantumKey() {
    final length = 64;
    final chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
    return List.generate(length, (index) => chars[_random.nextInt(chars.length)]).join();
  }

  String _generateLightweightKey() {
    final length = 32;
    final chars = 'ABCDEF0123456789';
    return List.generate(length, (index) => chars[_random.nextInt(chars.length)]).join();
  }

  EncryptionKey? getKey(String keyId) {
    final key = _activeKeys[keyId];
    if (key != null && key.isExpired) {
      _activeKeys.remove(keyId);
      return null;
    }
    return key;
  }

  List<EncryptionKey> getActiveKeys() {
    _activeKeys.removeWhere((keyId, key) => key.isExpired);
    return _activeKeys.values.toList();
  }

  void revokeKey(String keyId) {
    _activeKeys.remove(keyId);
  }

  void clearExpiredKeys() {
    _activeKeys.removeWhere((keyId, key) => key.isExpired);
  }

  KeyStrength assessKeyStrength(AuthMethod method) {
    switch (method) {
      case AuthMethod.postQuantum:
        return KeyStrength.veryHigh;
      case AuthMethod.lightweight:
        return KeyStrength.medium;
    }
  }
}

enum KeyStrength {
  low,
  medium,
  high,
  veryHigh,
}

extension KeyStrengthExtension on KeyStrength {
  String get displayName {
    switch (this) {
      case KeyStrength.low: return 'Low';
      case KeyStrength.medium: return 'Medium';
      case KeyStrength.high: return 'High';
      case KeyStrength.veryHigh: return 'Very High';
    }
  }

  int get bits {
    switch (this) {
      case KeyStrength.low: return 128;
      case KeyStrength.medium: return 256;
      case KeyStrength.high: return 512;
      case KeyStrength.veryHigh: return 1024;
    }
  }
}
