import 'package:flutter/material.dart';
import '../models/traffic_models.dart';
import '../state/vanet_controller.dart';
import '../theme/vanet_theme.dart';
import '../widgets/satellite_map_view.dart';

class AlertDetailsScreen extends StatelessWidget {
  const AlertDetailsScreen({
    super.key,
    required this.controller,
    required this.onSelectTab,
  });

  final VanetController controller;
  final ValueChanged<int> onSelectTab;

  Future<void> _deleteAlertAndClose(
    BuildContext context,
    String alertId,
  ) async {
    await controller.deleteAlert(alertId);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Alert deleted'),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final alert = controller.activeAlert;
        if (alert == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Alert details')),
            body: const Center(child: Text('No active alert selected.')),
          );
        }

        final isResolved = alert.severity == VanetAlertSeverity.resolved;
        final bannerColor = isResolved
            ? VanetColors.successGreen
            : (alert.trafficSeverity?.color ?? VanetColors.warningOrange);

        return Scaffold(
          appBar: AppBar(
            title: const Text('Alert details'),
            actions: [
              IconButton(
                onPressed: () => _deleteAlertAndClose(context, alert.id),
                icon: const Icon(Icons.delete_outline_rounded),
                tooltip: 'Delete alert',
              ),
            ],
          ),
          body: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: bannerColor,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                isResolved
                                    ? Icons.check_circle_outline_rounded
                                    : Icons.warning_rounded,
                                color: Colors.white,
                                size: 22,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  alert.bannerTitle,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(
                        height: 225,
                        child: SatelliteMapView(
                          center: alert.pinLatLng,
                          primaryRoute: controller.primaryRoute,
                          secondaryRoute: controller.secondaryRoute,
                          userGpsLocation: controller.userGpsLocation,
                          vehicles: controller.vehicles,
                          alertPin: alert.pinLatLng,
                          isSatellite: controller.satelliteView,
                          useGoogleMaps: controller.useGoogleMaps,
                          trafficEnabled: controller.trafficLayerEnabled,
                          zoom: 17.8,
                          selectedVehicleIndex: controller.selectedVehicleIndex,
                          showVehicles: true,
                          showReportedCallout: true,
                          showMapControls: true,
                          onVehicleTap: (i) =>
                              controller.selectVehicle(i, openInspector: false),
                          onToggleLayer: controller.toggleMapStyle,
                          onLocatePressed: controller.refreshRealLocation,
                        ),
                      ),
                      Container(
                        color: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: Column(
                          children: [
                            _buildDetailRow(
                              icon: Icons.location_on_rounded,
                              iconColor: VanetColors.primaryBlue,
                              text: alert.location,
                            ),
                            const Divider(height: 1, color: VanetColors.border),
                            _buildDetailRow(
                              icon: Icons.access_time_rounded,
                              iconColor: VanetColors.textMuted,
                              text: alert.formattedClockTime,
                            ),
                            const Divider(height: 1, color: VanetColors.border),
                            _buildDetailRow(
                              icon: Icons.directions_car_filled_rounded,
                              iconColor: VanetColors.textMuted,
                              text: alert.isAiCongestionAlert
                                  ? '${alert.vehicleCount ?? 0} clustered vehicles • Avg ${alert.avgSpeedKmh?.toStringAsFixed(1) ?? "--"} km/h'
                                  : 'Vehicle ${alert.vehicleId}',
                            ),
                            if (alert.isAiCongestionAlert) ...[
                              const Divider(height: 1, color: VanetColors.border),
                              _buildDetailRow(
                                icon: Icons.psychology_rounded,
                                iconColor: VanetColors.primaryBlue,
                                text:
                                    'Density: ${alert.densityPerKm2?.toStringAsFixed(0) ?? "--"} veh/km² • AI Confidence: ${((alert.confidence ?? 0.8) * 100).round()}%',
                              ),
                            ],
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: isResolved
                                ? VanetColors.successGreenSoft
                                : VanetColors.softBlueBg,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                isResolved
                                    ? Icons.verified_user_rounded
                                    : Icons.info_outline_rounded,
                                color: isResolved
                                    ? VanetColors.successGreen
                                    : VanetColors.navyBar,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  alert.detailMessage,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    color: VanetColors.textDark,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 4, 14, 18),
                        child: Column(
                          children: [
                            if (!isResolved) ...[
                              OutlinedButton.icon(
                                onPressed: () {
                                  controller.verifyAndResolveAlert(alert.id);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Alert verified & resolved'),
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                },
                                icon: const Icon(
                                  Icons.verified_user_outlined,
                                  size: 19,
                                ),
                                label: const Text('Verify & Resolve'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: VanetColors.successGreen,
                                  side: const BorderSide(
                                    color: VanetColors.successGreen,
                                  ),
                                  minimumSize: const Size(double.infinity, 46),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  textStyle: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                            ],
                            ElevatedButton(
                              onPressed: () {
                                controller.closeVehicleInspector();
                                onSelectTab(0);
                                Navigator.of(context).pop();
                              },
                              child: const Text('View on map'),
                            ),
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              onPressed: () =>
                                  _deleteAlertAndClose(context, alert.id),
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 19,
                              ),
                              label: const Text('Delete Alert'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: VanetColors.alertRed,
                                side: const BorderSide(
                                  color: VanetColors.alertRed,
                                ),
                                minimumSize: const Size(double.infinity, 46),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                textStyle: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          bottomNavigationBar: BottomNavigationBar(
            currentIndex: 2,
            onTap: (index) {
              onSelectTab(index);
              Navigator.of(context).pop();
            },
            backgroundColor: Colors.white,
            selectedItemColor: VanetColors.primaryBlue,
            unselectedItemColor: VanetColors.textMuted,
            type: BottomNavigationBarType.fixed,
            items: const [
              BottomNavigationBarItem(
                icon: Icon(Icons.map_outlined),
                activeIcon: Icon(Icons.map_rounded),
                label: 'Map',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.analytics_outlined),
                activeIcon: Icon(Icons.analytics_rounded),
                label: 'Analyze',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.notifications_none_rounded),
                activeIcon: Icon(Icons.notifications_rounded),
                label: 'Alerts',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.settings_outlined),
                activeIcon: Icon(Icons.settings_rounded),
                label: 'Settings',
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDetailRow({
    required IconData icon,
    required Color iconColor,
    required String text,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Icon(icon, size: 20, color: iconColor),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 14.5,
                color: VanetColors.textDark,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
