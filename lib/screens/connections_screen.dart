import 'package:flutter/material.dart';
import '../services/firebase_sync_service.dart';
import '../state/vanet_controller.dart';
import '../theme/vanet_theme.dart';

class ConnectionsScreen extends StatefulWidget {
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
  State<ConnectionsScreen> createState() => _ConnectionsScreenState();
}

class _ConnectionsScreenState extends State<ConnectionsScreen> {
  final _emailCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();

  @override
  void dispose() {
    _emailCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendInvitation() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a valid Gmail address'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    await widget.controller.invitePeerByEmail(
      email: email,
      name: _nameCtrl.text,
    );
    _emailCtrl.clear();
    _nameCtrl.clear();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Invitation sent to the other driver\'s Gmail!'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        final accepted =
            c.connections.where((e) => e.status == 'accepted').toList();
        final pending =
            c.connections.where((e) => e.status != 'accepted').toList();

        final body = ListView(
          padding: const EdgeInsets.all(14),
          children: [
              // Invite by Gmail Card
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: VanetColors.border),
                ),
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Connect Driver by Gmail',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: VanetColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Your Gmail: ${c.userEmail}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: VanetColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: TextField(
                            controller: _emailCtrl,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(
                              hintText: 'friend@gmail.com',
                              labelText: 'Peer Gmail',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: _nameCtrl,
                            decoration: const InputDecoration(
                              hintText: 'Alex',
                              labelText: 'Name (optional)',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ElevatedButton.icon(
                      onPressed: _sendInvitation,
                      icon: const Icon(Icons.person_add_alt_1_rounded, size: 19),
                      label: const Text('Send Invitation'),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // Connected Two-Way Vehicles
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'Connected Vehicles (Live Two-Way GPS)',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: VanetColors.textDark,
                      ),
                    ),
                  ),
                  if (accepted.isNotEmpty)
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
                      label: Text('Ask All (${accepted.length})'),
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
              if (accepted.isEmpty)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: VanetColors.border),
                  ),
                  child: const Text(
                    'No connected vehicles yet. Enter the other driver\'s Google/Gmail address above and tap Send Invitation. Once they accept, both cars appear on the real map.',
                    style: TextStyle(
                      fontSize: 13,
                      color: VanetColors.textMuted,
                    ),
                  ),
                )
              else
                ...accepted.map(
                  (peer) => _buildConnectedCard(context, c, peer),
                ),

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

              // Pending Invitations
              if (pending.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text(
                  'Pending Invitations',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: VanetColors.textDark,
                  ),
                ),
                const SizedBox(height: 8),
                ...pending.map((p) => _buildPendingCard(c, p)),
              ],
          ],
        );

        if (widget.embedded) {
          return body;
        }

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 16,
            title: const Row(
              children: [
                Icon(Icons.people_outline_rounded, size: 22),
                SizedBox(width: 10),
                Text('Connections & Traffic'),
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
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: VanetColors.border),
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
                  color: VanetColors.successGreenSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.directions_car_filled_rounded,
                  color: VanetColors.successGreen,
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
                      '${peer.peerEmail} • ${peer.peerSharingEnabled ? "Sharing GPS (${peer.peerSpeedKmh} km/h)" : "Waiting for GPS"}',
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
                onPressed: widget.onOpenMap,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () async {
                    await c.sendTrafficRequestToPeer(peer);
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Asked ${peer.peerName}: "Traffic or not?"',
                        ),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                  icon: const Icon(Icons.traffic_rounded, size: 18),
                  label: const Text('Ask Traffic or Not?'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: () => c.declineOrRemoveConnection(peer.id),
                style: OutlinedButton.styleFrom(
                  foregroundColor: VanetColors.alertRed,
                  side: const BorderSide(color: VanetColors.alertRed),
                  minimumSize: const Size(86, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text('Stop'),
              ),
            ],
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
                      ? 'Waiting peer reply'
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

  Widget _buildPendingCard(VanetController c, ConnectionRecord peer) {
    final isIncoming = peer.status == 'pending_incoming';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: VanetColors.border),
      ),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  peer.peerName,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                Text(
                  '${peer.peerEmail} • ${isIncoming ? "Wants to share live location" : "Waiting for peer to accept"}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: VanetColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          if (isIncoming) ...[
            ElevatedButton(
              onPressed: () => c.acceptConnection(peer.id),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(76, 36),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              child: const Text('Accept'),
            ),
            const SizedBox(width: 6),
            IconButton(
              icon: const Icon(Icons.close, color: VanetColors.alertRed),
              onPressed: () => c.declineOrRemoveConnection(peer.id),
            ),
          ] else
            IconButton(
              icon: const Icon(Icons.close, color: VanetColors.textMuted),
              tooltip: 'Cancel invitation',
              onPressed: () => c.declineOrRemoveConnection(peer.id),
            ),
        ],
      ),
    );
  }
}
