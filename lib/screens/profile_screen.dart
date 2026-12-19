import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/vanet_data.dart';
import '../state/vanet_controller.dart';
import '../theme/vanet_theme.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.controller});

  final VanetController controller;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _revealKey = false;

  Future<void> _confirmAndLogout(BuildContext context, VanetController c) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log Out'),
        content: Text(
          'Sign out of ${c.userEmail.isEmpty ? "your account" : c.userEmail} and pause live location sharing?',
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
            child: const Text('Log Out'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await c.signOut();
    }
  }

  void _copySessionKey(BuildContext context, VanetController c) {
    final keyText = c.fullSessionKey.isNotEmpty
        ? c.fullSessionKey
        : c.sessionKeyPreview;
    Clipboard.setData(ClipboardData(text: keyText));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('SHA-256 session key copied'),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        final v = c.selectedVehicle;
        final isHighThreat = c.threatLevel == ThreatLevel.high;
        final trustPct = (c.trustScore * 100).toStringAsFixed(1);

        return Scaffold(
          backgroundColor: const Color(0xFFF1F5FA),
          body: Column(
            children: [
              // Rich Blue Gradient Header matching reference
              _buildGradientHeader(context, c),

              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 20),
                  children: [
                    // Driver & Vehicle Card
                    _buildCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: const Color(0xFFE8F0FE),
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: const Icon(
                              Icons.directions_car_filled_rounded,
                              color: Color(0xFF0E3A75),
                              size: 25,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${c.userName.isEmpty ? "Driver" : c.userName} • ${v.isSelf ? "Your Vehicle" : v.name}',
                                  style: const TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                    color: VanetColors.textDark,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${c.userEmail}  •  ${c.currentAreaLabel}',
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
                    ),

                    const SizedBox(height: 10),

                    // Soft Green Firebase Cloud Sync Strip
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: c.firebaseReady
                              ? const [Color(0xFFD9F7E4), Color(0xFFECFDF3)]
                              : const [Color(0xFFEAF2FD), Color(0xFFF3F7FE)],
                        ),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: c.firebaseReady
                              ? const Color(0xFFA7F3D0)
                              : const Color(0xFFBFDBFE),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: c.firebaseReady
                                  ? VanetColors.successGreen
                                  : VanetColors.navyBar,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              c.firebaseReady ? Icons.check : Icons.cloud_off,
                              color: Colors.white,
                              size: 14,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              c.firebaseReady
                                  ? 'Firebase Cloud Sync: active (Auth + Realtime Database)'
                                  : 'Firebase offline — check internet or Firebase config.',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF0F3D24),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),

                    // VANET Security Status Card (horizontal strip on wide screens, responsive wrap on narrow)
                    _buildCard(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.verified_user_rounded,
                                color: Color(0xFF1252B3),
                                size: 22,
                              ),
                              const SizedBox(width: 8),
                              const Expanded(
                                child: Text(
                                  'VANET Security Status',
                                  style: TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                    color: VanetColors.textDark,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFDCFCE7),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Text(
                                  '$trustPct%',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF15803D),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          // Gradient progress bar
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final fillWidth =
                                  constraints.maxWidth * c.trustScore.clamp(0.0, 1.0);
                              return Container(
                                height: 7,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE5EAF2),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                alignment: Alignment.centerLeft,
                                child: Container(
                                  width: fillWidth,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [
                                        Color(0xFF16A34A),
                                        Color(0xFF22C55E),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 14),
                          _buildSecurityMetricsGrid(
                            context,
                            c,
                            trustPct: trustPct,
                            isHighThreat: isHighThreat,
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Toggles Card with colored rounded icons
                    _buildCard(
                      padding: EdgeInsets.zero,
                      child: Material(
                        color: Colors.transparent,
                        child: Column(
                          children: [
                            _buildIconSwitchTile(
                              icon: Icons.location_on_rounded,
                              iconBg: const Color(0xFFEDE9FE),
                              iconColor: const Color(0xFF6D28D9),
                              title: 'Two-Way GPS Location Sharing',
                              subtitle:
                                  'Share your real GPS with accepted connections',
                              value: c.locationSharingEnabled,
                              onChanged: (_) => c.toggleLocationSharing(),
                            ),
                            const Divider(height: 1, color: VanetColors.border),
                            _buildIconSwitchTile(
                              icon: Icons.add_road_rounded,
                              iconBg: const Color(0xFFFFEDD5),
                              iconColor: const Color(0xFFEA580C),
                              title: 'Road Corridor Overlay',
                              subtitle: 'Show local street routes',
                              value: c.trafficLayerEnabled,
                              onChanged: (_) => c.toggleTrafficLayer(),
                            ),
                            const Divider(height: 1, color: VanetColors.border),
                            _buildIconSwitchTile(
                              icon: Icons.map_rounded,
                              iconBg: const Color(0xFFDCFCE7),
                              iconColor: const Color(0xFF16A34A),
                              title: 'Satellite Map View',
                              subtitle: 'Aerial satellite imagery vs street map',
                              value: c.satelliteView,
                              onChanged: (_) => c.toggleMapStyle(),
                            ),
                            const Divider(height: 1, color: VanetColors.border),
                            _buildIconSwitchTile(
                              icon: Icons.gps_fixed_rounded,
                              iconBg: const Color(0xFFDBEAFE),
                              iconColor: const Color(0xFF2563EB),
                              title: 'Follow Selected Vehicle',
                              subtitle: 'Auto-track selected car on map',
                              value: c.followSelectedVehicle,
                              onChanged: (_) => c.toggleFollowVehicle(),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Action Buttons Row (Rotate Keys + Log Out)
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () {
                              c.runSecurityCheck();
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Session keys rotated & verified',
                                  ),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            },
                            icon: const Icon(
                              Icons.verified_user_rounded,
                              size: 18,
                            ),
                            label: const Text('Rotate Session Keys'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _confirmAndLogout(context, c),
                            icon: const Icon(Icons.logout_rounded, size: 18),
                            label: const Text('Log Out'),
                            style: OutlinedButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: VanetColors.alertRed,
                              side: const BorderSide(
                                color: VanetColors.alertRed,
                              ),
                              minimumSize: const Size(0, 48),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              textStyle: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    // Deep Navy Live V2V Security Log Card
                    Container(
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color(0xFF0A2454),
                            Color(0xFF10377C),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF0A2454).withValues(alpha: 0.2),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      padding: const EdgeInsets.all(15),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.sensors_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              const Expanded(
                                child: Text(
                                  'Live V2V Security Log',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: const BoxDecoration(
                                        color: Color(0xFF22C55E),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    const Text(
                                      'Live',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          if (c.logs.isEmpty)
                            const Text(
                              'Waiting for live V2V events...',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                                color: Color(0xFF93C5FD),
                              ),
                            )
                          else
                            ...c.logs.take(6).toList().asMap().entries.map((e) {
                              final isFirst = e.key == 0;
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 3),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 6,
                                      height: 6,
                                      margin: const EdgeInsets.only(
                                        top: 5,
                                        right: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isFirst
                                            ? const Color(0xFF4ADE80)
                                            : const Color(0xFF60A5FA),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        e.value,
                                        style: TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 11.8,
                                          color: isFirst
                                              ? const Color(0xFF4ADE80)
                                              : const Color(0xFFBFDBFE),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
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

  Widget _buildGradientHeader(BuildContext context, VanetController c) {
    final topPad = MediaQuery.of(context).padding.top;
    return Container(
      padding: EdgeInsets.fromLTRB(16, topPad + 10, 12, 12),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF0A3984),
            Color(0xFF1456C6),
            Color(0xFF1C6AE6),
          ],
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.menu_rounded, color: Colors.white, size: 22),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Settings & Profile',
              style: TextStyle(
                color: Colors.white,
                fontSize: 19,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          TextButton.icon(
            onPressed: () => _confirmAndLogout(context, c),
            icon: const Icon(
              Icons.logout_rounded,
              color: Colors.white,
              size: 18,
            ),
            label: const Text(
              'Log Out',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCard({
    required Widget child,
    required EdgeInsetsGeometry padding,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE3EAF4)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      padding: padding,
      child: child,
    );
  }

  Widget _buildSecurityMetricsGrid(
    BuildContext context,
    VanetController c, {
    required String trustPct,
    required bool isHighThreat,
  }) {
    final items = [
      _MetricTile(
        icon: Icons.emoji_events_rounded,
        iconColor: const Color(0xFFF59E0B),
        label: 'Trust Score',
        value: '$trustPct%',
        valueColor: VanetColors.textDark,
      ),
      _MetricTile(
        icon: Icons.signal_cellular_alt_rounded,
        iconColor: const Color(0xFF2563EB),
        label: 'Threat Level',
        value: isHighThreat ? 'High' : 'Low',
        valueColor:
            isHighThreat ? VanetColors.alertRed : VanetColors.successGreen,
      ),
      _MetricTile(
        icon: Icons.verified_user_rounded,
        iconColor: const Color(0xFF16A34A),
        label: 'Auth Method',
        value: c.authMethod == AuthMethod.postQuantum
            ? 'Post-Quantum'
            : 'Lightweight',
        valueColor: VanetColors.successGreen,
      ),
      _MetricTile(
        icon: Icons.sync_rounded,
        iconColor: const Color(0xFF2563EB),
        label: 'V2V Messages Sent',
        value: '${c.activeMessages}',
        valueColor: VanetColors.textDark,
      ),
      _MetricTile(
        icon: Icons.vpn_key_rounded,
        iconColor: const Color(0xFF2563EB),
        label: 'Session Key (SHA-256)',
        value: _revealKey
            ? '${c.fullSessionKey.substring(0, 10)}..'
            : c.sessionKeyPreview,
        valueColor: VanetColors.textDark,
        isMonospace: true,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              onTap: () => setState(() => _revealKey = !_revealKey),
              child: Icon(
                _revealKey ? Icons.visibility_off : Icons.visibility,
                size: 14,
                color: VanetColors.primaryBlue,
              ),
            ),
            const SizedBox(width: 4),
            GestureDetector(
              onTap: () => _copySessionKey(context, c),
              child: const Icon(
                Icons.copy_rounded,
                size: 14,
                color: VanetColors.primaryBlue,
              ),
            ),
          ],
        ),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 680) {
          // Wide horizontal 5-column layout matching desktop/landscape reference
          return IntrinsicHeight(
            child: Row(
              children: [
                for (int i = 0; i < items.length; i++) ...[
                  Expanded(child: items[i]),
                  if (i < items.length - 1)
                    const VerticalDivider(
                      width: 16,
                      thickness: 1,
                      color: Color(0xFFEDF1F7),
                    ),
                ],
              ],
            ),
          );
        }

        // Responsive 2-column wrap on phones so nothing clips or overflows
        final itemWidth = (constraints.maxWidth - 12) / 2;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: items
              .map(
                (item) => Container(
                  width: itemWidth,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE9EEF5)),
                  ),
                  child: item,
                ),
              )
              .toList(),
        );
      },
    );
  }

  Widget _buildIconSwitchTile({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: VanetColors.textDark,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: VanetColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            activeThumbColor: Colors.white,
            activeTrackColor: const Color(0xFF2563EB),
            inactiveThumbColor: Colors.white,
            inactiveTrackColor: const Color(0xFFD1D5DB),
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.valueColor,
    this.isMonospace = false,
    this.trailing,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final Color valueColor;
  final bool isMonospace;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: iconColor, size: 22),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: VanetColors.textMuted,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  Flexible(
                    child: Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: isMonospace ? 'monospace' : null,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: valueColor,
                      ),
                    ),
                  ),
                  if (trailing != null) ...[
                    const SizedBox(width: 4),
                    trailing!,
                  ],
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
