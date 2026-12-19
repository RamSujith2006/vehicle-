import '../models/vanet_data.dart';

class DataCollectionService {
  final List<DataPacket> _collectedPackets = [];
  final Map<String, VanetData> _vehicleData = {};

  List<DataPacket> get collectedPackets => List.unmodifiable(_collectedPackets);
  Map<String, VanetData> get vehicleData => Map.unmodifiable(_vehicleData);

  DataPacket collectData({
    required String sourceVehicleId,
    required String destinationVehicleId,
    required Map<String, dynamic> payload,
  }) {
    final packet = DataPacket(
      id: 'pkt_${DateTime.now().millisecondsSinceEpoch}',
      sourceVehicleId: sourceVehicleId,
      destinationVehicleId: destinationVehicleId,
      payload: payload,
    );
    
    _collectedPackets.add(packet);
    
    _vehicleData.putIfAbsent(
      sourceVehicleId,
      () => VanetData(vehicleId: sourceVehicleId),
    );
    
    _vehicleData[sourceVehicleId] = _vehicleData[sourceVehicleId]!.copyWith(
      dataPackets: _vehicleData[sourceVehicleId]!.dataPackets + 1,
    );
    
    return packet;
  }

  List<DataPacket> getPacketsByVehicle(String vehicleId) {
    return _collectedPackets
        .where((p) => p.sourceVehicleId == vehicleId)
        .toList();
  }

  void clearPackets() {
    _collectedPackets.clear();
  }

  int get totalPackets => _collectedPackets.length;
}
