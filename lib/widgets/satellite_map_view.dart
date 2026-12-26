import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;
import 'package:latlong2/latlong.dart' hide Path;
import '../services/vanet_security_pipeline_service.dart';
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
    this.realRoads = const [],
    this.selectedRoadId,
    this.userGpsLocation,
    this.isSatellite = true,
    this.useGoogleMaps = false,
    this.trafficEnabled = true,
    this.zoom = 16.5,
    this.selectedVehicleIndex = 0,
    this.followSelected = false,
    this.showVehicles = true,
    this.showReportedCallout = false,
    this.showMapControls = true,
    this.showV2VLinks = true,
    this.interactive = true,
    this.controlsBottomOffset = 18.0,
    this.onVehicleTap,
    this.onRoadTap,
    this.onAlertTap,
    this.onToggleLayer,
    this.onLocatePressed,
  });

  final LatLng center;
  final List<RealVehicleNode> vehicles;
  final LatLng? alertPin;
  final List<LatLng> primaryRoute;
  final List<LatLng> secondaryRoute;
  final List<RealRoadSegment> realRoads;
  final String? selectedRoadId;
  final LatLng? userGpsLocation;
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
  final ValueChanged<RealRoadSegment>? onRoadTap;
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
      _currentZoom = (_currentZoom + 0.6).clamp(11.0, 19.0);
    });
    if (widget.useGoogleMaps) {
      _googleController?.animateCamera(gmaps.CameraUpdate.zoomIn());
    } else {
      _mapController.move(_mapController.camera.center, _currentZoom);
    }
  }

  void _zoomOut() {
    setState(() {
      _currentZoom = (_currentZoom - 0.6).clamp(11.0, 19.0);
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

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: widget.center,
            initialZoom: _currentZoom,
            minZoom: 11.0,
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

            // Real OpenStreetMap / OSRM Road Polylines + V2V peer links
            PolylineLayer(
              polylines: [
                if (widget.trafficEnabled && widget.realRoads.isNotEmpty)
                  ...widget.realRoads.map((road) {
                    final pts = List.generate(
                      road.lats.length,
                      (i) => LatLng(road.lats[i], road.lngs[i]),
                    );
                    final isSelected = road.id == widget.selectedRoadId;
                    return Polyline(
                      points: pts,
                      color: isSelected
                          ? const Color(0xFF2563EB)
                          : (road.roadType == 'primary' ||
                                  road.roadType == 'trunk' ||
                                  road.roadType == 'motorway'
                              ? const Color(0xFF22C55E).withValues(alpha: 0.72)
                              : const Color(0xFF38BDF8).withValues(alpha: 0.48)),
                      strokeWidth: isSelected ? 5.5 : 3.2,
                    );
                  })
                else ...[
                  if (widget.trafficEnabled && widget.primaryRoute.length >= 2)
                    Polyline(
                      points: widget.primaryRoute,
                      color: const Color(0xFF22C55E).withValues(alpha: 0.55),
                      strokeWidth: 4.0,
                    ),
                  if (widget.trafficEnabled &&
                      widget.secondaryRoute.length >= 2)
                    Polyline(
                      points: widget.secondaryRoute,
                      color: const Color(0xFF3B82F6).withValues(alpha: 0.50),
                      strokeWidth: 3.5,
                    ),
                ],
                if (widget.showV2VLinks && widget.vehicles.length > 1)
                  ...List.generate(widget.vehicles.length, (i) {
                    if (i == widget.selectedVehicleIndex) {
                      return Polyline(points: const [], strokeWidth: 0);
                    }
                    final v = widget.vehicles[i];
                    return Polyline(
                      points: [selectedPos, v.position],
                      color: const Color(0xFF22C55E).withValues(alpha: 0.85),
                      strokeWidth: 2.4,
                      pattern: const StrokePattern.dotted(),
                    );
                  }).where((p) => p.points.isNotEmpty),
              ],
            ),

            // Real Vehicles (Your GPS + Live Connected Peers) & Optional Active Alert Pin
            MarkerLayer(
              markers: [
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

                // Active Alert Pin Marker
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

  Widget _buildGoogleMap() {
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
