import 'package:flutter/material.dart';
import '../models/traffic_models.dart';
import '../models/vanet_data.dart';
import '../state/vanet_controller.dart';
import '../theme/vanet_theme.dart';
import '../widgets/satellite_map_view.dart';
import 'alert_details_screen.dart';

class MapScreen extends StatelessWidget {
  const MapScreen({
    super.key,
    required this.controller,
    required this.onOpenAlertsTab,
    required this.onOpenConnectTab,
    required this.onNavigateTab,
  });

  final VanetController controller;
  final VoidCallback onOpenAlertsTab;
  final VoidCallback onOpenConnectTab;
  final ValueChanged<int> onNavigateTab;

  void _openAlertDetails(BuildContext context) {
    if (controller.activeAlert == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AlertDetailsScreen(
          controller: controller,
          onSelectTab: onNavigateTab,
        ),
      ),
    );
  }

  String _formatClock(DateTime? dt) {
    if (dt == null) return '--:--';
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final alert = controller.activeAlert;
        final vehicle = controller.selectedVehicle;
        final zone = controller.selectedZone;
        final summary = controller.trafficSummary;
        final unread = controller.unreadAlertCount;
        final visiblePoints = controller.activeTrajectoryPoints;
        final hasBottomSheet =
            zone != null || controller.showVehicleInspector || alert != null;
        final bottomOffset = controller.isReplayMode
            ? (hasBottomSheet ? 276.0 : 186.0)
            : (hasBottomSheet ? 210.0 : 124.0);

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 16,
            title: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(7),
                  child: Image.asset(
                    'assets/images/app_logo.png',
                    width: 28,
                    height: 28,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 8),
                const Flexible(
                  child: Text(
                    'TrafficSense GPS',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: controller.isReplayMode
                        ? VanetColors.warningAmber.withValues(alpha: 0.28)
                        : (controller.firebaseReady
                            ? VanetColors.successGreen.withValues(alpha: 0.25)
                            : Colors.white.withValues(alpha: 0.16)),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    controller.isReplayMode
                        ? 'REPLAY'
                        : (controller.firebaseReady ? 'CLOUD LIVE' : 'GPS LIVE'),
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      color: controller.isReplayMode
                          ? const Color(0xFFFDE68A)
                          : const Color(0xFF86EFAC),
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Toggle Replay Mode',
                onPressed: controller.allTrajectoryPoints.isNotEmpty
                    ? controller.toggleReplayMode
                    : null,
                icon: Icon(
                  controller.isReplayMode
                      ? Icons.stop_circle_outlined
                      : Icons.history_rounded,
                ),
              ),
              IconButton(
                tooltip: 'Notifications',
                onPressed: onOpenAlertsTab,
                icon: Badge(
                  isLabelVisible: unread > 0,
                  label: Text('$unread'),
                  child: const Icon(Icons.notifications_none_rounded),
                ),
              ),
            ],
          ),
          body: Column(
            children: [
              // Monitoring + Dataset + Layer Status Strip
              Container(
                width: double.infinity,
                color: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: controller.toggleMonitoring,
                      child: Row(
                        children: [
                          Container(
                            width: 8.5,
                            height: 8.5,
                            decoration: BoxDecoration(
                              color: controller.isMonitoring
                                  ? VanetColors.successGreen
                                  : VanetColors.warningAmber,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            controller.isMonitoring ? 'Active' : 'Paused',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: controller.isMonitoring
                                  ? VanetColors.successGreen
                                  : VanetColors.warningOrange,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _tinyToggleChip(
                              label: 'Zones',
                              active: controller.showCongestionZones,
                              onTap: controller.toggleCongestionZones,
                            ),
                            const SizedBox(width: 6),
                            _tinyToggleChip(
                              label: 'Points',
                              active: controller.showTrajectoryPoints,
                              onTap: controller.toggleTrajectoryPoints,
                            ),
                            const SizedBox(width: 6),
                            _tinyToggleChip(
                              label: 'Trails',
                              active: controller.showTrajectoryTrails,
                              onTap: controller.toggleTrajectoryTrails,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    GestureDetector(
                      onTap: controller.toggleMapStyle,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: VanetColors.softBlueBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              controller.satelliteView
                                  ? Icons.satellite_alt_rounded
                                  : Icons.map_rounded,
                              size: 13,
                              color: VanetColors.navyBar,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              controller.satelliteView ? 'Satellite' : 'Street',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: VanetColors.navyBar,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Main Map + Floating Legend/KPI + Replay Scrubber + Bottom Sheet
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: SatelliteMapView(
                        center: controller.mapCenter,
                        primaryRoute: controller.primaryRoute,
                        secondaryRoute: controller.secondaryRoute,
                        userGpsLocation: controller.userGpsLocation,
                        vehicles: controller.vehicles,
                        congestionZones: controller.congestionZones,
                        trajectoryPoints: visiblePoints,
                        selectedZoneId: controller.selectedZone?.id,
                        showCongestionZones: controller.showCongestionZones,
                        showTrajectoryPoints: controller.showTrajectoryPoints,
                        showTrajectoryTrails: controller.showTrajectoryTrails,
                        alertPin: alert?.pinLatLng,
                        isSatellite: controller.satelliteView,
                        useGoogleMaps: controller.useGoogleMaps,
                        trafficEnabled: controller.trafficLayerEnabled,
                        zoom: controller.zoomLevel,
                        selectedVehicleIndex: controller.selectedVehicleIndex,
                        followSelected: controller.followSelectedVehicle,
                        showVehicles: true,
                        showV2VLinks: true,
                        showMapControls: true,
                        controlsBottomOffset: bottomOffset,
                        onVehicleTap: (i) =>
                            controller.selectVehicle(i, openInspector: true),
                        onZoneTap: (zoneId) => controller.selectZone(zoneId),
                        onAlertTap: () => _openAlertDetails(context),
                        onToggleLayer: controller.toggleMapStyle,
                        onLocatePressed: controller.refreshRealLocation,
                      ),
                    ),

                    // Top floating legend & live summary ribbon
                    Positioned(
                      left: 10,
                      right: 10,
                      top: 10,
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.94),
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.14),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _legendDot(TrafficSeverity.freeFlow.color, 'Free'),
                                const SizedBox(width: 7),
                                _legendDot(TrafficSeverity.moderate.color, 'Mod'),
                                const SizedBox(width: 7),
                                _legendDot(TrafficSeverity.heavy.color, 'Heavy'),
                                const SizedBox(width: 7),
                                _legendDot(TrafficSeverity.severe.color, 'Severe'),
                              ],
                            ),
                          ),
                          const Spacer(),
                          GestureDetector(
                            onTap: onOpenConnectTab,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: VanetColors.navyBar.withValues(alpha: 0.92),
                                borderRadius: BorderRadius.circular(10),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.18),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Text(
                                summary.totalPoints == 0
                                    ? 'Tap to load data'
                                    : '${summary.avgNetworkSpeedKmh.toStringAsFixed(0)} km/h • ${controller.congestionZones.length} zones',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Replay Scrubber + Bottom Sheet
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (controller.isReplayMode)
                            _buildReplayBar(controller, visiblePoints.length),
                          if (zone != null)
                            _buildZoneInspectorSheet(context, zone)
                          else if (controller.showVehicleInspector)
                            _buildVehicleInspectorSheet(context, vehicle)
                          else if (alert != null)
                            _buildAlertSheet(context, alert)
                          else
                            _buildTrafficSummarySheet(context, summary),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _tinyToggleChip({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: active ? VanetColors.primaryBlue : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: active ? Colors.white : VanetColors.textMuted,
          ),
        ),
      ),
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 3),
        Text(
          label,
          style: const TextStyle(
            fontSize: 10.2,
            fontWeight: FontWeight.w700,
            color: VanetColors.textDark,
          ),
        ),
      ],
    );
  }

  Widget _buildReplayBar(VanetController c, int visibleCount) {
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: VanetColors.navyBar.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.24),
            blurRadius: 10,
          ),
        ],
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: c.toggleReplayPlayback,
            icon: Icon(
              c.isReplayPlaying
                  ? Icons.pause_circle_filled_rounded
                  : Icons.play_circle_filled_rounded,
              color: Colors.white,
              size: 30,
            ),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            tooltip: c.isReplayPlaying ? 'Pause Replay' : 'Play Replay',
          ),
          const SizedBox(width: 6),
          Expanded(
            child: SliderTheme(
              data: SliderThemeData(
                activeTrackColor: const Color(0xFF60A5FA),
                inactiveTrackColor: Colors.white.withValues(alpha: 0.28),
                thumbColor: Colors.white,
                overlayShape: SliderComponentShape.noOverlay,
                trackHeight: 3.5,
              ),
              child: Slider(
                value: c.replayProgress.clamp(0.1, 1.0),
                min: 0.1,
                max: 1.0,
                onChanged: c.setReplayProgress,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _formatClock(c.replayCurrentTime),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                '$visibleCount pts',
                style: const TextStyle(
                  color: Color(0xFFBFDBFE),
                  fontSize: 9.5,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTrafficSummarySheet(
    BuildContext context,
    RoadTrafficSummary summary,
  ) {
    final hasData = summary.totalPoints > 0;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _handleBar(),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: hasData
                      ? summary.overallSeverity.softColor
                      : VanetColors.softBlueBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  hasData ? Icons.hub_rounded : Icons.dataset_outlined,
                  color: hasData
                      ? summary.overallSeverity.color
                      : VanetColors.primaryBlue,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasData
                          ? '${summary.clusterCount} Congestion Zone(s) • ${summary.overallSeverity.label}'
                          : 'Ready for GPS Traffic Analysis',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: VanetColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasData
                          ? '${summary.uniqueVehicles} vehicles • Avg ${summary.avgNetworkSpeedKmh.toStringAsFixed(1)} km/h • ${summary.densityPerKm2.toStringAsFixed(0)} veh/km²'
                          : controller.currentAreaLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: VanetColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton(
                onPressed: hasData
                    ? onOpenConnectTab
                    : () => controller.loadPresetDataset(
                          'local_probe',
                          generateAlerts: true,
                        ),
                style: FilledButton.styleFrom(
                  backgroundColor: VanetColors.primaryBlue,
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                child: Text(hasData ? 'Analyze' : 'Load Data'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildZoneInspectorSheet(BuildContext context, CongestionZone zone) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.16),
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _handleBar(),
          const SizedBox(height: 8),
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: zone.severity.softColor,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  zone.severity.label.toUpperCase(),
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: zone.severity.color,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${zone.label} • ${zone.roadName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: VanetColors.textDark,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded, size: 20),
                onPressed: () => controller.selectZone(null),
                tooltip: 'Close zone inspector',
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _telemetryPill(
                'Avg ${zone.avgSpeedKmh.toStringAsFixed(1)} km/h',
                zone.severity.color,
              ),
              _telemetryPill(
                '${zone.densityPerKm2.toStringAsFixed(0)} veh/km²',
                VanetColors.navyBar,
              ),
              _telemetryPill(
                '${zone.vehicleCount} vehicles',
                VanetColors.primaryBlue,
              ),
              _telemetryPill(
                'AI ${(zone.confidence * 100).round()}%',
                VanetColors.successGreen,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            zone.recommendation,
            style: const TextStyle(
              fontSize: 12.5,
              color: VanetColors.textMuted,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 10),
          ElevatedButton.icon(
            onPressed: onOpenConnectTab,
            icon: const Icon(Icons.analytics_rounded, size: 18),
            label: const Text('Open Full AI Analytics'),
          ),
        ],
      ),
    );
  }

  Widget _buildAlertSheet(BuildContext context, VanetAlertItem alert) {
    final isResolved = alert.severity == VanetAlertSeverity.resolved;
    final accent = isResolved
        ? VanetColors.successGreen
        : (alert.trafficSeverity?.color ?? VanetColors.warningOrange);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _handleBar(),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  isResolved
                      ? Icons.check_circle_rounded
                      : Icons.warning_rounded,
                  color: accent,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      alert.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: VanetColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      alert.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: VanetColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(
                Icons.location_on_outlined,
                size: 16,
                color: VanetColors.primaryBlue,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  alert.location,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    color: VanetColors.textDark,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Text(
                alert.relativeTime,
                style: const TextStyle(
                  fontSize: 12,
                  color: VanetColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: () => _openAlertDetails(context),
            child: const Text('View alert details'),
          ),
        ],
      ),
    );
  }

  Widget _buildVehicleInspectorSheet(
    BuildContext context,
    RealVehicleNode vehicle,
  ) {
    final trustPct = (vehicle.trustScore * 100).toStringAsFixed(0);
    final authLabel = vehicle.authMethod == AuthMethod.postQuantum
        ? 'Post-Quantum'
        : 'Lightweight';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _handleBar(),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: VanetColors.softBlueBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.directions_car_filled_rounded,
                  color: vehicle.isSelf
                      ? VanetColors.primaryBlue
                      : VanetColors.successGreen,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      vehicle.name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: VanetColors.textDark,
                      ),
                    ),
                    Text(
                      '${vehicle.roadName} • ${vehicle.speedKmh} km/h',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        color: VanetColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded, size: 20),
                onPressed: controller.closeVehicleInspector,
                tooltip: 'Close',
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _telemetryPill('Trust $trustPct%', VanetColors.successGreen),
              const SizedBox(width: 8),
              _telemetryPill(authLabel, VanetColors.primaryBlue),
              const SizedBox(width: 8),
              _telemetryPill('${vehicle.packetsSent} sent', VanetColors.navyBar),
            ],
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: () {
              controller.recordCurrentGpsSample();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Captured GPS trajectory point into dataset'),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            icon: const Icon(Icons.add_location_alt_rounded, size: 18),
            label: const Text('Record GPS Sample'),
          ),
        ],
      ),
    );
  }

  Widget _handleBar() {
    return Center(
      child: Container(
        width: 38,
        height: 4,
        decoration: BoxDecoration(
          color: const Color(0xFFCBD5E1),
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }

  Widget _telemetryPill(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
