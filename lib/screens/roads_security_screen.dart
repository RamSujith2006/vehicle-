import 'package:flutter/material.dart';
import '../services/vanet_security_pipeline_service.dart';
import '../state/vanet_controller.dart';
import '../theme/vanet_theme.dart';
import 'connections_screen.dart';

enum _HubTab { pipeline, realRoads, peers }

class RoadsSecurityScreen extends StatefulWidget {
  const RoadsSecurityScreen({
    super.key,
    required this.controller,
    required this.onOpenMap,
    required this.onOpenAlerts,
  });

  final VanetController controller;
  final VoidCallback onOpenMap;
  final VoidCallback onOpenAlerts;

  @override
  State<RoadsSecurityScreen> createState() => _RoadsSecurityScreenState();
}

class _RoadsSecurityScreenState extends State<RoadsSecurityScreen> {
  _HubTab _tab = _HubTab.pipeline;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        final pendingPeers = c.pendingIncomingCount;

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 16,
            title: const Row(
              children: [
                Icon(Icons.alt_route_rounded, size: 22),
                SizedBox(width: 10),
                Text('Real Roads & Security'),
              ],
            ),
            actions: [
              IconButton(
                tooltip: c.locatingGps
                    ? 'Refreshing real roads...'
                    : 'Refresh real road data',
                onPressed: c.locatingGps ? null : c.refreshRealLocation,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          body: Column(
            children: [
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                child: Row(
                  children: [
                    _segChip(
                      label: 'Pipeline',
                      icon: Icons.security_rounded,
                      selected: _tab == _HubTab.pipeline,
                      onTap: () => setState(() => _tab = _HubTab.pipeline),
                    ),
                    const SizedBox(width: 8),
                    _segChip(
                      label: 'Real Roads (${c.realRoads.length})',
                      icon: Icons.route_rounded,
                      selected: _tab == _HubTab.realRoads,
                      onTap: () => setState(() => _tab = _HubTab.realRoads),
                    ),
                    const SizedBox(width: 8),
                    _segChip(
                      label: pendingPeers > 0 ? 'Peers ($pendingPeers)' : 'Peers',
                      icon: Icons.people_rounded,
                      selected: _tab == _HubTab.peers,
                      onTap: () => setState(() => _tab = _HubTab.peers),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: switch (_tab) {
                  _HubTab.pipeline => _buildPipelineBody(context, c),
                  _HubTab.realRoads => _buildRealRoadsBody(context, c),
                  _HubTab.peers => ConnectionsScreen(
                      controller: c,
                      onOpenMap: widget.onOpenMap,
                      onOpenAlerts: widget.onOpenAlerts,
                      embedded: true,
                    ),
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _segChip({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          decoration: BoxDecoration(
            color: selected ? VanetColors.primaryBlue : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 15,
                color: selected ? Colors.white : VanetColors.textMuted,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : VanetColors.textDark,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPipelineBody(BuildContext context, VanetController c) {
    final p = c.pipeline;
    final t = p.telemetry;
    final isHigh = p.isHighThreat;
    final accent = isHigh ? VanetColors.alertRed : VanetColors.successGreen;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // Stage 1: Data Collection Table (matches uploaded architecture diagram)
        _card(
          title: '1. Data Collection (Live Vehicle Telemetry)',
          subtitle: 'Real GPS & road parameters — no clustering',
          icon: Icons.dataset_linked_rounded,
          iconColor: const Color(0xFF7C3AED),
          child: Column(
            children: [
              _kvRow('Vehicle ID', t.vehicleId),
              _kvRow('Vehicle speed', '${t.speedKmh.toStringAsFixed(0)} km/h'),
              _kvRow(
                'Acceleration',
                '${t.accelerationMs2.toStringAsFixed(2)} m/s²',
              ),
              _kvRow(
                'Brake status',
                t.brakeStatus,
                valueColor: t.brakeActivated
                    ? VanetColors.alertRed
                    : VanetColors.successGreen,
              ),
              _kvRow('Traffic information', t.trafficInfo),
              _kvRow(
                'Emergency message',
                t.emergencyMessage,
                valueColor: t.emergencyMessage != 'None'
                    ? VanetColors.alertRed
                    : VanetColors.textDark,
              ),
              _kvRow('Timestamp', t.formattedTimestamp, isLast: true),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // Stage 2: Trust Score Calculation
        _card(
          title: '2. Trust Score Calculation',
          subtitle: 'Overall Trust: ${(p.trust.overallScore * 100).toStringAsFixed(1)}%',
          icon: Icons.verified_user_rounded,
          iconColor: const Color(0xFFD97706),
          child: Column(
            children: [
              _metricBar('Packet Delivery Ratio', p.trust.packetDeliveryRatio),
              _metricBar('Authentication Reliability', p.trust.authReliability),
              _metricBar('Message Integrity', p.trust.messageIntegrity),
              _metricBar('Authentication Efficiency', p.trust.authEfficiency),
              _kvRow(
                'Auth Processing Time',
                '${p.trust.authProcessingTimeMs.toStringAsFixed(2)} ms',
                isLast: true,
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // Stage 3: SHA-256 & HSOA Key Generation
        _card(
          title: '3. SHA-256 & HSOA Key Generation',
          subtitle:
              'Hooded Seal Optimization (${p.hsoaIterations} iterations • fitness ${p.hsoaBestFitness.toStringAsFixed(3)})',
          icon: Icons.key_rounded,
          iconColor: const Color(0xFFEA580C),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'SHA-256 Digest:',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: VanetColors.textMuted,
                ),
              ),
              const SizedBox(height: 3),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: VanetColors.border),
                ),
                child: Text(
                  p.sha256Digest,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontFamily: 'monospace',
                    color: VanetColors.textDark,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              _kvRow(
                'Selected Session Key (Ks)',
                '${p.selectedSessionKey.substring(0, 12)}...',
                valueColor: VanetColors.primaryBlue,
                isLast: true,
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // Stage 4: Threat Level Prediction & Adaptive Authentication
        _card(
          title: '4. Threat Level Prediction (τ = 0.5)',
          subtitle: isHigh
              ? 'High Threat (T = ${p.threatScore.toStringAsFixed(2)} ≥ 0.5)'
              : 'Low Threat (T = ${p.threatScore.toStringAsFixed(2)} < 0.5)',
          icon: isHigh ? Icons.gpp_maybe_rounded : Icons.shield_rounded,
          iconColor: accent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: p.threatScore,
                  minHeight: 8,
                  backgroundColor: const Color(0xFFE2E8F0),
                  valueColor: AlwaysStoppedAnimation<Color>(accent),
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: accent.withValues(alpha: 0.45)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isHigh
                          ? 'Post-Quantum Authentication (High Threat)'
                          : 'Lightweight Authentication (Low Threat)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      p.authAlgorithmLabel,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: VanetColors.textDark,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () =>
                          c.runSecurityCheck(simulateHighThreat: false),
                      child: const Text('Run Low Threat'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: () =>
                          c.runSecurityCheck(simulateHighThreat: true),
                      style: FilledButton.styleFrom(
                        backgroundColor: VanetColors.alertRed,
                      ),
                      child: const Text('Test High Threat'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // Stage 5: Auth Server -> Key Retrieval -> Decryption -> Delivery
        _card(
          title: '5. Secure Verification & Delivery',
          subtitle: 'End-to-end verified VANET communication',
          icon: Icons.task_alt_rounded,
          iconColor: VanetColors.successGreen,
          child: Column(
            children: [
              _stepRow(
                'Authentication Server',
                'Receives & verifies authenticated message',
                p.serverVerified,
              ),
              _stepRow(
                'Secure Key Retrieval',
                'Retrieved session key (Ks) from Key Store',
                p.keyRetrieved,
              ),
              _stepRow(
                'Decryption Process',
                'Decrypted payload using Ks',
                p.decryptionSuccess,
              ),
              _stepRow(
                'Secure Message Delivery',
                p.lastPayloadSummary,
                p.messageDelivered,
                isLast: true,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRealRoadsBody(BuildContext context, VanetController c) {
    final roads = c.realRoads;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: VanetColors.softBlueBg,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.route_rounded,
                color: VanetColors.navyBar,
                size: 24,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.currentAreaLabel,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: VanetColors.navyBar,
                      ),
                    ),
                    Text(
                      '${roads.length} real named road(s) fetched from OpenStreetMap & OSRM',
                      style: const TextStyle(
                        fontSize: 12,
                        color: VanetColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton(
                onPressed: c.locatingGps ? null : c.refreshRealLocation,
                style: FilledButton.styleFrom(
                  backgroundColor: VanetColors.primaryBlue,
                  minimumSize: const Size(0, 36),
                ),
                child: const Text('Fetch'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (roads.isEmpty)
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: VanetColors.border),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.add_road_rounded,
                  size: 40,
                  color: VanetColors.textMuted,
                ),
                const SizedBox(height: 8),
                const Text(
                  'No real road segments loaded yet',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: VanetColors.textDark,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Tap Fetch above to pull real named roads (speed limits, lanes, geometry) around your GPS location from OpenStreetMap.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: VanetColors.textMuted),
                ),
              ],
            ),
          )
        else
          ...roads.map((road) => _roadCard(c, road)),
      ],
    );
  }

  Widget _roadCard(VanetController c, RealRoadSegment road) {
    final isSelected = c.selectedRoadId == road.id;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: isSelected ? VanetColors.highlightCardBg : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isSelected ? VanetColors.primaryBlue : VanetColors.border,
          width: isSelected ? 1.5 : 1,
        ),
      ),
      child: ListTile(
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: VanetColors.softBlueBg,
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(
            Icons.add_road_rounded,
            color: VanetColors.primaryBlue,
          ),
        ),
        title: Text(
          road.name,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
        ),
        subtitle: Text(
          '${road.roadType.toUpperCase()} • ${road.speedLimitKmh} km/h limit • ${road.lanes} lanes • ${road.source}',
          style: const TextStyle(fontSize: 12, color: VanetColors.textMuted),
        ),
        trailing: const Icon(Icons.map_outlined, color: VanetColors.primaryBlue),
        onTap: () {
          c.selectRealRoad(road);
          widget.onOpenMap();
        },
      ),
    );
  }

  Widget _card({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color iconColor,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: VanetColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, color: iconColor, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: VanetColors.textDark,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: VanetColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _kvRow(
    String label,
    String value, {
    Color? valueColor,
    bool isLast = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 7),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : const Border(bottom: BorderSide(color: Color(0xFFF1F5F9))),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 12.5, color: VanetColors.textMuted),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: valueColor ?? VanetColors.textDark,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _metricBar(String label, double value) {
    final pct = (value * 100).round();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  color: VanetColors.textDark,
                ),
              ),
              Text(
                '$pct%',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: VanetColors.primaryBlue,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LinearProgressIndicator(
              value: value.clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: const Color(0xFFE2E8F0),
              valueColor:
                  const AlwaysStoppedAnimation<Color>(VanetColors.primaryBlue),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepRow(
    String title,
    String subtitle,
    bool ok, {
    bool isLast = false,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            ok ? Icons.check_circle_rounded : Icons.pending_outlined,
            size: 18,
            color: ok ? VanetColors.successGreen : VanetColors.textMuted,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: VanetColors.textDark,
                  ),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: VanetColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
