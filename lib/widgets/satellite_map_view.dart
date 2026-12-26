import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;
import 'package:latlong2/latlong.dart' hide Path;
import '../models/traffic_models.dart';
import '../state/vanet_controller.dart';
import '../theme/vanet_theme.dart';

class SatelliteMapView extends StatefulWidget {
  const SatelliteMapView({
    super.key,
    required this.center,
    required this.vehicles,
    this.alertPin,
    this.primaryRoute = const [],
    this.secondaryRoute = const [],
    this.userGpsLocation,
    this.congestionZones = const [],
    this.trajectoryPoints = const [],
    this.selectedZoneId,
    this.showCongestionZones = true,
    this.showTrajectoryPoints = true,
    this.showTrajectoryTrails = true,
    this.isSatellite = true,
    this.useGoogleMaps = false,
    this.trafficEnabled = true,
    this.zoom = 15.6,
    this.selectedVehicleIndex = 0,
    this.followSelected = false,
    this.showVehicles = true,
    this.showReportedCallout = false,
    this.showMapControls = true,
    this.showV2VLinks = true,
    this.interactive = true,
    this.controlsBottomOffset = 18.0,
    this.onVehicleTap,
    this.onZoneTap,
    this.onAlertTap,
    this.onToggleLayer,
    this.onLocatePressed,
  });

  final LatLng center;
  final List<RealVehicleNode> vehicles;
  final LatLng? alertPin;
  final List<LatLng> primaryRoute;
  final List<LatLng> secondaryRoute;
  final LatLng? userGpsLocation;
  final List<CongestionZone> congestionZones;
  final List<GpsTrajectoryPoint> trajectoryPoints;
  final String? selectedZoneId;
  final bool showCongestionZones;
  final bool showTrajectoryPoints;
  final bool showTrajectoryTrails;
  final bool isSatellite;
  final bool useGoogleMaps;
  final bool trafficEnabled;
  final double zoom;
  final int selectedVehicleIndex;
  final bool followSelected;
  final bool showVehicles;
  final bool showReportedCallout;
  final bool showMapControls;
  final bool showV2VLinks;
  final bool interactive;
  final double controlsBottomOffset;
  final ValueChanged<int>? onVehicleTap;
  final ValueChanged<String>? onZoneTap;
  final VoidCallback? onAlertTap;
  final VoidCallback? onToggleLayer;
  final VoidCallback? onLocatePressed;

  @override
  State<SatelliteMapView> createState() => _SatelliteMapViewState();
}

class _SatelliteMapViewState extends State<SatelliteMapView> {
  final MapController _mapController = MapController();
  gmaps.GoogleMapController? _googleController;
  late final TileProvider _tileProvider = NetworkTileProvider(
    cachingProvider: const DisabledMapCachingProvider(),
    silenceExceptions: true,
  );
  late double _currentZoom;

  @override
  void initState() {
    super.initState();
    _currentZoom = widget.zoom;
  }

  @override
  void didUpdateWidget(covariant SatelliteMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.zoom != widget.zoom) {
      _currentZoom = widget.zoom;
      if (!widget.useGoogleMaps) {
        _mapController.move(_mapController.camera.center, _currentZoom);
      }
    } else if (widget.followSelected &&
        widget.vehicles.isNotEmpty &&
        widget.selectedVehicleIndex < widget.vehicles.length) {
      final target = widget.vehicles[widget.selectedVehicleIndex].position;
      if (widget.useGoogleMaps) {
        _googleController?.animateCamera(
          gmaps.CameraUpdate.newLatLng(
            gmaps.LatLng(target.latitude, target.longitude),
          ),
        );
      } else {
        _mapController.move(target, _currentZoom);
      }
    } else if (oldWidget.center != widget.center) {
      if (widget.useGoogleMaps) {
        _googleController?.animateCamera(
          gmaps.CameraUpdate.newLatLng(
            gmaps.LatLng(widget.center.latitude, widget.center.longitude),
          ),
        );
      } else {
        _mapController.move(widget.center, _currentZoom);
      }
    }
  }

  void _zoomIn() {
    setState(() {
      _currentZoom = (_currentZoom + 0.6).clamp(10.0, 19.0);
    });
    if (widget.useGoogleMaps) {
      _googleController?.animateCamera(gmaps.CameraUpdate.zoomIn());
    } else {
      _mapController.move(_mapController.camera.center, _currentZoom);
    }
  }

  void _zoomOut() {
    setState(() {
      _currentZoom = (_currentZoom - 0.6).clamp(10.0, 19.0);
    });
    if (widget.useGoogleMaps) {
      _googleController?.animateCamera(gmaps.CameraUpdate.zoomOut());
    } else {
      _mapController.move(_mapController.camera.center, _currentZoom);
    }
  }

  void _recenter() {
    widget.onLocatePressed?.call();
    setState(() {
      _currentZoom = widget.zoom;
    });
    final target = widget.followSelected &&
            widget.selectedVehicleIndex < widget.vehicles.length
        ? widget.vehicles[widget.selectedVehicleIndex].position
        : (widget.userGpsLocation ?? widget.center);
    if (widget.useGoogleMaps) {
      _googleController?.animateCamera(
        gmaps.CameraUpdate.newLatLngZoom(
          gmaps.LatLng(target.latitude, target.longitude),
          _currentZoom,
        ),
      );
    } else {
      _mapController.move(target, _currentZoom);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.useGoogleMaps) {
      return _buildGoogleMap();
    }

    final selectedPos = widget.vehicles.isNotEmpty &&
            widget.selectedVehicleIndex < widget.vehicles.length
        ? widget.vehicles[widget.selectedVehicleIndex].position
        : widget.center;

    final trajectoryTrails = widget.showTrajectoryTrails
        ? _buildTrajectoryTrails(widget.trajectoryPoints)
        : const <Polyline>[];

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: widget.center,
            initialZoom: _currentZoom,
            minZoom: 10.0,
            maxZoom: 19.0,
            interactionOptions: InteractionOptions(
              flags: widget.interactive
                  ? InteractiveFlag.all
                  : InteractiveFlag.none,
            ),
          ),
          children: [
            // Base Real Map Layer: Esri World Imagery (Satellite) or CartoDB Voyager (Street)
            TileLayer(
              urlTemplate: widget.isSatellite
                  ? 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}'
                  : 'https://basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.example.vehicle',
              tileProvider: _tileProvider,
              maxZoom: 19,
            ),

            // Road Name & Transportation Overlay on top of Satellite imagery
            if (widget.isSatellite)
              TileLayer(
                urlTemplate:
                    'https://services.arcgisonline.com/ArcGIS/rest/services/Reference/World_Transportation/MapServer/tile/{z}/{y}/{x}',
                userAgentPackageName: 'com.example.vehicle',
                tileProvider: _tileProvider,
                maxZoom: 19,
              ),

            // DBSCAN Congestion Zone Polygons (Convex Hulls)
            if (widget.showCongestionZones && widget.congestionZones.isNotEmpty)
              PolygonLayer(
                polygons: widget.congestionZones.map((zone) {
                  final color = zone.severity.color;
                  final isSelected = zone.id == widget.selectedZoneId;
                  return Polygon(
                    points: zone.hullPoints,
                    color: color.withValues(alpha: isSelected ? 0.34 : 0.22),
                    borderColor:
                        color.withValues(alpha: isSelected ? 0.98 : 0.78),
                    borderStrokeWidth: isSelected ? 3.0 : 1.8,
                  );
                }).toList(),
              ),

            // Outer Congestion Zone Radius Rings (in meters)
            if (widget.showCongestionZones && widget.congestionZones.isNotEmpty)
              CircleLayer(
                circles: widget.congestionZones.map((zone) {
                  final color = zone.severity.color;
                  final isSelected = zone.id == widget.selectedZoneId;
                  return CircleMarker(
                    point: zone.center,
                    radius: zone.radiusMeters,
                    useRadiusInMeter: true,
                    color: color.withValues(alpha: isSelected ? 0.14 : 0.08),
                    borderColor:
                        color.withValues(alpha: isSelected ? 0.9 : 0.45),
                    borderStrokeWidth: isSelected ? 2.2 : 1.0,
                  );
                }).toList(),
              ),

            // Local road corridor + GPS trajectory trails + V2V peer links
            PolylineLayer(
              polylines: [
                if (widget.trafficEnabled && widget.primaryRoute.length >= 2)
                  Polyline(
                    points: widget.primaryRoute,
                    color: const Color(0xFF22C55E).withValues(alpha: 0.42),
                    strokeWidth: 3.5,
                  ),
                if (widget.trafficEnabled && widget.secondaryRoute.length >= 2)
                  Polyline(
                    points: widget.secondaryRoute,
                    color: const Color(0xFF3B82F6).withValues(alpha: 0.42),
                    strokeWidth: 3.5,
                  ),
                ...trajectoryTrails,
                if (widget.showV2VLinks && widget.vehicles.length > 1)
                  ...List.generate(widget.vehicles.length, (i) {
                    if (i == widget.selectedVehicleIndex) {
                      return Polyline(points: const [], strokeWidth: 0);
                    }
                    final v = widget.vehicles[i];
                    return Polyline(
                      points: [selectedPos, v.position],
                      color: const Color(0xFF22C55E).withValues(alpha: 0.72),
                      strokeWidth: 2.2,
                      pattern: const StrokePattern.dotted(),
                    );
                  }).where((p) => p.points.isNotEmpty),
              ],
            ),

            // Colour-coded GPS Trajectory Probe Points
            if (widget.showTrajectoryPoints &&
                widget.trajectoryPoints.isNotEmpty)
              CircleLayer(
                circles: widget.trajectoryPoints.map((pt) {
                  final color = pt.speedSeverity.color;
                  return CircleMarker(
                    point: pt.latLng,
                    radius: pt.source == TrajectorySource.mobileGps ? 5.5 : 3.6,
                    color: color.withValues(alpha: 0.88),
                    borderColor: Colors.white.withValues(alpha: 0.85),
                    borderStrokeWidth:
                        pt.source == TrajectorySource.mobileGps ? 1.6 : 0.8,
                  );
                }).toList(),
              ),

            // Real Vehicles + Congestion Zone Badges + Optional Active Alert Pin
            MarkerLayer(
              markers: [
                if (widget.showCongestionZones &&
                    widget.congestionZones.isNotEmpty)
                  ...widget.congestionZones.map((zone) {
                    final isSelected = zone.id == widget.selectedZoneId;
                    return Marker(
                      point: zone.center,
                      width: 118,
                      height: 36,
                      child: GestureDetector(
                        onTap: widget.onZoneTap != null
                            ? () => widget.onZoneTap!(zone.id)
                            : null,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: zone.severity.color.withValues(
                              alpha: isSelected ? 0.98 : 0.90,
                            ),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: Colors.white,
                              width: isSelected ? 2.4 : 1.5,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.28),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.traffic_rounded,
                                size: 13,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  '${zone.avgSpeedKmh.toStringAsFixed(0)} km/h • ${zone.vehicleCount}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                if (widget.showVehicles)
                  ...List.generate(widget.vehicles.length, (i) {
                    final v = widget.vehicles[i];
                    final isSelected = i == widget.selectedVehicleIndex;

                    return Marker(
                      point: v.position,
                      width: 112,
                      height: 76,
                      child: GestureDetector(
                        onTap: widget.onVehicleTap != null
                            ? () => widget.onVehicleTap!(i)
                            : null,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Crisp navigation-style vehicle puck with direction arrow
                            Stack(
                              alignment: Alignment.center,
                              children: [
                                Container(
                                  width: isSelected ? 46 : 40,
                                  height: isSelected ? 46 : 40,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: v.bodyColor.withValues(alpha: 0.22),
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 2,
                                    ),
                                  ),
                                ),
                                Transform.rotate(
                                  angle: v.headingRad,
                                  child: Container(
                                    width: 30,
                                    height: 30,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: v.bodyColor,
                                      border: Border.all(
                                        color: Colors.white,
                                        width: 2,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black
                                              .withValues(alpha: 0.35),
                                          blurRadius: 6,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: const Icon(
                                      Icons.directions_car_rounded,
                                      color: Colors.white,
                                      size: 17,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.94),
                                borderRadius: BorderRadius.circular(10),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.2),
                                    blurRadius: 4,
                                  ),
                                ],
                              ),
                              child: Text(
                                v.isSelf ? 'You' : v.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: VanetColors.textDark,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),

                // Active Alert Pin Marker (only rendered when a real alert exists)
                if (widget.alertPin != null)
                  Marker(
                    point: widget.alertPin!,
                    width: 44,
                    height: 48,
                    alignment: Alignment.topCenter,
                    child: GestureDetector(
                      onTap: widget.onAlertTap,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: VanetColors.alertRed,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white,
                                width: 2.5,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.35),
                                  blurRadius: 6,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: const Center(
                              child: Text(
                                '!',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 18,
                                ),
                              ),
                            ),
                          ),
                          CustomPaint(
                            size: const Size(12, 8),
                            painter: _PinTipPainter(),
                          ),
                        ],
                      ),
                    ),
                  ),

                if (widget.showReportedCallout && widget.alertPin != null)
                  Marker(
                    point: LatLng(
                      widget.alertPin!.latitude + 0.00014,
                      widget.alertPin!.longitude + 0.00014,
                    ),
                    width: 148,
                    height: 38,
                    alignment: Alignment.topRight,
                    child: Container(
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.25),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: const Text(
                        'Reported location',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: VanetColors.textDark,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
        if (widget.showMapControls) _buildMapControlsOverlay(),
      ],
    );
  }

  List<Polyline> _buildTrajectoryTrails(List<GpsTrajectoryPoint> points) {
    if (points.length < 2) return const [];
    final grouped = <String, List<GpsTrajectoryPoint>>{};
    for (final p in points) {
      grouped.putIfAbsent(p.vehicleId, () => []).add(p);
    }

    final trails = <Polyline>[];
    for (final pts in grouped.values) {
      if (pts.length < 2) continue;
      final sorted = List<GpsTrajectoryPoint>.from(pts)
        ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
      final avgSpeed =
          sorted.fold<double>(0, (s, p) => s + p.speedKmh) / sorted.length;
      final trailColor = TrafficSeverityX.fromSpeed(avgSpeed).color;
      trails.add(
        Polyline(
          points: sorted.map((p) => p.latLng).toList(),
          color: trailColor.withValues(alpha: 0.42),
          strokeWidth: 2.0,
        ),
      );
    }
    return trails;
  }

  Widget _buildGoogleMap() {
    final circles = <gmaps.Circle>{
      if (widget.showCongestionZones)
        ...widget.congestionZones.map(
          (z) => gmaps.Circle(
            circleId: gmaps.CircleId(z.id),
            center: gmaps.LatLng(z.center.latitude, z.center.longitude),
            radius: z.radiusMeters,
            fillColor: z.severity.color.withValues(alpha: 0.24),
            strokeColor: z.severity.color,
            strokeWidth: 2,
          ),
        ),
    };

    final markers = <gmaps.Marker>{
      if (widget.showVehicles)
        ...List.generate(widget.vehicles.length, (i) {
          final v = widget.vehicles[i];
          return gmaps.Marker(
            markerId: gmaps.MarkerId(v.id),
            position: gmaps.LatLng(v.position.latitude, v.position.longitude),
            rotation: v.headingRad * 180 / 3.14159265,
            infoWindow: gmaps.InfoWindow(
              title: v.name,
              snippet: '${v.speedKmh} km/h • ${v.roadName}',
            ),
            icon: gmaps.BitmapDescriptor.defaultMarkerWithHue(
              v.isSelf
                  ? gmaps.BitmapDescriptor.hueAzure
                  : gmaps.BitmapDescriptor.hueGreen,
            ),
            onTap: widget.onVehicleTap != null
                ? () => widget.onVehicleTap!(i)
                : null,
          );
        }),
      if (widget.alertPin != null)
        gmaps.Marker(
          markerId: const gmaps.MarkerId('alert_pin'),
          position: gmaps.LatLng(
            widget.alertPin!.latitude,
            widget.alertPin!.longitude,
          ),
          infoWindow: const gmaps.InfoWindow(title: 'Reported location'),
          icon: gmaps.BitmapDescriptor.defaultMarkerWithHue(
            gmaps.BitmapDescriptor.hueRed,
          ),
          onTap: widget.onAlertTap,
        ),
    };

    return Stack(
      children: [
        gmaps.GoogleMap(
          initialCameraPosition: gmaps.CameraPosition(
            target: gmaps.LatLng(
              widget.center.latitude,
              widget.center.longitude,
            ),
            zoom: _currentZoom,
          ),
          mapType: widget.isSatellite
              ? gmaps.MapType.hybrid
              : gmaps.MapType.normal,
          trafficEnabled: widget.trafficEnabled,
          myLocationEnabled: false,
          zoomControlsEnabled: false,
          circles: circles,
          markers: markers,
          onMapCreated: (c) => _googleController = c,
        ),
        if (widget.showMapControls) _buildMapControlsOverlay(),
      ],
    );
  }

  Widget _buildMapControlsOverlay() {
    return Positioned(
      right: 12,
      bottom: widget.controlsBottomOffset,
      child: Column(
        children: [
          if (widget.onToggleLayer != null) ...[
            _MapControlButton(
              icon: widget.isSatellite
                  ? Icons.map_outlined
                  : Icons.satellite_alt_rounded,
              tooltip: widget.isSatellite ? 'Street map' : 'Satellite view',
              onTap: widget.onToggleLayer!,
            ),
            const SizedBox(height: 8),
          ],
          _MapControlButton(
            icon: Icons.my_location_rounded,
            tooltip: 'Center map',
            onTap: _recenter,
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.2),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              children: [
                InkWell(
                  onTap: _zoomIn,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(8),
                  ),
                  child: const SizedBox(
                    width: 38,
                    height: 36,
                    child: Icon(
                      Icons.add,
                      size: 20,
                      color: VanetColors.textDark,
                    ),
                  ),
                ),
                const Divider(height: 1, color: VanetColors.border),
                InkWell(
                  onTap: _zoomOut,
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(8),
                  ),
                  child: const SizedBox(
                    width: 38,
                    height: 36,
                    child: Icon(
                      Icons.remove,
                      size: 20,
                      color: VanetColors.textDark,
                    ),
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

class _MapControlButton extends StatelessWidget {
  const _MapControlButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(8),
      elevation: 3,
      shadowColor: Colors.black.withValues(alpha: 0.25),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Tooltip(
          message: tooltip,
          child: SizedBox(
            width: 38,
            height: 38,
            child: Icon(icon, size: 20, color: VanetColors.textDark),
          ),
        ),
      ),
    );
  }
}

class _PinTipPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width / 2, size.height)
      ..lineTo(size.width, 0)
      ..close();
    canvas.drawPath(path, Paint()..color = VanetColors.alertRed);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
