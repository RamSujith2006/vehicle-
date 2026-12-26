import 'package:flutter/material.dart';
import '../state/vanet_controller.dart';
import '../theme/vanet_theme.dart';
import '../widgets/satellite_map_view.dart';
import 'alert_details_screen.dart';

enum _AlertFilter { all, warnings, resolved }

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    required this.controller,
    required this.onSelectTab,
  });

  final VanetController controller;
  final ValueChanged<int> onSelectTab;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  _AlertFilter _filter = _AlertFilter.all;

  Future<void> _deleteAlert(BuildContext context, String alertId) async {
    await widget.controller.deleteAlert(alertId);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Alert deleted'),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _confirmClearAll(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear All Alerts'),
        content: const Text(
          'Delete all traffic alerts from your list?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: VanetColors.alertRed,
              minimumSize: const Size(100, 40),
            ),
            child: const Text('Clear All'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await widget.controller.clearAllAlerts();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('All alerts cleared'),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  void _openAlert(BuildContext context, int index) {
    widget.controller.selectAlert(index);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AlertDetailsScreen(
          controller: widget.controller,
          onSelectTab: widget.onSelectTab,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final allAlerts = widget.controller.alerts;
        final filteredIndices = <int>[];
        for (int i = 0; i < allAlerts.length; i++) {
          final sev = allAlerts[i].severity;
          if (_filter == _AlertFilter.all ||
              (_filter == _AlertFilter.warnings &&
                  sev != VanetAlertSeverity.resolved) ||
              (_filter == _AlertFilter.resolved &&
                  sev == VanetAlertSeverity.resolved)) {
            filteredIndices.add(i);
          }
        }

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 16,
            title: const Row(
              children: [
                Icon(Icons.notifications_none_rounded, size: 22),
                SizedBox(width: 10),
                Text('Notifications'),
              ],
            ),
            actions: [
              if (widget.controller.unreadAlertCount > 0)
                TextButton(
                  onPressed: widget.controller.markAllAlertsRead,
                  child: const Text(
                    'Mark read',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              if (allAlerts.isNotEmpty)
                TextButton.icon(
                  onPressed: () => _confirmClearAll(context),
                  icon: const Icon(
                    Icons.delete_sweep_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                  label: const Text(
                    'Clear all',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          body: Column(
            children: [
              Container(
                color: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    _filterChip('All', _AlertFilter.all),
                    const SizedBox(width: 8),
                    _filterChip('Warnings', _AlertFilter.warnings),
                    const SizedBox(width: 8),
                    _filterChip('Resolved', _AlertFilter.resolved),
                  ],
                ),
              ),
              Container(
                width: double.infinity,
                color: widget.controller.notificationPermission == 'granted'
                    ? const Color(0xFFECFDF5)
                    : const Color(0xFFEFF6FF),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Icon(
                      widget.controller.notificationPermission == 'granted'
                          ? Icons.notifications_active_rounded
                          : Icons.notifications_paused_rounded,
                      size: 18,
                      color: widget.controller.notificationPermission == 'granted'
                          ? VanetColors.successGreen
                          : VanetColors.primaryBlue,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        widget.controller.notificationPermission == 'granted'
                            ? 'Background alerts active • Runs even when minimized (${widget.controller.backgroundCycleCount} syncs)'
                            : 'Enable background alerts to get traffic warnings when minimized',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: VanetColors.textDark,
                        ),
                      ),
                    ),
                    if (widget.controller.notificationPermission != 'granted')
                      TextButton(
                        onPressed: () async {
                          final perm = await widget.controller
                              .requestBackgroundNotificationPermission();
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                perm == 'granted'
                                    ? 'Background alerts enabled!'
                                    : 'Notification permission: $perm',
                              ),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        },
                        child: const Text('Enable'),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: filteredIndices.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: const [
                              Icon(
                                Icons.notifications_off_outlined,
                                size: 46,
                                color: VanetColors.textMuted,
                              ),
                              SizedBox(height: 12),
                              Text(
                                'No real-time alerts yet',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: VanetColors.textDark,
                                ),
                              ),
                              SizedBox(height: 6),
                              Text(
                                'Alerts appear automatically when a connected Gmail driver replies YES to "Traffic or not?".',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  color: VanetColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(14),
                        itemCount: filteredIndices.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, pos) {
                          final index = filteredIndices[pos];
                          final alert = allAlerts[index];
                          final isResolved =
                              alert.severity == VanetAlertSeverity.resolved;
                          final isHighlighted = alert.showMapPreview;

                          return Material(
                            color: isHighlighted
                                ? VanetColors.highlightCardBg
                                : Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              onTap: () => _openAlert(context, index),
                              borderRadius: BorderRadius.circular(14),
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: isHighlighted
                                        ? const Color(0xFFBFDBFE)
                                        : VanetColors.border,
                                  ),
                                ),
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        _SeverityIcon(
                                          isResolved: isResolved,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      alert.title,
                                                      style: const TextStyle(
                                                        fontSize: 16,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: VanetColors
                                                            .textDark,
                                                      ),
                                                    ),
                                                  ),
                                                  if (!alert.isRead)
                                                    Container(
                                                      width: 8,
                                                      height: 8,
                                                      margin:
                                                          const EdgeInsets.only(
                                                        left: 6,
                                                      ),
                                                      decoration:
                                                          const BoxDecoration(
                                                        color: VanetColors
                                                            .primaryBlue,
                                                        shape: BoxShape.circle,
                                                      ),
                                                    ),
                                                ],
                                              ),
                                              const SizedBox(height: 5),
                                              Row(
                                                children: [
                                                  const Icon(
                                                    Icons.location_on_outlined,
                                                    size: 15,
                                                    color:
                                                        VanetColors.textMuted,
                                                  ),
                                                  const SizedBox(width: 5),
                                                  Expanded(
                                                    child: Text(
                                                      alert.location,
                                                      style: const TextStyle(
                                                        fontSize: 13.5,
                                                        color: VanetColors
                                                            .textMuted,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 3),
                                              Row(
                                                children: [
                                                  const Icon(
                                                    Icons.access_time_rounded,
                                                    size: 14,
                                                    color:
                                                        VanetColors.textMuted,
                                                  ),
                                                  const SizedBox(width: 5),
                                                  Text(
                                                    alert.relativeTime,
                                                    style: const TextStyle(
                                                      fontSize: 13,
                                                      color:
                                                          VanetColors.textMuted,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          onPressed: () =>
                                              _deleteAlert(context, alert.id),
                                          icon: const Icon(
                                            Icons.delete_outline_rounded,
                                            color: VanetColors.alertRed,
                                            size: 20,
                                          ),
                                          tooltip: 'Delete alert',
                                          visualDensity: VisualDensity.compact,
                                        ),
                                        const Icon(
                                          Icons.chevron_right_rounded,
                                          color: VanetColors.textMuted,
                                        ),
                                      ],
                                    ),
                                    if (alert.showMapPreview) ...[
                                      const SizedBox(height: 12),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(10),
                                        child: SizedBox(
                                          height: 125,
                                          child: SatelliteMapView(
                                            center: alert.pinLatLng,
                                            primaryRoute:
                                                widget.controller.primaryRoute,
                                            secondaryRoute: widget
                                                .controller.secondaryRoute,
                                            vehicles:
                                                widget.controller.vehicles,
                                            alertPin: alert.pinLatLng,
                                            isSatellite: widget
                                                .controller.satelliteView,
                                            zoom: 17.2,
                                            showVehicles: true,
                                            showV2VLinks: false,
                                            showMapControls: false,
                                            interactive: false,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _filterChip(String label, _AlertFilter value) {
    final selected = _filter == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _filter = value),
      selectedColor: VanetColors.softBlueBg,
      labelStyle: TextStyle(
        color: selected ? VanetColors.primaryBlue : VanetColors.textMuted,
        fontWeight: FontWeight.w600,
        fontSize: 12.5,
      ),
    );
  }
}

class _SeverityIcon extends StatelessWidget {
  const _SeverityIcon({required this.isResolved});

  final bool isResolved;

  @override
  Widget build(BuildContext context) {
    if (isResolved) {
      return Container(
        width: 30,
        height: 30,
        decoration: const BoxDecoration(
          color: VanetColors.successGreen,
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.check, color: Colors.white, size: 18),
      );
    }

    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: VanetColors.warningOrange.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Icon(
        Icons.warning_rounded,
        color: VanetColors.warningOrange,
        size: 20,
      ),
    );
  }
}
