import 'package:flutter/material.dart';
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

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final alert = controller.activeAlert;
        final vehicle = controller.selectedVehicle;
        final unread = controller.unreadAlertCount;
        final peerCount = controller.vehicles.length - 1;
        final p = controller.pipeline;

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
                    'VANET LiveTrack',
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
                    color: controller.backgroundMonitoringEnabled
                        ? VanetColors.successGreen.withValues(alpha: 0.28)
                        : Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    controller.backgroundMonitoringEnabled ? 'BG LIVE' : 'LOCAL',
                    style: const TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF86EFAC),
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ],
            ),
            actions: [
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
              // Monitoring status + real road count strip
              Container(
                width: double.infinity,
                color: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: controller.toggleMonitoring,
                      child: Row(
                        children: [
                          Container(
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              color: controller.isMonitoring
                                  ? VanetColors.successGreen
                                  : VanetColors.warningAmber,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            controller.isMonitoring
                                ? 'Monitoring active'
                                : 'Monitoring paused',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: controller.isMonitoring
                                  ? VanetColors.successGreen
                                  : VanetColors.warningOrange,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: controller.toggleMapStyle,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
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
                              controller.satelliteView
                                  ? 'Satellite • ${peerCount == 0 ? "Only You" : "$peerCount peers"}'
                                  : 'Street • ${peerCount == 0 ? "Only You" : "$peerCount peers"}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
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

              // Real Road Map + Live Security Pill + Bottom Sheet
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: SatelliteMapView(
                        center: controller.mapCenter,
                        primaryRoute: controller.primaryRoute,
                        secondaryRoute: controller.secondaryRoute,
                        realRoads: controller.realRoads,
                        selectedRoadId: controller.selectedRoadId,
                        userGpsLocation: controller.userGpsLocation,
                        vehicles: controller.vehicles,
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
                        controlsBottomOffset:
                            (controller.showVehicleInspector || alert != null)
                                ? 200
                                : 112,
                        onVehicleTap: (i) =>
                            controller.selectVehicle(i, openInspector: true),
                        onAlertTap: () => _openAlertDetails(context),
                        onToggleLayer: controller.toggleMapStyle,
                        onLocatePressed: controller.refreshRealLocation,
                      ),
                    ),

                    // Top-left Live Vehicle + Real Speed Pill
                    Positioned(
                      left: 12,
                      top: 12,
                      child: GestureDetector(
                        onTap: () => controller.selectVehicle(
                          controller.selectedVehicleIndex,
                          openInspector: !controller.showVehicleInspector,
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.95),
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.16),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.directions_car_filled_rounded,
                                size: 16,
                                color: vehicle.isSelf
                                    ? VanetColors.primaryBlue
                                    : VanetColors.successGreen,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                controller.locatingGps
                                    ? 'Fetching real roads...'
                                    : '${vehicle.isSelf ? "You" : vehicle.name} • ${vehicle.speedKmh} km/h',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: VanetColors.textDark,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    // Top-right active adaptive security algorithm chip
                    Positioned(
                      right: 12,
                      top: 12,
                      child: GestureDetector(
                        onTap: onOpenConnectTab,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: (p.isHighThreat
                                    ? VanetColors.alertRed
                                    : VanetColors.navyBar)
                                .withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.18),
                                blurRadius: 6,
                              ),
                            ],
                          ),
                          child: Text(
                            p.isHighThreat ? 'FrodoKEM PQ' : 'ASCON-AEAD 128',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Bottom Sheet
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: controller.showVehicleInspector
                          ? _buildVehicleInspectorSheet(context, vehicle)
                          : (alert != null
                              ? _buildAlertSheet(context, alert)
                              : _buildRealRoadSummarySheet(context)),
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

  Widget _buildRealRoadSummarySheet(BuildContext context) {
    final acceptedPeers = controller.connections
        .where((c) => c.status == 'accepted')
        .toList();

    return GestureDetector(
      onTap: onOpenConnectTab,
      child: Container(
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
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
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
                  child: const Icon(
                    Icons.add_road_rounded,
                    color: VanetColors.primaryBlue,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        controller.realRoads.isEmpty
                            ? (acceptedPeers.isEmpty
                                ? 'No Connected Vehicles Yet'
                                : '${acceptedPeers.length} Connected Vehicle(s)')
                            : '${controller.realRoads.length} Real Roads Loaded',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: VanetColors.textDark,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        controller.currentAreaLabel,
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
                const Icon(
                  Icons.chevron_right_rounded,
                  color: VanetColors.textMuted,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAlertSheet(BuildContext context, VanetAlertItem alert) {
    final isResolved = alert.severity == VanetAlertSeverity.resolved;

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
          Center(
            child: Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFCBD5E1),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: (isResolved
                          ? VanetColors.successGreen
                          : VanetColors.warningOrange)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  isResolved
                      ? Icons.check_circle_rounded
                      : Icons.warning_rounded,
                  color: isResolved
                      ? VanetColors.successGreen
                      : VanetColors.warningOrange,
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
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: VanetColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      alert.subtitle,
                      style: const TextStyle(
                        fontSize: 13,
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
            child: const Text('View alert'),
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
    final algo = controller.pipeline.isHighThreat
        ? 'FrodoKEM PQ'
        : 'ASCON-AEAD 128';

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
          Center(
            child: Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFCBD5E1),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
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
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _telemetryPill('Trust $trustPct%', VanetColors.successGreen),
              _telemetryPill(algo, VanetColors.primaryBlue),
              _telemetryPill('${vehicle.packetsSent} sent', VanetColors.navyBar),
            ],
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: () async {
              final msgId = await controller.sendEncryptedBeacon(
                controller.selectedVehicleIndex,
              );
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Verified V2V message $msgId sent'),
                  behavior: SnackBarBehavior.floating,
                  duration: const Duration(seconds: 2),
                ),
              );
            },
            icon: const Icon(Icons.lock_rounded, size: 18),
            label: const Text('Send Encrypted V2V Message'),
          ),
        ],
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
