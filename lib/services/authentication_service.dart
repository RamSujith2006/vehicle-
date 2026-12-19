import '../models/vanet_data.dart';
import 'key_generation_service.dart';

class AuthenticationService {
  AuthenticationService({KeyGenerationService? keyService})
      : _keyService = keyService ?? KeyGenerationService();

  final KeyGenerationService _keyService;
  final Map<String, AuthSession> _activeSessions = {};

  AuthResult authenticate({
    required String vehicleId,
    required AuthMethod method,
    String? credential,
  }) {
    final key = _keyService.generateKey(method: method);
    
    final session = AuthSession(
      sessionId: 'sess_${DateTime.now().millisecondsSinceEpoch}',
      vehicleId: vehicleId,
      method: method,
      keyId: key.keyId,
      startTime: DateTime.now(),
      expiresAt: DateTime.now().add(const Duration(minutes: 30)),
    );
    
    _activeSessions[session.sessionId] = session;
    
    return AuthResult(
      success: true,
      sessionId: session.sessionId,
      method: method,
      keyId: key.keyId,
      message: _getAuthSuccessMessage(method),
    );
  }

  String _getAuthSuccessMessage(AuthMethod method) {
    switch (method) {
      case AuthMethod.postQuantum:
        return 'Post-Quantum authentication successful. High security enabled.';
      case AuthMethod.lightweight:
        return 'Lightweight authentication successful. Optimized for low-threat environments.';
    }
  }

  bool verifySession(String sessionId) {
    final session = _activeSessions[sessionId];
    if (session == null) return false;
    
    if (DateTime.now().isAfter(session.expiresAt)) {
      _activeSessions.remove(sessionId);
      return false;
    }
    
    return true;
  }

  void terminateSession(String sessionId) {
    _activeSessions.remove(sessionId);
  }

  AuthMethod selectAuthMethod(ThreatLevel threatLevel) {
    switch (threatLevel) {
      case ThreatLevel.high:
        return AuthMethod.postQuantum;
      case ThreatLevel.low:
        return AuthMethod.lightweight;
    }
  }

  AuthMethodDetails getMethodDetails(AuthMethod method) {
    switch (method) {
      case AuthMethod.postQuantum:
        return AuthMethodDetails(
          name: 'Post-Quantum Cryptography',
          description: 'Lattice-based cryptography resistant to quantum attacks',
          securityLevel: SecurityLevel.veryHigh,
          computationalCost: ComputationalCost.high,
          latency: Latency.high,
          recommendedFor: 'High-threat environments with quantum attack risk',
        );
      case AuthMethod.lightweight:
        return AuthMethodDetails(
          name: 'Lightweight Authentication',
          description: 'Efficient authentication for resource-constrained vehicles',
          securityLevel: SecurityLevel.medium,
          computationalCost: ComputationalCost.low,
          latency: Latency.low,
          recommendedFor: 'Low-threat environments with resource constraints',
        );
    }
  }

  List<AuthSession> getActiveSessions() {
    _activeSessions.removeWhere(
      (id, session) => DateTime.now().isAfter(session.expiresAt),
    );
    return _activeSessions.values.toList();
  }
}

class AuthSession {
  final String sessionId;
  final String vehicleId;
  final AuthMethod method;
  final String keyId;
  final DateTime startTime;
  final DateTime expiresAt;

  AuthSession({
    required this.sessionId,
    required this.vehicleId,
    required this.method,
    required this.keyId,
    required this.startTime,
    required this.expiresAt,
  });

  bool get isExpired => DateTime.now().isAfter(expiresAt);
  Duration get remainingTime => expiresAt.difference(DateTime.now());
}

class AuthResult {
  final bool success;
  final String? sessionId;
  final AuthMethod? method;
  final String? keyId;
  final String message;

  AuthResult({
    required this.success,
    this.sessionId,
    this.method,
    this.keyId,
    required this.message,
  });
}

class AuthMethodDetails {
  final String name;
  final String description;
  final SecurityLevel securityLevel;
  final ComputationalCost computationalCost;
  final Latency latency;
  final String recommendedFor;

  AuthMethodDetails({
    required this.name,
    required this.description,
    required this.securityLevel,
    required this.computationalCost,
    required this.latency,
    required this.recommendedFor,
  });
}

enum SecurityLevel { low, medium, high, veryHigh }

enum ComputationalCost { low, medium, high }

enum Latency { low, medium, high }

extension SecurityLevelExtension on SecurityLevel {
  String get displayName {
    switch (this) {
      case SecurityLevel.low: return 'Low';
      case SecurityLevel.medium: return 'Medium';
      case SecurityLevel.high: return 'High';
      case SecurityLevel.veryHigh: return 'Very High';
    }
  }
}
