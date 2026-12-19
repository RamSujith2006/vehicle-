import '../models/vanet_data.dart';
import 'key_generation_service.dart';

class KeyRetrievalService {
  KeyRetrievalService({KeyGenerationService? keyService})
      : _keyService = keyService ?? KeyGenerationService();

  final KeyGenerationService _keyService;
  final Map<String, KeyRetrievalRequest> _pendingRequests = {};

  KeyRetrievalResult retrieveKey({
    required String sessionId,
    required String keyId,
    required String vehicleId,
  }) {
    final key = _keyService.getKey(keyId);
    
    if (key == null) {
      return KeyRetrievalResult(
        success: false,
        key: null,
        message: 'Key not found or expired',
        retrievalTime: DateTime.now(),
      );
    }

    final request = KeyRetrievalRequest(
      requestId: 'req_${DateTime.now().millisecondsSinceEpoch}',
      sessionId: sessionId,
      keyId: keyId,
      vehicleId: vehicleId,
      requestTime: DateTime.now(),
      completedTime: DateTime.now(),
      status: RetrievalStatus.completed,
    );

    _pendingRequests[request.requestId] = request;

    return KeyRetrievalResult(
      success: true,
      key: key,
      message: 'Key retrieved successfully',
      retrievalTime: DateTime.now(),
    );
  }

  KeyRetrievalRequest? getRequestStatus(String requestId) {
    return _pendingRequests[requestId];
  }

  List<KeyRetrievalRequest> getVehicleRequests(String vehicleId) {
    return _pendingRequests.values
        .where((req) => req.vehicleId == vehicleId)
        .toList();
  }

  void clearCompletedRequests() {
    _pendingRequests.removeWhere(
      (id, req) => req.status == RetrievalStatus.completed,
    );
  }

  void revokePendingRequest(String requestId) {
    _pendingRequests.remove(requestId);
  }

  KeySecurityMetrics getSecurityMetrics() {
    final requests = _pendingRequests.values.toList();
    final completed = requests.where((r) => r.status == RetrievalStatus.completed).length;
    final failed = requests.where((r) => r.status == RetrievalStatus.failed).length;
    final pending = requests.where((r) => r.status == RetrievalStatus.pending).length;

    return KeySecurityMetrics(
      totalRequests: requests.length,
      completedRequests: completed,
      failedRequests: failed,
      pendingRequests: pending,
      successRate: requests.isEmpty ? 0.0 : completed / requests.length,
    );
  }
}

class KeyRetrievalRequest {
  final String requestId;
  final String sessionId;
  final String keyId;
  final String vehicleId;
  final DateTime requestTime;
  final DateTime? completedTime;
  final RetrievalStatus status;

  KeyRetrievalRequest({
    required this.requestId,
    required this.sessionId,
    required this.keyId,
    required this.vehicleId,
    required this.requestTime,
    this.completedTime,
    required this.status,
  });

  Duration? get processingTime {
    if (completedTime == null) return null;
    return completedTime!.difference(requestTime);
  }
}

class KeyRetrievalResult {
  final bool success;
  final EncryptionKey? key;
  final String message;
  final DateTime retrievalTime;

  KeyRetrievalResult({
    required this.success,
    this.key,
    required this.message,
    required this.retrievalTime,
  });
}

enum RetrievalStatus { pending, completed, failed }

class KeySecurityMetrics {
  final int totalRequests;
  final int completedRequests;
  final int failedRequests;
  final int pendingRequests;
  final double successRate;

  KeySecurityMetrics({
    required this.totalRequests,
    required this.completedRequests,
    required this.failedRequests,
    required this.pendingRequests,
    required this.successRate,
  });
}
