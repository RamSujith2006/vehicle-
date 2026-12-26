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

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final c = controller;
        final peers = c.connections;
        final activeSharingCount =
            peers.where((p) => p.peerSharingEnabled).length;

        final body = ListView(
          padding: const EdgeInsets.all(14),
          children: [
            // Auto-Connected Live Mesh Status Banner (no requests / invitations!)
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
                          'Auto-Connected Live Mesh',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: VanetColors.navyBar,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'You: ${c.userEmail} • Everyone using this app is automatically connected — no invitations or requests needed.',
                          style: const TextStyle(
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

            // Header + Ask All button
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'All Live Vehicles ($activeSharingCount active / ${peers.length} total)',
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: VanetColors.textDark,
                    ),
                  ),
                ),
                if (peers.isNotEmpty)
                  FilledButton.icon(
                    onPressed: () async {
                      final count = await c.sendTrafficRequestToAllPeers();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Asked all $count connected vehicle(s): "Traffic or not?"',
                          ),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                    icon: const Icon(Icons.campaign_rounded, size: 18),
                    label: Text('Ask All (${peers.length})'),
                    style: FilledButton.styleFrom(
                      backgroundColor: VanetColors.primaryBlue,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      textStyle: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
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
                  'Waiting for other vehicles to open the app. As soon as another user signs in with GPS enabled, they connect here and on your map automatically.',
                  style: TextStyle(
                    fontSize: 13,
                    color: VanetColors.textMuted,
                    height: 1.35,
                  ),
                ),
              )
            else
              ...peers.map((peer) => _buildConnectedCard(context, c, peer)),

            // Incoming "Traffic or Not?" questions
            if (c.incomingTrafficRequests.isNotEmpty) ...[
              const SizedBox(height: 14),
              const Text(
                'Incoming Traffic Questions',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: VanetColors.textDark,
                ),
              ),
              const SizedBox(height: 8),
              ...c.incomingTrafficRequests.map(
                (req) => _buildIncomingTrafficCard(context, c, req),
              ),
            ],

            // Outgoing "Traffic or Not?" requests
            if (c.outgoingTrafficRequests.isNotEmpty) ...[
              const SizedBox(height: 14),
              const Text(
                'Sent "Traffic or Not?" Requests',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: VanetColors.textDark,
                ),
              ),
              const SizedBox(height: 8),
              ...c.outgoingTrafficRequests.map(
                (req) => _buildOutgoingTrafficCard(req),
              ),
            ],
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
  ) {
    final sharing = peer.peerSharingEnabled;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: sharing
              ? VanetColors.successGreen.withValues(alpha: 0.45)
              : VanetColors.border,
        ),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: sharing
                      ? VanetColors.successGreenSoft
                      : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.directions_car_filled_rounded,
                  color: sharing
                      ? VanetColors.successGreen
                      : VanetColors.textMuted,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      peer.peerName,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: VanetColors.textDark,
                      ),
                    ),
                    Text(
                      '${peer.peerEmail} • ${sharing ? "Live GPS (${peer.peerSpeedKmh} km/h)" : "GPS paused"}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: VanetColors.textMuted,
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
          const SizedBox(height: 10),
          ElevatedButton.icon(
            onPressed: () async {
              await c.sendTrafficRequestToPeer(peer);
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Asked ${peer.peerName}: "Traffic or not?"'),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            icon: const Icon(Icons.traffic_rounded, size: 18),
            label: const Text('Ask Traffic or Not?'),
          ),
        ],
      ),
    );
  }

  Widget _buildOutgoingTrafficCard(TrafficCheckRequest req) {
    final isPending = req.status == 'pending';
    final isYes = req.status == 'yes_traffic';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: isYes ? const Color(0xFFFFF7ED) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isYes ? VanetColors.warningOrange : VanetColors.border,
        ),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'To ${req.toEmail}',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                    color: VanetColors.textDark,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isPending
                      ? VanetColors.softBlueBg
                      : (isYes
                          ? VanetColors.warningOrange.withValues(alpha: 0.15)
                          : VanetColors.successGreenSoft),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  isPending
                      ? 'Waiting reply'
                      : (isYes ? 'YES: Traffic!' : 'NO: Clear'),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: isPending
                        ? VanetColors.primaryBlue
                        : (isYes
                            ? VanetColors.warningOrange
                            : VanetColors.successGreen),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Road: ${req.roadName}',
            style: const TextStyle(fontSize: 13, color: VanetColors.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _buildIncomingTrafficCard(
    BuildContext context,
    VanetController c,
    TrafficCheckRequest req,
  ) {
    final isPending = req.status == 'pending';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: VanetColors.highlightCardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFBFDBFE)),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${req.fromName} asks: "Traffic or not?"',
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 15,
              color: VanetColors.textDark,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            'Location: ${req.roadName}',
            style: const TextStyle(fontSize: 13, color: VanetColors.textMuted),
          ),
          const SizedBox(height: 10),
          if (isPending)
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: () async {
                      await c.answerIncomingTrafficQuestion(
                        req.id,
                        hasTraffic: true,
                      );
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Replied YES — Traffic alert sent to requester!',
                          ),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: VanetColors.warningOrange,
                      minimumSize: const Size(0, 42),
                    ),
                    child: const Text('YES (Traffic)'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => c.answerIncomingTrafficQuestion(
                      req.id,
                      hasTraffic: false,
                    ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 42),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text('NO (Clear)'),
                  ),
                ),
              ],
            )
          else
            Text(
              req.status == 'yes_traffic'
                  ? 'You replied: YES (Traffic alert sent)'
                  : 'You replied: NO (Road clear)',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: req.status == 'yes_traffic'
                    ? VanetColors.warningOrange
                    : VanetColors.successGreen,
              ),
            ),
        ],
      ),
    );
  }
}
