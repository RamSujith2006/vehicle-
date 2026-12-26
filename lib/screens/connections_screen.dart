import 'package:flutter/material.dart';
import '../services/firebase_sync_service.dart';
import '../state/vanet_controller.dart';
import '../theme/vanet_theme.dart';

class ConnectionsScreen extends StatelessWidget {
  const ConnectionsScreen({
    super.key,
    required this.controller,
    required this.onOpenMap,
    required this.onOpenAlerts,
    this.embedded = false,
  });

  final VanetController controller;
  final VoidCallback onOpenMap;
  final VoidCallback onOpenAlerts;
  final bool embedded;

  String _formatStopped(int seconds) {
    if (seconds < 60) return '${seconds}s';
    final mins = seconds ~/ 60;
    final rem = seconds % 60;
    return rem == 0 ? '${mins}m' : '${mins}m ${rem}s';
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final c = controller;
        final peers = c.connections;

        final body = ListView(
          padding: const EdgeInsets.all(14),
          children: [
            // Auto-Connected Live Mesh & 1-Minute Auto-Traffic Status Banner
            Container(
              decoration: BoxDecoration(
                color: VanetColors.softBlueBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFBFDBFE)),
              ),
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: VanetColors.primaryBlue,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.wifi_tethering_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Privacy Mode: Anonymous Live Vehicles',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: VanetColors.navyBar,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Names & Gmail are hidden. Online cars appear as Vehicle 1, Vehicle 2, ... and stopped cars (1+ min) auto-mark as Traffic.',
                          style: TextStyle(
                            fontSize: 12,
                            color: VanetColors.textDark,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            Text(
              'Online Vehicles (${peers.length})',
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: VanetColors.textDark,
              ),
            ),
            const SizedBox(height: 8),

            if (peers.isEmpty)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: VanetColors.border),
                ),
                child: const Text(
                  'No other vehicles are currently online. Only live online devices actively sharing GPS appear here and on your map — offline devices are hidden automatically.',
                  style: TextStyle(
                    fontSize: 13,
                    color: VanetColors.textMuted,
                    height: 1.35,
                  ),
                ),
              )
            else
              ...List.generate(
                peers.length,
                (i) => _buildConnectedCard(context, c, peers[i], i + 1),
              ),
          ],
        );

        if (embedded) {
          return body;
        }

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 16,
            title: const Row(
              children: [
                Icon(Icons.wifi_tethering_rounded, size: 22),
                SizedBox(width: 10),
                Text('Live Connected Vehicles'),
              ],
            ),
          ),
          body: body,
        );
      },
    );
  }

  Widget _buildConnectedCard(
    BuildContext context,
    VanetController c,
    ConnectionRecord peer,
    int vehicleNumber,
  ) {
    final displayLabel = 'Vehicle $vehicleNumber';
    final stoppedSec = c.stationarySecondsFor(peer.peerEmail);
    final inTraffic = c.isVehicleInTraffic(peer.peerEmail);
    final accent = inTraffic
        ? VanetColors.alertRed
        : (stoppedSec >= 20
            ? VanetColors.warningAmber
            : VanetColors.successGreen);

    final statusLabel = inTraffic
        ? 'TRAFFIC • Stopped ${_formatStopped(stoppedSec)}'
        : (stoppedSec >= 10
            ? 'Stopped ${_formatStopped(stoppedSec)} / 1m'
            : 'Moving • ${peer.peerSpeedKmh} km/h');

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: inTraffic ? const Color(0xFFFEF2F2) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: accent.withValues(alpha: inTraffic ? 0.65 : 0.45),
          width: inTraffic ? 1.5 : 1.0,
        ),
      ),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              inTraffic
                  ? Icons.traffic_rounded
                  : Icons.directions_car_filled_rounded,
              color: accent,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayLabel,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: VanetColors.textDark,
                  ),
                ),
                const Text(
                  'Anonymous Live GPS',
                  style: TextStyle(
                    fontSize: 12,
                    color: VanetColors.textMuted,
                  ),
                ),
                const SizedBox(height: 5),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    statusLabel,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: accent,
                    ),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(
              Icons.map_outlined,
              color: VanetColors.primaryBlue,
            ),
            tooltip: 'See on map',
            onPressed: onOpenMap,
          ),
        ],
      ),
    );
  }
}
