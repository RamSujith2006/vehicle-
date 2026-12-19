enum ThreatLevel { low, high }

enum AuthMethod { postQuantum, lightweight }

class VanetData {
  final String vehicleId;
  final double trustScore;
  final ThreatLevel threatLevel;
  final AuthMethod authMethod;
  final int dataPackets;
  final int messagesDelivered;
  final DateTime timestamp;

  VanetData({
    required this.vehicleId,
    this.trustScore = 0.0,
    this.threatLevel = ThreatLevel.low,
    this.authMethod = AuthMethod.lightweight,
    this.dataPackets = 0,
    this.messagesDelivered = 0,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  VanetData copyWith({
    String? vehicleId,
    double? trustScore,
    ThreatLevel? threatLevel,
    AuthMethod? authMethod,
    int? dataPackets,
    int? messagesDelivered,
    DateTime? timestamp,
  }) {
    return VanetData(
      vehicleId: vehicleId ?? this.vehicleId,
      trustScore: trustScore ?? this.trustScore,
      threatLevel: threatLevel ?? this.threatLevel,
      authMethod: authMethod ?? this.authMethod,
      dataPackets: dataPackets ?? this.dataPackets,
      messagesDelivered: messagesDelivered ?? this.messagesDelivered,
      timestamp: timestamp ?? this.timestamp,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'vehicleId': vehicleId,
      'trustScore': trustScore,
      'threatLevel': threatLevel.name,
      'authMethod': authMethod.name,
      'dataPackets': dataPackets,
      'messagesDelivered': messagesDelivered,
      'timestamp': timestamp.toIso8601String(),
    };
  }

  factory VanetData.fromJson(Map<String, dynamic> json) {
    return VanetData(
      vehicleId: json['vehicleId'] as String,
      trustScore: (json['trustScore'] as num).toDouble(),
      threatLevel: ThreatLevel.values.firstWhere(
        (e) => e.name == json['threatLevel'],
        orElse: () => ThreatLevel.low,
      ),
      authMethod: AuthMethod.values.firstWhere(
        (e) => e.name == json['authMethod'],
        orElse: () => AuthMethod.lightweight,
      ),
      dataPackets: json['dataPackets'] as int,
      messagesDelivered: json['messagesDelivered'] as int,
      timestamp: DateTime.parse(json['timestamp'] as String),
    );
  }
}

class DataPacket {
  final String id;
  final String sourceVehicleId;
  final String destinationVehicleId;
  final Map<String, dynamic> payload;
  final DateTime timestamp;
  bool isEncrypted;
  String? encryptionKey;

  DataPacket({
    required this.id,
    required this.sourceVehicleId,
    required this.destinationVehicleId,
    required this.payload,
    DateTime? timestamp,
    this.isEncrypted = false,
    this.encryptionKey,
  }) : timestamp = timestamp ?? DateTime.now();

  DataPacket copyWith({
    String? id,
    String? sourceVehicleId,
    String? destinationVehicleId,
    Map<String, dynamic>? payload,
    DateTime? timestamp,
    bool? isEncrypted,
    String? encryptionKey,
  }) {
    return DataPacket(
      id: id ?? this.id,
      sourceVehicleId: sourceVehicleId ?? this.sourceVehicleId,
      destinationVehicleId: destinationVehicleId ?? this.destinationVehicleId,
      payload: payload ?? this.payload,
      timestamp: timestamp ?? this.timestamp,
      isEncrypted: isEncrypted ?? this.isEncrypted,
      encryptionKey: encryptionKey ?? this.encryptionKey,
    );
  }
}

class EncryptionKey {
  final String keyId;
  final String keyValue;
  final AuthMethod method;
  final DateTime createdAt;
  final DateTime expiresAt;

  EncryptionKey({
    required this.keyId,
    required this.keyValue,
    required this.method,
    DateTime? createdAt,
    DateTime? expiresAt,
  })  : createdAt = createdAt ?? DateTime.now(),
        expiresAt = expiresAt ?? DateTime.now().add(const Duration(hours: 1));

  bool get isExpired => DateTime.now().isAfter(expiresAt);
}
