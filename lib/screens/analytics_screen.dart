import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/traffic_models.dart';
import '../services/gps_dataset_service.dart';
import '../state/vanet_controller.dart';
import '../theme/vanet_theme.dart';
import '../widgets/traffic_charts.dart';
import 'connections_screen.dart';

enum _AnalyzeTab { analytics, datasets, peers }

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({
    super.key,
    required this.controller,
    required this.onOpenMap,
    required this.onOpenAlerts,
  });

  final VanetController controller;
  final VoidCallback onOpenMap;
  final VoidCallback onOpenAlerts;

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  _AnalyzeTab _tab = _AnalyzeTab.analytics;

  Future<void> _showImportDialog(BuildContext context) async {
    final textCtrl = TextEditingController();
    String? feedback;
    bool isError = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.upload_file_rounded, color: VanetColors.primaryBlue),
              SizedBox(width: 8),
              Text('Import GPS Trajectory Data'),
            ],
          ),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Paste CSV or JSON rows containing latitude, longitude, speed (km/h), and timestamps.',
                    style: TextStyle(fontSize: 12.5, color: VanetColors.textMuted),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () {
                        textCtrl.text = GpsDatasetService.sampleCsvTemplate;
                        setDialogState(() {
                          feedback = 'Sample CSV template loaded. Tap Import & Analyze.';
                          isError = false;
                        });
                      },
                      icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                      label: const Text('Load Sample CSV Template'),
                    ),
                  ),
                  TextField(
                    controller: textCtrl,
                    maxLines: 8,
                    style: const TextStyle(fontSize: 11.5, fontFamily: 'monospace'),
                    decoration: const InputDecoration(
                      hintText: 'vehicle_id,latitude,longitude,speed_kmh,timestamp,road_name\n...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (feedback != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      feedback!,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isError
                            ? VanetColors.alertRed
                            : VanetColors.successGreen,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Close'),
            ),
            ElevatedButton.icon(
              onPressed: () {
                final res = widget.controller
                    .importCustomTrajectoryData(textCtrl.text);
                if (res.success) {
                  Navigator.of(ctx).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(res.message),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                } else {
                  setDialogState(() {
                    feedback = res.message;
                    isError = true;
                  });
                }
              },
              icon: const Icon(Icons.analytics_rounded, size: 18),
              label: const Text('Import & Analyze'),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(150, 42),
              ),
            ),
          ],
        ),
      ),
    );
    textCtrl.dispose();
  }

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
                Icon(Icons.analytics_rounded, size: 22),
                SizedBox(width: 10),
                Text('Traffic Analysis & Data'),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Run AI Clustering',
                onPressed: () {
                  c.runTrafficClustering(generateAlerts: true);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'DBSCAN completed: ${c.congestionZones.length} zone(s) identified',
                      ),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                },
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          body: Column(
            children: [
              // Sub-tab selector
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                child: Row(
                  children: [
                    _buildSegmentChip(
                      label: 'AI Analytics',
                      icon: Icons.hub_rounded,
                      selected: _tab == _AnalyzeTab.analytics,
                      onTap: () => setState(() => _tab = _AnalyzeTab.analytics),
                    ),
                    const SizedBox(width: 8),
                    _buildSegmentChip(
                      label: 'Datasets',
                      icon: Icons.dataset_rounded,
                      selected: _tab == _AnalyzeTab.datasets,
                      onTap: () => setState(() => _tab = _AnalyzeTab.datasets),
                    ),
                    const SizedBox(width: 8),
                    _buildSegmentChip(
                      label: pendingPeers > 0 ? 'Peer GPS ($pendingPeers)' : 'Peer GPS',
                      icon: Icons.people_rounded,
                      selected: _tab == _AnalyzeTab.peers,
                      onTap: () => setState(() => _tab = _AnalyzeTab.peers),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: switch (_tab) {
                  _AnalyzeTab.analytics => _buildAnalyticsBody(context, c),
                  _AnalyzeTab.datasets => _buildDatasetsBody(context, c),
                  _AnalyzeTab.peers => ConnectionsScreen(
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

  Widget _buildSegmentChip({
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

  Widget _buildAnalyticsBody(BuildContext context, VanetController c) {
    final s = c.trafficSummary;
    final zones = c.congestionZones;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // Camera-Free Header Banner
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0E3A75), Color(0xFF1363DF)],
            ),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.radar_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.activeDatasetLabel == 'No dataset loaded'
                          ? 'No GPS Dataset Loaded'
                          : 'Active: ${c.activeDatasetLabel} (${s.totalPoints} pts)',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Camera-free monitoring • DBSCAN spatial clustering + AI scoring',
                      style: TextStyle(
                        color: Color(0xFFDBEAFE),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              if (s.totalPoints == 0)
                FilledButton(
                  onPressed: () => c.loadPresetDataset('local_probe'),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: VanetColors.navyBar,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: const Text('Load Data'),
                ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // KPI Grid (2x2)
        Row(
          children: [
            Expanded(
              child: _kpiCard(
                label: 'Avg Vehicle Speed',
                value: s.totalPoints == 0
                    ? '--'
                    : '${s.avgNetworkSpeedKmh.toStringAsFixed(1)} km/h',
                sub: '${s.freeFlowPercent.toStringAsFixed(0)}% free-flow',
                icon: Icons.speed_rounded,
                color: s.totalPoints == 0
                    ? VanetColors.textMuted
                    : TrafficSeverityX.fromSpeed(s.avgNetworkSpeedKmh).color,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _kpiCard(
                label: 'Traffic Density',
                value: s.totalPoints == 0
                    ? '--'
                    : '${s.densityPerKm2.toStringAsFixed(0)} veh/km²',
                sub: '${s.uniqueVehicles} unique vehicles',
                icon: Icons.grain_rounded,
                color: VanetColors.primaryBlue,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _kpiCard(
                label: 'Congestion Zones',
                value: '${zones.length}',
                sub: '${s.severeCount} severe • ${s.heavyCount} heavy',
                icon: Icons.warning_amber_rounded,
                color: s.severeCount > 0
                    ? VanetColors.alertRed
                    : (s.heavyCount > 0
                        ? VanetColors.warningOrange
                        : VanetColors.successGreen),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _kpiCard(
                label: 'AI Congestion Index',
                value: s.totalPoints == 0
                    ? '--'
                    : '${(s.overallCongestionIndex * 100).toStringAsFixed(0)}%',
                sub: s.overallSeverity.label,
                icon: Icons.psychology_rounded,
                color: s.overallSeverity.color,
              ),
            ),
          ],
        ),

        const SizedBox(height: 14),

        // DBSCAN Parameters Tuning Card
        _sectionCard(
          title: 'DBSCAN Clustering Controls',
          subtitle:
              '${c.slowPointsEvaluated} slow points evaluated • ${c.dbscanNoisePoints} noise points filtered',
          child: Column(
            children: [
              _sliderRow(
                label: 'Cluster Radius (ε)',
                valueLabel: '${c.dbscanEpsilonMeters.round()} m',
                value: c.dbscanEpsilonMeters,
                min: 50,
                max: 350,
                divisions: 15,
                onChanged: (v) =>
                    c.updateClusteringParams(epsilonMeters: v),
              ),
              _sliderRow(
                label: 'Min Points (minPts)',
                valueLabel: '${c.dbscanMinPoints}',
                value: c.dbscanMinPoints.toDouble(),
                min: 2,
                max: 12,
                divisions: 10,
                onChanged: (v) =>
                    c.updateClusteringParams(minPoints: v.round()),
              ),
              _sliderRow(
                label: 'Slow Speed Threshold',
                valueLabel: '${c.slowSpeedThresholdKmh.round()} km/h',
                value: c.slowSpeedThresholdKmh,
                min: 10,
                max: 42,
                divisions: 16,
                onChanged: (v) =>
                    c.updateClusteringParams(slowSpeedThresholdKmh: v),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // Speed Distribution Bar Chart
        _sectionCard(
          title: 'Vehicle Speed Distribution',
          subtitle: 'Trajectory points grouped by instantaneous speed',
          child: SpeedDistributionChart(buckets: s.speedBuckets),
        ),

        const SizedBox(height: 14),

        // Congestion Trend Curve
        _sectionCard(
          title: 'Traffic Trend Over Time',
          subtitle: 'Average speed vs AI congestion index across dataset window',
          child: TrafficTrendChart(points: s.trendSeries),
        ),

        const SizedBox(height: 14),

        // Detected Congestion Zones
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Detected Congestion Zones',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: VanetColors.textDark,
              ),
            ),
            if (zones.isNotEmpty)
              TextButton.icon(
                onPressed: widget.onOpenMap,
                icon: const Icon(Icons.map_outlined, size: 17),
                label: const Text('View on Map'),
              ),
          ],
        ),
        const SizedBox(height: 6),
        if (zones.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: VanetColors.border),
            ),
            child: const Text(
              'No slow-moving density clusters detected with the current thresholds. Load a public GPS dataset or adjust ε radius / speed threshold.',
              style: TextStyle(fontSize: 13, color: VanetColors.textMuted),
            ),
          )
        else
          ...zones.map((z) => _buildZoneCard(c, z)),
      ],
    );
  }

  Widget _buildZoneCard(VanetController c, CongestionZone z) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: z.severity.color.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: z.severity.softColor,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  z.severity.label.toUpperCase(),
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: z.severity.color,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  z.roadName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: VanetColors.textDark,
                  ),
                ),
              ),
              Text(
                '${(z.confidence * 100).round()}% AI',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: VanetColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _miniMetric(Icons.speed_rounded,
                  '${z.avgSpeedKmh.toStringAsFixed(1)} km/h'),
              _miniMetric(Icons.directions_car_rounded,
                  '${z.vehicleCount} vehicles'),
              _miniMetric(Icons.grain_rounded,
                  '${z.densityPerKm2.toStringAsFixed(0)} veh/km²'),
              _miniMetric(Icons.timer_outlined,
                  '+${z.estimatedDelayMin.toStringAsFixed(0)} min delay'),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: z.congestionIndex,
              minHeight: 7,
              backgroundColor: const Color(0xFFE2E8F0),
              valueColor: AlwaysStoppedAnimation<Color>(z.severity.color),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  z.recommendation,
                  style: const TextStyle(
                    fontSize: 12,
                    color: VanetColors.textMuted,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () {
                  c.selectZone(z.id);
                  widget.onOpenMap();
                },
                child: const Text('Focus'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDatasetsBody(BuildContext context, VanetController c) {
    final lastPt = c.latestMobilePoint;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // Live Consent-Based Mobile GPS Collector
        _sectionCard(
          title: 'Mobile GPS Trajectory Collector',
          subtitle: c.gpsConsentEnabled
              ? 'Consent granted • Recording lat, lng, speed & timestamp'
              : 'Paused • Enable consent in Settings or below',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _miniMetric(
                      Icons.phone_android_rounded,
                      '${c.mobileRecordedCount} mobile pts',
                    ),
                  ),
                  Expanded(
                    child: _miniMetric(
                      Icons.people_outline_rounded,
                      '${c.peerRecordedCount} peer pts',
                    ),
                  ),
                ],
              ),
              if (lastPt != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Last fix: ${lastPt.latitude.toStringAsFixed(5)}, ${lastPt.longitude.toStringAsFixed(5)} • ${lastPt.speedKmh.toStringAsFixed(1)} km/h',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: VanetColors.textDark,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: c.gpsConsentEnabled
                          ? () {
                              c.recordCurrentGpsSample();
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Captured GPS trajectory sample (lat, lng, speed, timestamp)',
                                  ),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
                          : null,
                      icon: const Icon(Icons.add_location_alt_rounded, size: 18),
                      label: const Text('Capture Sample'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: c.mobileRecordedCount > 0
                        ? c.clearMobileRecordedPoints
                        : null,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(76, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text('Clear'),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // Public GPS Dataset Presets
        const Text(
          'Public GPS Trajectory Datasets',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: VanetColors.textDark,
          ),
        ),
        const SizedBox(height: 8),
        ...c.datasetPresets.map((preset) {
          final isActive = c.activeDatasetId == preset.id;
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isActive ? VanetColors.highlightCardBg : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isActive ? VanetColors.primaryBlue : VanetColors.border,
                width: isActive ? 1.5 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                        preset.icon,
                        color: VanetColors.primaryBlue,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            preset.name,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: VanetColors.textDark,
                            ),
                          ),
                          Text(
                            '${preset.regionLabel} • ~${preset.approxVehicles} vehicles • ~${preset.approxPoints} pts',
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
                const SizedBox(height: 8),
                Text(
                  preset.description,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: VanetColors.textMuted,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          c.loadPresetDataset(preset.id, generateAlerts: true);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Loaded ${preset.shortTag}: ${c.congestionZones.length} congestion zone(s) detected',
                              ),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                          setState(() => _tab = _AnalyzeTab.analytics);
                        },
                        icon: Icon(
                          isActive
                              ? Icons.check_circle_rounded
                              : Icons.play_arrow_rounded,
                          size: 18,
                        ),
                        label: Text(
                          isActive ? 'Re-Analyze Dataset' : 'Load & Analyze',
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: isActive
                              ? VanetColors.successGreen
                              : VanetColors.primaryBlue,
                          minimumSize: const Size(0, 40),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: () {
                        c.loadPresetDataset(preset.id, generateAlerts: true);
                        widget.onOpenMap();
                      },
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(74, 40),
                      ),
                      child: const Text('Map'),
                    ),
                  ],
                ),
              ],
            ),
          );
        }),

        const SizedBox(height: 6),

        // Import & Export Card
        _sectionCard(
          title: 'Import / Export Trajectory Data',
          subtitle: 'Bring your own CSV/JSON GPS dataset or export results',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ElevatedButton.icon(
                onPressed: () => _showImportDialog(context),
                icon: const Icon(Icons.upload_file_rounded, size: 18),
                label: const Text('Import Custom CSV / JSON'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: c.allTrajectoryPoints.isNotEmpty
                          ? () {
                              Clipboard.setData(
                                ClipboardData(text: c.exportTrajectoryCsv()),
                              );
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Trajectory CSV copied to clipboard'),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
                          : null,
                      icon: const Icon(Icons.copy_rounded, size: 16),
                      label: const Text('Copy CSV'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: c.congestionZones.isNotEmpty
                          ? () {
                              Clipboard.setData(
                                ClipboardData(text: c.exportZonesJson()),
                              );
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Congestion Zones JSON copied'),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
                          : null,
                      icon: const Icon(Icons.data_object_rounded, size: 16),
                      label: const Text('Copy Zones JSON'),
                    ),
                  ),
                ],
              ),
              if (c.datasetPointCount > 0) ...[
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: c.clearLoadedDataset,
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: VanetColors.alertRed,
                    size: 18,
                  ),
                  label: const Text(
                    'Clear Loaded Dataset',
                    style: TextStyle(color: VanetColors.alertRed),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _kpiCard({
    required String label,
    required String value,
    required String sub,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: VanetColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: VanetColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            sub,
            style: const TextStyle(
              fontSize: 11,
              color: VanetColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionCard({
    required String title,
    required String subtitle,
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
          Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: VanetColors.textDark,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: const TextStyle(
              fontSize: 12,
              color: VanetColors.textMuted,
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _sliderRow({
    required String label,
    required String valueLabel,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required ValueChanged<double> onChanged,
  }) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: VanetColors.textDark,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: VanetColors.softBlueBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                valueLabel,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: VanetColors.primaryBlue,
                ),
              ),
            ),
          ],
        ),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          onChanged: onChanged,
        ),
      ],
    );
  }

  Widget _miniMetric(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: VanetColors.navyBar),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: VanetColors.textDark,
            ),
          ),
        ],
      ),
    );
  }
}
