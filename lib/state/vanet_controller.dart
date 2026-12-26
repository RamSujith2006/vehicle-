import 'dart:async';
import 'dart:math' as math;
import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../models/traffic_models.dart';
import '../models/vanet_data.dart';
import '../services/authentication_service.dart';
import '../services/clustering_service.dart';
import '../services/data_collection_service.dart';
import '../services/firebase_sync_service.dart';
import '../services/gps_dataset_service.dart';
import '../services/key_generation_service.dart';
import '../services/key_retrieval_service.dart';
import '../services/message_service.dart';
import '../services/real_location_service.dart';
import '../services/threat_prediction_service.dart';
import '../services/trust_score_service.dart';

enum VanetAlertSeverity { warning, failed, resolved }

class RealVehicleNode {
  final String id;
  final String name;
  final String email;
  final bool isSelf;
  final LatLng position;
  final double headingRad;
  final int speedKmh;
  final Color bodyColor;
  final bool isTrusted;
  final double trustScore;
  final AuthMethod authMethod;
  final int packetsSent;
  final String roadName;

  const RealVehicleNode({
    required this.id,
    required this.name,
    required this.email,
    required this.isSelf,
    required this.position,
    required this.headingRad,
    required this.speedKmh,
    required this.bodyColor,
    required this.isTrusted,
    required this.trustScore,
    required this.authMethod,
    required this.packetsSent,
    required this.roadName,
  });
}

class VanetAlertItem {
  final String id;
  final String title;
  final String subtitle;
  final String bannerTitle;
  final String location;
  final DateTime createdAt;
  final String vehicleId;
  final String detailMessage;
  final LatLng pinLatLng;
  final VanetAlertSeverity severity;
  final bool showMapPreview;
  final bool isRead;
  final bool isAiCongestionAlert;
  final String? zoneId;
  final double? avgSpeedKmh;
  final double? densityPerKm2;
  final int? vehicleCount;
  final double? confidence;
  final TrafficSeverity? trafficSeverity;

  const VanetAlertItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.bannerTitle,
    required this.location,
    required this.createdAt,
    required this.vehicleId,
    required this.detailMessage,
    required this.pinLatLng,
    required this.severity,
    this.showMapPreview = false,
    this.isRead = false,
    this.isAiCongestionAlert = false,
    this.zoneId,
    this.avgSpeedKmh,
    this.densityPerKm2,
    this.vehicleCount,
    this.confidence,
    this.trafficSeverity,
  });

  VanetAlertItem copyWith({
    String? title,
    String? subtitle,
    String? bannerTitle,
    String? location,
    String? detailMessage,
    LatLng? pinLatLng,
    VanetAlertSeverity? severity,
    bool? isRead,
  }) {
    return VanetAlertItem(
      id: id,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      bannerTitle: bannerTitle ?? this.bannerTitle,
      location: location ?? this.location,
      createdAt: createdAt,
      vehicleId: vehicleId,
      detailMessage: detailMessage ?? this.detailMessage,
      pinLatLng: pinLatLng ?? this.pinLatLng,
      severity: severity ?? this.severity,
      showMapPreview: showMapPreview,
      isRead: isRead ?? this.isRead,
      isAiCongestionAlert: isAiCongestionAlert,
      zoneId: zoneId,
      avgSpeedKmh: avgSpeedKmh,
      densityPerKm2: densityPerKm2,
      vehicleCount: vehicleCount,
      confidence: confidence,
      trafficSeverity: trafficSeverity,
    );
  }

  String get relativeTime {
    final diff = DateTime.now().difference(createdAt);
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    return '${diff.inHours} hr ago';
  }

  String get formattedClockTime {
    final hour24 = createdAt.hour;
    final period = hour24 >= 12 ? 'PM' : 'AM';
    final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
    final min = createdAt.minute.toString().padLeft(2, '0');
    return 'Today, $hour12:$min $period';
  }
}

class VanetController extends ChangeNotifier {
  VanetController({
    bool skipFirebaseInit = false,
    bool? autoLoadDefaultDataset,
  }) : _autoLoadDefaultDataset = autoLoadDefaultDataset ?? !skipFirebaseInit {
    _keyService = KeyGenerationService();
    _authService = AuthenticationService(keyService: _keyService);
    _keyRetrievalService = KeyRetrievalService(keyService: _keyService);
    _initSecurityBaseline();

    if (skipFirebaseInit) {
      _isCheckingSession = false;
      if (_autoLoadDefaultDataset) {
        loadPresetDataset('local_probe', generateAlerts: true);
      }
    } else {
      _initFirebaseAndLocation();
    }
  }

  final bool _autoLoadDefaultDataset;
  final DataCollectionService _dataService = DataCollectionService();
  final TrustScoreService _trustService = TrustScoreService();
  final ThreatPredictionService _threatService = ThreatPredictionService();
  final ClusteringService _clusteringService = ClusteringService();
  final GpsDatasetService _datasetService = GpsDatasetService();
  late final KeyGenerationService _keyService;
  late final AuthenticationService _authService;
  late final KeyRetrievalService _keyRetrievalService;
  final MessageService _messageService = MessageService();
  final FirebaseSyncService _firebaseSync = FirebaseSyncService();
  final RealLocationService _realLocationService = RealLocationService();

  Timer? _replayTimer;
  Timer? _mobileSampleTimer;

  StreamSubscription<DatabaseEvent>? _reqSub;
  StreamSubscription<DatabaseEvent>? _respSub;
  StreamSubscription<DatabaseEvent>? _inviteSub;
  StreamSubscription<DatabaseEvent>? _outgoingInviteSub;
  StreamSubscription<DatabaseEvent>? _connSub;
  StreamSubscription<DatabaseEvent>? _msgSub;
  final Map<String, StreamSubscription<DatabaseEvent>> _peerLocationSubs = {};
  StreamSubscription<dynamic>? _gpsSub;
  StreamSubscription<User?>? _authSub;

  // User session (Gmail / Google only)
  bool _isCheckingSession = true;
  bool _isLoggedIn = false;
  String _uid = '';
  String _userName = '';
  String _userEmail = '';
  bool _locationSharingEnabled = true;

  // Map & real location state
  LatLng _mapCenter = const LatLng(13.0827, 80.2707);
  LatLng? _userGpsLocation;
  double _userHeadingRad = 0.0;
  int _userSpeedKmh = 0;
  int _userPacketsSent = 0;
  List<LatLng> _primaryRoute = const [];
  List<LatLng> _secondaryRoute = const [];
  String _currentAreaLabel = 'Locating road...';
  bool _locatingGps = false;
  bool _hasResolvedRealLocation = false;

  bool _satelliteView = true;
  bool _useGoogleMaps = false;
  bool _trafficLayerEnabled = true;
  bool _followSelectedVehicle = false;
  bool _showVehicleInspector = false;
  double _zoomLevel = 15.6;
  int _selectedVehicleIndex = 0;
  int _selectedAlertIndex = 0;
  String? _selectedZoneId;

  // Intelligent Traffic Monitoring (GPS trajectory + DBSCAN + Replay) state
  bool _gpsConsentEnabled = true;
  bool _autoCongestionAlerts = true;
  bool _showCongestionZones = true;
  bool _showTrajectoryPoints = true;
  bool _showTrajectoryTrails = true;
  String? _activeDatasetId;
  String _activeDatasetLabel = 'No dataset loaded';
  String _primaryRoadName = 'Main Arterial Road';
  String _secondaryRoadName = 'Cross Avenue';

  final List<GpsTrajectoryPoint> _datasetPoints = [];
  final List<GpsTrajectoryPoint> _mobileRecordedPoints = [];
  final List<GpsTrajectoryPoint> _peerRecordedPoints = [];

  double _dbscanEpsilonMeters = 140.0;
  int _dbscanMinPoints = 4;
  double _slowSpeedThresholdKmh = 28.0;

  List<CongestionZone> _congestionZones = const [];
  RoadTrafficSummary _trafficSummary = RoadTrafficSummary.empty();
  int _dbscanNoisePoints = 0;
  int _slowPointsEvaluated = 0;

  bool _isReplayMode = false;
  bool _isReplayPlaying = false;
  double _replayProgress = 1.0; // 0.0 -> 1.0
  DateTime? _replayStartTime;
  DateTime? _replayEndTime;
  DateTime? _replayCurrentTime;

  // VANET security state
  double _trustScore = 0.96;
  ThreatLevel _threatLevel = ThreatLevel.low;
  AuthMethod _authMethod = AuthMethod.lightweight;
  String _sessionKeyPreview = '--------';
  String _fullSessionKey = '';
  bool _isMonitoring = true;
  int _activeMessages = 0;

  List<ConnectionRecord> _connections = [];
  final List<TrafficCheckRequest> _outgoingTrafficRequests = [];
  final List<TrafficCheckRequest> _incomingTrafficRequests = [];
  List<VanetAlertItem> _alerts = [];
  final Set<String> _dismissedAlertIds = {};
  final List<String> _logs = [];

  Future<void> _initFirebaseAndLocation() async {
    try {
      final ready = await _firebaseSync.initialize();
      if (ready) {
        _addLog('Connected to Firebase Cloud (vehicle-25ed0)');
        final current = await _firebaseSync.waitForInitialUser();
        if (current != null && (current.email?.isNotEmpty ?? false)) {
          _activateAuthenticatedUser(current);
        }

        _authSub?.cancel();
        _authSub = _firebaseSync.authStateChanges().listen((user) {
          if (user != null &&
              (user.email?.isNotEmpty ?? false) &&
              !_isLoggedIn) {
            _activateAuthenticatedUser(user);
            notifyListeners();
          }
        });
      }
    } finally {
      _isCheckingSession = false;
      notifyListeners();
    }
    await refreshRealLocation();
  }

  void _activateAuthenticatedUser(User user) {
    final email = user.email!.trim().toLowerCase();
    final fallbackName = (user.displayName?.trim().isNotEmpty ?? false)
        ? user.displayName!.trim()
        : email.split('@').first;
    _isLoggedIn = true;
    _uid = user.uid;
    _userEmail = email;
    _userName = fallbackName;
    _addLog('Restored session: $_userEmail');
    _bindFirebaseListeners();

    unawaited(
      _firebaseSync.fetchUserProfile(user.uid).then((profile) {
        final storedName = profile?['displayName']?.toString().trim();
        if (storedName != null &&
            storedName.isNotEmpty &&
            storedName != _userName &&
            _uid == user.uid) {
          _userName = storedName;
          notifyListeners();
        }
      }),
    );
  }

  void _initSecurityBaseline() {
    _trustScore = _trustService.calculateTrustScore(
      successfulMessages: 10,
      failedMessages: 0,
      dataPackets: 10,
      isKnownVehicle: true,
      reputationScore: 0.92,
    );
    _threatLevel = _threatService.predictThreatLevel(
      trustScore: _trustScore,
      recentFailures: 0,
      anomalousPackets: 0,
      suspiciousActivity: false,
    );
    _authMethod = _authService.selectAuthMethod(_threatLevel);
    final key = _keyService.generateKey(method: _authMethod);
    _fullSessionKey = key.keyValue;
    _sessionKeyPreview = '${key.keyValue.substring(0, 8).toLowerCase()}******';
  }

  List<RealVehicleNode> get vehicles {
    final selfPos = _userGpsLocation ?? _mapCenter;
    final list = <RealVehicleNode>[
      RealVehicleNode(
        id: _userEmail.isEmpty ? 'YOU' : _userEmail,
        name: _userName.isEmpty ? 'Your Vehicle' : '$_userName (You)',
        email: _userEmail,
        isSelf: true,
        position: selfPos,
        headingRad: _userHeadingRad,
        speedKmh: _userSpeedKmh,
        bodyColor: const Color(0xFF1D4ED8),
        isTrusted: true,
        trustScore: _trustScore,
        authMethod: _authMethod,
        packetsSent: _userPacketsSent,
        roadName: _currentAreaLabel,
      ),
    ];

    for (final conn in _connections) {
      if (conn.status == 'accepted' &&
          conn.peerSharingEnabled &&
          conn.peerLocation != null) {
        list.add(
          RealVehicleNode(
            id: conn.peerEmail,
            name: conn.peerName,
            email: conn.peerEmail,
            isSelf: false,
            position: conn.peerLocation!,
            headingRad: conn.peerHeadingDeg * math.pi / 180.0,
            speedKmh: conn.peerSpeedKmh,
            bodyColor: const Color(0xFF059669),
            isTrusted: true,
            trustScore: 0.94,
            authMethod: AuthMethod.lightweight,
            packetsSent: 0,
            roadName: 'Live Peer GPS',
          ),
        );
      }
    }

    return list;
  }

  // Getters
  bool get firebaseReady => _firebaseSync.firebaseReady;
  bool get isCheckingSession => _isCheckingSession;
  bool get isLoggedIn => _isLoggedIn;
  String get userName => _userName;
  String get userEmail => _userEmail;
  bool get locationSharingEnabled => _locationSharingEnabled;
  bool get useGoogleMaps => _useGoogleMaps;
  bool get trafficLayerEnabled => _trafficLayerEnabled;

  // Traffic Monitoring & AI Clustering getters
  bool get gpsConsentEnabled => _gpsConsentEnabled;
  bool get autoCongestionAlerts => _autoCongestionAlerts;
  bool get showCongestionZones => _showCongestionZones;
  bool get showTrajectoryPoints => _showTrajectoryPoints;
  bool get showTrajectoryTrails => _showTrajectoryTrails;
  String? get activeDatasetId => _activeDatasetId;
  String get activeDatasetLabel => _activeDatasetLabel;
  List<DatasetPreset> get datasetPresets => GpsDatasetService.presets;

  int get datasetPointCount => _datasetPoints.length;
  int get mobileRecordedCount => _mobileRecordedPoints.length;
  int get peerRecordedCount => _peerRecordedPoints.length;
  List<GpsTrajectoryPoint> get allTrajectoryPoints => [
        ..._datasetPoints,
        ..._mobileRecordedPoints,
        ..._peerRecordedPoints,
      ];
  List<GpsTrajectoryPoint> get activeTrajectoryPoints =>
      _computeVisibleTrajectoryPoints();
  GpsTrajectoryPoint? get latestMobilePoint =>
      _mobileRecordedPoints.isEmpty ? null : _mobileRecordedPoints.last;

  double get dbscanEpsilonMeters => _dbscanEpsilonMeters;
  int get dbscanMinPoints => _dbscanMinPoints;
  double get slowSpeedThresholdKmh => _slowSpeedThresholdKmh;
  List<CongestionZone> get congestionZones => _congestionZones;
  RoadTrafficSummary get trafficSummary => _trafficSummary;
  int get dbscanNoisePoints => _dbscanNoisePoints;
  int get slowPointsEvaluated => _slowPointsEvaluated;
  CongestionZone? get selectedZone {
    if (_selectedZoneId == null) return null;
    for (final z in _congestionZones) {
      if (z.id == _selectedZoneId) return z;
    }
    return null;
  }

  bool get isReplayMode => _isReplayMode;
  bool get isReplayPlaying => _isReplayPlaying;
  double get replayProgress => _replayProgress;
  DateTime? get replayStartTime => _replayStartTime;
  DateTime? get replayEndTime => _replayEndTime;
  DateTime? get replayCurrentTime => _replayCurrentTime;

  LatLng get mapCenter => _mapCenter;
  LatLng? get userGpsLocation => _userGpsLocation;
  List<LatLng> get primaryRoute => _primaryRoute;
  List<LatLng> get secondaryRoute => _secondaryRoute;
  String get currentAreaLabel => _currentAreaLabel;
  bool get locatingGps => _locatingGps;
  bool get hasResolvedRealLocation => _hasResolvedRealLocation;

  List<VanetAlertItem> get alerts => _alerts;
  List<ConnectionRecord> get connections => List.unmodifiable(_connections);
  List<TrafficCheckRequest> get outgoingTrafficRequests =>
      List.unmodifiable(_outgoingTrafficRequests);
  List<TrafficCheckRequest> get incomingTrafficRequests =>
      List.unmodifiable(_incomingTrafficRequests);
  List<String> get logs => List.unmodifiable(_logs);

  bool get satelliteView => _satelliteView;
  bool get followSelectedVehicle => _followSelectedVehicle;
  bool get showVehicleInspector => _showVehicleInspector;
  double get zoomLevel => _zoomLevel;

  int get selectedVehicleIndex {
    final v = vehicles;
    if (_selectedVehicleIndex >= v.length) return 0;
    return _selectedVehicleIndex;
  }

  RealVehicleNode get selectedVehicle => vehicles[selectedVehicleIndex];

  int get selectedAlertIndex {
    if (_alerts.isEmpty) return 0;
    if (_selectedAlertIndex >= _alerts.length) return 0;
    return _selectedAlertIndex;
  }

  VanetAlertItem? get activeAlert =>
      _alerts.isEmpty ? null : _alerts[selectedAlertIndex];

  double get trustScore => _trustScore;
  ThreatLevel get threatLevel => _threatLevel;
  AuthMethod get authMethod => _authMethod;
  String get sessionKeyPreview => _sessionKeyPreview;
  String get fullSessionKey => _fullSessionKey;
  bool get isMonitoring => _isMonitoring;
  int get activeMessages => _activeMessages;
  int get totalPackets => _dataService.totalPackets;
  int get unreadAlertCount => _alerts.where((a) => !a.isRead).length;
  int get pendingIncomingCount =>
      _connections.where((c) => c.status == 'pending_incoming').length +
      _incomingTrafficRequests.where((r) => r.status == 'pending').length;

  void _addLog(String entry) {
    final ts = DateTime.now().toString().substring(11, 19);
    _logs.insert(0, '[$ts] $entry');
    if (_logs.length > 30) {
      _logs.removeLast();
    }
  }

  Future<({bool success, String message})> signInOrRegister({
    required String name,
    required String email,
    required String password,
    required bool isRegister,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty || !cleanEmail.contains('@') || password.isEmpty) {
      return (
        success: false,
        message: 'Enter your Gmail address and password.',
      );
    }

    final displayName = name.trim().isNotEmpty
        ? name.trim()
        : cleanEmail.split('@').first;

    final res = await _firebaseSync.signInOrRegister(
      email: cleanEmail,
      password: password,
      displayName: displayName,
      isRegister: isRegister,
    );

    if (res.success) {
      _isLoggedIn = true;
      _uid = res.uid ?? 'local_user';
      _userName = displayName;
      _userEmail = cleanEmail;
      _addLog('Signed in: $_userName ($_userEmail)');
      _bindFirebaseListeners();
      if (_autoLoadDefaultDataset && _datasetPoints.isEmpty) {
        loadPresetDataset('local_probe', generateAlerts: true);
      }
      notifyListeners();
      if (!_hasResolvedRealLocation) {
        unawaited(refreshRealLocation());
      } else {
        _publishSelfLocation();
      }
    }

    return (success: res.success, message: res.message);
  }

  /// Signs in locally for instant exploration of public GPS datasets & AI clustering.
  void signInAsGuestAnalyst() {
    _isLoggedIn = true;
    _uid = 'analyst_local';
    _userName = 'Traffic Analyst';
    _userEmail = 'analyst@trafficsense.local';
    _addLog('Started GPS Traffic Analysis session (Demo Mode)');
    if (_datasetPoints.isEmpty) {
      loadPresetDataset('local_probe', generateAlerts: true);
    }
    notifyListeners();
  }

  Future<({bool success, String message})> signInWithGoogle() async {
    final res = await _firebaseSync.signInWithGoogle();
    if (!res.success) {
      return (success: false, message: res.message);
    }

    _uid = res.uid ?? 'google_user';
    _userEmail = (res.email ?? 'driver@gmail.com').trim().toLowerCase();
    _userName = (res.name?.trim().isNotEmpty ?? false)
        ? res.name!.trim()
        : _userEmail.split('@').first;
    _isLoggedIn = true;

    _addLog('Signed in with Google: $_userEmail');
    _bindFirebaseListeners();
    notifyListeners();
    if (!_hasResolvedRealLocation) {
      unawaited(refreshRealLocation());
    } else {
      _publishSelfLocation();
    }
    return (success: true, message: res.message);
  }

  void _publishSelfLocation() {
    if (!_isLoggedIn || !_firebaseSync.firebaseReady || _userEmail.isEmpty) {
      return;
    }
    final pos = _userGpsLocation ?? _mapCenter;
    _firebaseSync.publishLocation(
      uid: _uid,
      email: _userEmail,
      name: _userName,
      position: pos,
      headingDeg: _userHeadingRad * 180.0 / math.pi,
      speedKmh: _userSpeedKmh,
      sharingEnabled: _locationSharingEnabled,
    );
  }

  void _bindFirebaseListeners() {
    _reqSub?.cancel();
    _respSub?.cancel();
    _inviteSub?.cancel();
    _outgoingInviteSub?.cancel();
    _connSub?.cancel();
    _msgSub?.cancel();
    _gpsSub?.cancel();
    for (final sub in _peerLocationSubs.values) {
      sub.cancel();
    }
    _peerLocationSubs.clear();

    if (!_firebaseSync.firebaseReady || _userEmail.isEmpty) return;

    // 1. Watch accepted connections (both sides)
    _connSub = _firebaseSync.watchConnections(_userEmail)?.listen((event) {
      final raw = event.snapshot.value;
      final updatedAccepted = <ConnectionRecord>[];
      final acceptedKeys = <String>{};

      if (raw is Map) {
        raw.forEach((key, val) {
          if (val is Map) {
            final peerEmail = val['peerEmail']?.toString() ?? key.toString();
            final peerName = val['peerName']?.toString() ?? peerEmail;
            final normKey = FirebaseSyncService.emailKey(peerEmail);
            acceptedKeys.add(normKey);

            final existing = _connections.where(
              (c) => FirebaseSyncService.emailKey(c.peerEmail) == normKey,
            );
            final prev = existing.isNotEmpty ? existing.first : null;

            updatedAccepted.add(
              ConnectionRecord(
                id: 'CONN-$normKey',
                peerName: peerName,
                peerEmail: peerEmail,
                status: 'accepted',
                peerSharingEnabled: prev?.peerSharingEnabled ?? false,
                peerLocation: prev?.peerLocation,
                peerHeadingDeg: prev?.peerHeadingDeg ?? 0,
                peerSpeedKmh: prev?.peerSpeedKmh ?? 0,
              ),
            );
            _watchPeerGps(peerEmail);
          }
        });
      }

      final pending = _connections
          .where(
            (c) =>
                c.status != 'accepted' &&
                !acceptedKeys
                    .contains(FirebaseSyncService.emailKey(c.peerEmail)),
          )
          .toList();

      _connections = [...updatedAccepted, ...pending];
      notifyListeners();
    });

    // 2. Watch incoming invitations from other Gmail accounts
    _inviteSub =
        _firebaseSync.watchIncomingInvitations(_userEmail)?.listen((event) {
      final raw = event.snapshot.value;
      if (raw is! Map) return;
      raw.forEach((key, val) {
        if (val is Map) {
          final status = val['status']?.toString() ?? 'pending';
          if (status != 'pending') return;
          final peerEmail = val['fromEmail']?.toString() ?? key.toString();
          final peerName = val['fromName']?.toString() ?? peerEmail;
          final normKey = FirebaseSyncService.emailKey(peerEmail);

          final already = _connections.any(
            (c) => FirebaseSyncService.emailKey(c.peerEmail) == normKey,
          );
          if (!already) {
            _connections = [
              ..._connections,
              ConnectionRecord(
                id: 'INV-$normKey',
                peerName: peerName,
                peerEmail: peerEmail,
                status: 'pending_incoming',
              ),
            ];
            _addLog('Invitation received from $peerName ($peerEmail)');
          }
        }
      });
      notifyListeners();
    });

    // 3. Watch outgoing invitations status
    _outgoingInviteSub =
        _firebaseSync.watchOutgoingInvitations(_userEmail)?.listen((event) {
      final raw = event.snapshot.value;
      if (raw is! Map) return;
      raw.forEach((key, val) {
        if (val is Map) {
          final status = val['status']?.toString() ?? 'pending';
          final peerEmail = val['toEmail']?.toString() ?? key.toString();
          final peerName = val['toName']?.toString() ?? peerEmail;
          final normKey = FirebaseSyncService.emailKey(peerEmail);
          final idx = _connections.indexWhere(
            (c) => FirebaseSyncService.emailKey(c.peerEmail) == normKey,
          );
          if (status == 'pending' && idx == -1) {
            _connections = [
              ..._connections,
              ConnectionRecord(
                id: 'OUT-$normKey',
                peerName: peerName,
                peerEmail: peerEmail,
                status: 'pending_outgoing',
              ),
            ];
          } else if (status == 'declined' && idx != -1) {
            _connections.removeAt(idx);
          }
        }
      });
      notifyListeners();
    });

    // 4. Stream real device GPS to Firebase continuously & record trajectory points (consent-based)
    _publishSelfLocation();
    _gpsSub = _firebaseSync.getDeviceGpsStream()?.listen((pos) {
      _userGpsLocation = LatLng(pos.latitude, pos.longitude);
      _userSpeedKmh = (pos.speed * 3.6).round().clamp(0, 180);
      _userHeadingRad = pos.heading * math.pi / 180.0;
      _recordMobileTrajectoryPoint(
        lat: pos.latitude,
        lng: pos.longitude,
        speedKmh: (pos.speed * 3.6).clamp(0.0, 180.0),
        headingDeg: pos.heading,
      );
      _publishSelfLocation();
      notifyListeners();
    });

    // 5. Watch incoming "Traffic or not?" requests
    _reqSub = _firebaseSync.watchTrafficRequests(_userEmail)?.listen((event) {
      final raw = event.snapshot.value;
      if (raw is! Map) return;
      raw.forEach((key, val) {
        if (val is Map && val['status'] == 'pending') {
          final id = key.toString();
          final exists = _incomingTrafficRequests.any((r) => r.id == id);
          if (!exists) {
            _incomingTrafficRequests.insert(
              0,
              TrafficCheckRequest(
                id: id,
                fromName: val['fromName']?.toString() ?? 'Peer Driver',
                fromEmail: val['fromEmail']?.toString() ?? '',
                toEmail: _userEmail,
                roadName: val['roadName']?.toString() ?? _currentAreaLabel,
                location: LatLng(
                  (val['lat'] as num?)?.toDouble() ?? _mapCenter.latitude,
                  (val['lng'] as num?)?.toDouble() ?? _mapCenter.longitude,
                ),
                status: 'pending',
                createdAt: DateTime.now(),
              ),
            );
            _addLog(
              'Question from ${val['fromName'] ?? val['fromEmail']}: "Traffic or not?"',
            );
          }
        }
      });
      notifyListeners();
    });

    // 6. Watch YES / NO answers from the other account
    _respSub =
        _firebaseSync.watchTrafficResponses(_userEmail)?.listen((event) {
      final raw = event.snapshot.value;
      if (raw is! Map) return;
      raw.forEach((key, val) {
        if (val is Map) {
          final reqId = val['requestId']?.toString() ?? key.toString();
          final status = val['status']?.toString();
          if (status != 'yes_traffic' && status != 'no_clear') return;

          final fromEmail = val['fromEmail']?.toString() ?? 'Peer';
          final fromName = val['fromName']?.toString() ?? fromEmail;
          final roadName = val['roadName']?.toString() ?? _currentAreaLabel;
          final lat = (val['lat'] as num?)?.toDouble();
          final lng = (val['lng'] as num?)?.toDouble();

          final idx =
              _outgoingTrafficRequests.indexWhere((r) => r.id == reqId);
          if (idx != -1 &&
              _outgoingTrafficRequests[idx].status == 'pending') {
            _applyPeerTrafficAnswer(
              idx,
              hasTraffic: status == 'yes_traffic',
              overrideRoad: roadName,
              overrideLocation:
                  (lat != null && lng != null) ? LatLng(lat, lng) : null,
            );
          } else if (status == 'yes_traffic' &&
              !_dismissedAlertIds.contains('ALT-$reqId') &&
              !_alerts.any((a) => a.id == 'ALT-$reqId')) {
            _createRealTrafficAlert(
              alertId: 'ALT-$reqId',
              peerLabel: '$fromName ($fromEmail)',
              roadName: roadName,
              location: (lat != null && lng != null)
                  ? LatLng(lat, lng)
                  : _mapCenter,
            );
          }
        }
      });
    });

    // 7. Watch incoming encrypted V2V messages
    _msgSub = _firebaseSync.watchIncomingMessages(_userEmail)?.listen((event) {
      final raw = event.snapshot.value;
      if (raw is! Map) return;
      raw.forEach((key, val) {
        if (val is Map) {
          final msgId = val['messageId']?.toString() ?? key.toString();
          final alertId = 'V2V-$msgId';
          if (_dismissedAlertIds.contains(alertId) ||
              _alerts.any((a) => a.id == alertId)) {
            return;
          }

          final fromName = val['fromName']?.toString() ?? 'Peer';
          final fromEmail = val['fromEmail']?.toString() ?? '';
          final keyId = val['keyId']?.toString() ?? '';
          final encPayload = val['encryptedPayload']?.toString() ?? '';

          final msg = SecureMessage(
            messageId: msgId,
            senderId: fromEmail,
            recipientId: _userEmail,
            encryptedContent: encPayload,
            encryptionKeyId: keyId,
            timestamp: DateTime.now(),
            isEncrypted: true,
          );
          final dec = _messageService.decryptMessage(
            message: msg,
            decryptionKey: keyId,
          );
          _activeMessages++;
          _addLog(
            'Received V2V message from $fromName: ${dec.decryptedContent ?? "Encrypted"}',
          );
        }
      });
      notifyListeners();
    });
  }

  void _watchPeerGps(String peerEmail) {
    final normKey = FirebaseSyncService.emailKey(peerEmail);
    if (_peerLocationSubs.containsKey(normKey)) return;

    final sub = _firebaseSync.watchPeerLocation(peerEmail)?.listen((event) {
      final raw = event.snapshot.value;
      if (raw is! Map) return;
      final sharing = raw['sharingEnabled'] == true;
      final lat = (raw['lat'] as num?)?.toDouble();
      final lng = (raw['lng'] as num?)?.toDouble();
      final heading = (raw['heading'] as num?)?.toDouble() ?? 0.0;
      final speed = (raw['speed'] as num?)?.toInt() ?? 0;
      final name = raw['name']?.toString();

      final cIdx = _connections.indexWhere(
        (c) => FirebaseSyncService.emailKey(c.peerEmail) == normKey,
      );
      if (cIdx != -1) {
        _connections[cIdx] = _connections[cIdx].copyWith(
          peerName: (name != null && name.isNotEmpty) ? name : null,
          peerSharingEnabled: sharing,
          peerLocation:
              (sharing && lat != null && lng != null) ? LatLng(lat, lng) : null,
          clearPeerLocation: !sharing,
          peerHeadingDeg: heading,
          peerSpeedKmh: speed,
        );
        if (sharing && lat != null && lng != null && _gpsConsentEnabled) {
          _peerRecordedPoints.add(
            GpsTrajectoryPoint(
              id: 'peer_${normKey}_${DateTime.now().millisecondsSinceEpoch}',
              vehicleId: peerEmail,
              latitude: lat,
              longitude: lng,
              speedKmh: speed.toDouble(),
              timestamp: DateTime.now(),
              source: TrajectorySource.peerShared,
              headingDeg: heading,
              roadName: 'Connected Peer GPS',
            ),
          );
          if (_peerRecordedPoints.length > 300) {
            _peerRecordedPoints.removeAt(0);
          }
          if (_isMonitoring && !_isReplayMode) {
            runTrafficClustering(generateAlerts: false);
          }
        }
      }
      notifyListeners();
    });

    if (sub != null) {
      _peerLocationSubs[normKey] = sub;
    }
  }

  Future<void> signOut() async {
    _replayTimer?.cancel();
    _isReplayPlaying = false;
    _locationSharingEnabled = false;
    _publishSelfLocation();
    await _firebaseSync.signOut();
    _reqSub?.cancel();
    _respSub?.cancel();
    _inviteSub?.cancel();
    _outgoingInviteSub?.cancel();
    _connSub?.cancel();
    _msgSub?.cancel();
    _gpsSub?.cancel();
    for (final sub in _peerLocationSubs.values) {
      sub.cancel();
    }
    _peerLocationSubs.clear();
    _connections = [];
    _alerts = [];
    _dismissedAlertIds.clear();
    _outgoingTrafficRequests.clear();
    _incomingTrafficRequests.clear();
    _selectedVehicleIndex = 0;
    _selectedAlertIndex = 0;
    _selectedZoneId = null;
    _showVehicleInspector = false;
    _userName = '';
    _userEmail = '';
    _uid = '';
    _locationSharingEnabled = true;
    _isLoggedIn = false;
    notifyListeners();
  }

  void toggleLocationSharing() {
    _locationSharingEnabled = !_locationSharingEnabled;
    _publishSelfLocation();
    _addLog(
      _locationSharingEnabled
          ? 'Live GPS sharing enabled'
          : 'Live GPS sharing paused',
    );
    notifyListeners();
  }

  void toggleMapEngine() {
    _useGoogleMaps = !_useGoogleMaps;
    notifyListeners();
  }

  void toggleTrafficLayer() {
    _trafficLayerEnabled = !_trafficLayerEnabled;
    notifyListeners();
  }

  void toggleMapStyle() {
    _satelliteView = !_satelliteView;
    notifyListeners();
  }

  void toggleFollowVehicle() {
    _followSelectedVehicle = !_followSelectedVehicle;
    notifyListeners();
  }

  Future<void> refreshRealLocation() async {
    if (_locatingGps) return;
    _locatingGps = true;
    notifyListeners();

    try {
      final resolved = await _realLocationService.resolveCurrentLocation();
      _userGpsLocation = resolved.position;
      _mapCenter = resolved.position;

      final network = await _realLocationService.fetchNearbyRoads(
        resolved.position,
        cityHint: resolved.city,
      );

      if (network != null) {
        _primaryRoute = network.primaryRoad;
        _secondaryRoute = network.secondaryRoad;
        _primaryRoadName = network.primaryRoadName;
        _secondaryRoadName = network.secondaryRoadName;
        _currentAreaLabel =
            '${network.primaryRoadName} • ${network.areaLabel}';
        _addLog(
          'Location locked: $_currentAreaLabel (${resolved.fromGps ? "GPS" : "Network"})',
        );
      } else {
        _currentAreaLabel = resolved.city ?? 'Live Map';
        _addLog(
          'Location locked: ${resolved.position.latitude.toStringAsFixed(4)}, ${resolved.position.longitude.toStringAsFixed(4)}',
        );
      }
      _recordMobileTrajectoryPoint(
        lat: resolved.position.latitude,
        lng: resolved.position.longitude,
        speedKmh: _userSpeedKmh.toDouble(),
        headingDeg: _userHeadingRad * 180.0 / math.pi,
      );
      if (_autoLoadDefaultDataset && _activeDatasetId == null) {
        loadPresetDataset('local_probe', generateAlerts: true);
      } else if (_activeDatasetId == 'local_probe' && _autoLoadDefaultDataset) {
        loadPresetDataset('local_probe', generateAlerts: true);
      }
      _hasResolvedRealLocation = true;
      _publishSelfLocation();
    } finally {
      _locatingGps = false;
      notifyListeners();
    }
  }

  Future<void> invitePeerByEmail({required String email, String? name}) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) return;

    final normKey = FirebaseSyncService.emailKey(cleanEmail);
    if (normKey == FirebaseSyncService.emailKey(_userEmail)) return;

    final peerName = (name == null || name.trim().isEmpty)
        ? cleanEmail.split('@').first
        : name.trim();

    if (!_connections
        .any((c) => FirebaseSyncService.emailKey(c.peerEmail) == normKey)) {
      _connections = [
        ..._connections,
        ConnectionRecord(
          id: 'OUT-$normKey',
          peerName: peerName,
          peerEmail: cleanEmail,
          status: 'pending_outgoing',
        ),
      ];
    }

    await _firebaseSync.sendConnectionInvitation(
      fromEmail: _userEmail,
      fromName: _userName,
      toEmail: cleanEmail,
      toName: peerName,
    );
    _addLog('Invitation sent to $peerName ($cleanEmail)');
    notifyListeners();
  }

  Future<void> acceptConnection(String connId) async {
    final idx = _connections.indexWhere((c) => c.id == connId);
    if (idx == -1) return;
    final peer = _connections[idx];
    _connections[idx] = peer.copyWith(status: 'accepted');

    await _firebaseSync.respondToInvitation(
      myEmail: _userEmail,
      myName: _userName,
      peerEmail: peer.peerEmail,
      peerName: peer.peerName,
      accept: true,
    );
    if (_firebaseSync.firebaseReady) {
      _watchPeerGps(peer.peerEmail);
      _publishSelfLocation();
    }
    _addLog('Connected with ${peer.peerName} (${peer.peerEmail})');
    notifyListeners();
  }

  Future<void> declineOrRemoveConnection(String connId) async {
    final idx = _connections.indexWhere((c) => c.id == connId);
    if (idx == -1) return;
    final peer = _connections[idx];
    final normKey = FirebaseSyncService.emailKey(peer.peerEmail);
    _peerLocationSubs[normKey]?.cancel();
    _peerLocationSubs.remove(normKey);
    _connections.removeAt(idx);

    await _firebaseSync.removeConnection(
      myEmail: _userEmail,
      peerEmail: peer.peerEmail,
    );
    _addLog('Disconnected from ${peer.peerName}');
    notifyListeners();
  }

  Future<TrafficCheckRequest> sendTrafficRequestToPeer(
    ConnectionRecord peer, {
    bool notify = true,
  }) async {
    final loc = peer.peerLocation ?? _userGpsLocation ?? _mapCenter;
    final req = TrafficCheckRequest(
      id: 'REQ-${DateTime.now().millisecondsSinceEpoch}-${FirebaseSyncService.emailKey(peer.peerEmail)}',
      fromName: _userName,
      fromEmail: _userEmail,
      toEmail: peer.peerEmail,
      roadName: _currentAreaLabel,
      location: loc,
      status: 'pending',
      createdAt: DateTime.now(),
    );
    _outgoingTrafficRequests.insert(0, req);
    await _firebaseSync.sendTrafficCheckRequest(req);
    _addLog('Asked ${peer.peerName}: "Traffic or not?"');
    if (notify) {
      notifyListeners();
    }
    return req;
  }

  /// Broadcasts "Traffic or not?" to every accepted connected vehicle at once.
  Future<int> sendTrafficRequestToAllPeers() async {
    final accepted =
        _connections.where((c) => c.status == 'accepted').toList();
    if (accepted.isEmpty) return 0;

    for (final peer in accepted) {
      await sendTrafficRequestToPeer(peer, notify: false);
    }
    _addLog('Broadcast "Traffic or not?" to ${accepted.length} vehicle(s)');
    notifyListeners();
    return accepted.length;
  }

  void _applyPeerTrafficAnswer(
    int reqIndex, {
    required bool hasTraffic,
    String? overrideRoad,
    LatLng? overrideLocation,
  }) {
    final req = _outgoingTrafficRequests[reqIndex];
    _outgoingTrafficRequests[reqIndex] = req.copyWith(
      status: hasTraffic ? 'yes_traffic' : 'no_clear',
    );

    if (hasTraffic) {
      _createRealTrafficAlert(
        alertId: 'ALT-${req.id}',
        peerLabel: req.toEmail,
        roadName: overrideRoad ?? req.roadName,
        location: overrideLocation ?? req.location,
      );
    } else {
      _addLog('Peer ${req.toEmail} replied NO (Road clear)');
      notifyListeners();
    }
  }

  void _createRealTrafficAlert({
    required String alertId,
    required String peerLabel,
    required String roadName,
    required LatLng location,
  }) {
    if (_dismissedAlertIds.contains(alertId)) return;
    final alert = VanetAlertItem(
      id: alertId,
      title: 'Traffic Alert Confirmed',
      subtitle: 'Connected vehicle ($peerLabel) replied YES: Traffic ahead',
      bannerTitle: 'Traffic reported ahead!',
      location: roadName,
      createdAt: DateTime.now(),
      vehicleId: peerLabel,
      detailMessage:
          'Confirmed YES by $peerLabel on $roadName. Reroute recommended.',
      pinLatLng: location,
      severity: VanetAlertSeverity.warning,
      showMapPreview: true,
    );
    _alerts = [alert, ..._alerts];
    _selectedAlertIndex = 0;
    _showVehicleInspector = false;
    _addLog('ALERT: $peerLabel replied YES (Traffic on $roadName)');
    notifyListeners();
  }

  Future<void> answerIncomingTrafficQuestion(
    String reqId, {
    required bool hasTraffic,
  }) async {
    final idx = _incomingTrafficRequests.indexWhere((r) => r.id == reqId);
    if (idx == -1) return;
    final req = _incomingTrafficRequests[idx];
    _incomingTrafficRequests[idx] = req.copyWith(
      status: hasTraffic ? 'yes_traffic' : 'no_clear',
    );

    final myPos = _userGpsLocation ?? _mapCenter;
    await _firebaseSync.answerTrafficCheckRequest(
      myEmail: _userEmail,
      myName: _userName,
      fromEmail: req.fromEmail,
      requestId: req.id,
      roadName: _currentAreaLabel,
      location: myPos,
      hasTraffic: hasTraffic,
    );
    _addLog(
      hasTraffic
          ? 'Replied YES (Traffic) to ${req.fromName}'
          : 'Replied NO (Clear) to ${req.fromName}',
    );
    notifyListeners();
  }

  void selectVehicle(int index, {bool openInspector = true}) {
    if (index >= 0 && index < vehicles.length) {
      _selectedVehicleIndex = index;
      _showVehicleInspector = openInspector;
      notifyListeners();
    }
  }

  void closeVehicleInspector() {
    _showVehicleInspector = false;
    notifyListeners();
  }

  void selectAlert(int index) {
    if (index >= 0 && index < _alerts.length) {
      _selectedAlertIndex = index;
      _alerts[index] = _alerts[index].copyWith(isRead: true);
      notifyListeners();
    }
  }

  void markAllAlertsRead() {
    _alerts = _alerts.map((a) => a.copyWith(isRead: true)).toList();
    notifyListeners();
  }

  void toggleMonitoring() {
    _isMonitoring = !_isMonitoring;
    _addLog(_isMonitoring ? 'Monitoring active' : 'Monitoring paused');
    notifyListeners();
  }

  Future<String> sendEncryptedBeacon(int vehicleIndex) async {
    final v = vehicles[vehicleIndex];
    final selfId = _userEmail.isEmpty ? 'YOU' : _userEmail;
    final auth = _authService.authenticate(
      vehicleId: selfId,
      method: v.authMethod,
    );
    final key = _keyService.generateKey(method: v.authMethod);
    _keyRetrievalService.retrieveKey(
      sessionId: auth.sessionId ?? 'sess_live',
      keyId: key.keyId,
      vehicleId: selfId,
    );
    _fullSessionKey = key.keyValue;
    _sessionKeyPreview = '${key.keyValue.substring(0, 8).toLowerCase()}******';

    final recipient = v.isSelf
        ? (_connections.where((c) => c.status == 'accepted').isNotEmpty
            ? _connections.firstWhere((c) => c.status == 'accepted').peerEmail
            : _userEmail)
        : v.email;

    _dataService.collectData(
      sourceVehicleId: selfId,
      destinationVehicleId: recipient,
      payload: {'speed': _userSpeedKmh, 'road': _currentAreaLabel},
    );

    final msg = _messageService.encryptMessage(
      messageId: 'MSG-${DateTime.now().millisecondsSinceEpoch}',
      content: 'V2V Status OK ($_currentAreaLabel)',
      senderId: selfId,
      recipientId: recipient,
      encryptionKey: key.keyId,
    );

    if (recipient.isNotEmpty && recipient != _userEmail) {
      await _firebaseSync.sendEncryptedMessage(
        toEmail: recipient,
        fromEmail: _userEmail,
        fromName: _userName,
        messageId: msg.messageId,
        encryptedPayload: msg.encryptedContent,
        keyId: key.keyId,
      );
    }

    _activeMessages++;
    _userPacketsSent++;
    _addLog('Encrypted V2V message sent to $recipient (${msg.messageId})');
    notifyListeners();
    return msg.messageId;
  }

  void verifyAndResolveAlert(String alertId) {
    final idx = _alerts.indexWhere((a) => a.id == alertId);
    if (idx == -1) return;

    final alert = _alerts[idx];
    _authService.authenticate(
      vehicleId: alert.vehicleId,
      method: AuthMethod.postQuantum,
    );

    _alerts[idx] = alert.copyWith(
      title: 'Alert Resolved',
      subtitle: 'Traffic alert verified & acknowledged',
      bannerTitle: 'Alert verified & resolved',
      detailMessage: 'Verified via Post-Quantum check by $_userName.',
      severity: VanetAlertSeverity.resolved,
      isRead: true,
    );
    _addLog('Resolved alert ${alert.id}');
    notifyListeners();
  }

  Future<void> deleteAlert(String alertId) async {
    final idx = _alerts.indexWhere((a) => a.id == alertId);
    if (idx == -1) return;

    _dismissedAlertIds.add(alertId);
    _alerts = List<VanetAlertItem>.from(_alerts)..removeAt(idx);
    if (_alerts.isEmpty) {
      _selectedAlertIndex = 0;
    } else if (_selectedAlertIndex >= _alerts.length) {
      _selectedAlertIndex = _alerts.length - 1;
    }
    _addLog('Deleted alert $alertId');
    notifyListeners();

    if (_userEmail.isNotEmpty) {
      if (alertId.startsWith('ALT-')) {
        await _firebaseSync.deleteTrafficResponse(
          myEmail: _userEmail,
          requestId: alertId.substring(4),
        );
      } else if (alertId.startsWith('V2V-')) {
        await _firebaseSync.deleteIncomingMessage(
          myEmail: _userEmail,
          messageId: alertId.substring(4),
        );
      }
    }
  }

  Future<void> clearAllAlerts() async {
    if (_alerts.isEmpty) return;

    for (final alert in _alerts) {
      _dismissedAlertIds.add(alert.id);
    }
    _alerts = [];
    _selectedAlertIndex = 0;
    _addLog('Cleared all alerts');
    notifyListeners();

    if (_userEmail.isNotEmpty) {
      await _firebaseSync.clearTrafficResponses(_userEmail);
      await _firebaseSync.clearIncomingMessages(_userEmail);
    }
  }

  @visibleForTesting
  void applyTrafficAnswerForTest(
    int reqIndex, {
    required bool hasTraffic,
    String? roadName,
  }) {
    if (reqIndex < 0 || reqIndex >= _outgoingTrafficRequests.length) return;
    _applyPeerTrafficAnswer(
      reqIndex,
      hasTraffic: hasTraffic,
      overrideRoad: roadName,
    );
  }

  void runSecurityCheck() {
    final key = _keyService.generateKey(method: AuthMethod.postQuantum);
    _fullSessionKey = key.keyValue;
    _sessionKeyPreview = '${key.keyValue.substring(0, 8).toLowerCase()}******';
    _addLog('Session keys rotated (SHA-256 + HSOA)');
    notifyListeners();
  }

  // ==================== GPS Trajectory & AI Clustering ====================

  void toggleGpsConsent() {
    _gpsConsentEnabled = !_gpsConsentEnabled;
    _addLog(
      _gpsConsentEnabled
          ? 'GPS trajectory collection consent granted'
          : 'GPS trajectory collection paused (consent withdrawn)',
    );
    notifyListeners();
  }

  void toggleAutoCongestionAlerts() {
    _autoCongestionAlerts = !_autoCongestionAlerts;
    notifyListeners();
  }

  void toggleCongestionZones() {
    _showCongestionZones = !_showCongestionZones;
    notifyListeners();
  }

  void toggleTrajectoryPoints() {
    _showTrajectoryPoints = !_showTrajectoryPoints;
    notifyListeners();
  }

  void toggleTrajectoryTrails() {
    _showTrajectoryTrails = !_showTrajectoryTrails;
    notifyListeners();
  }

  void selectZone(String? zoneId) {
    _selectedZoneId = zoneId;
    if (zoneId != null) {
      _showVehicleInspector = false;
      final z = selectedZone;
      if (z != null) {
        _mapCenter = z.center;
      }
    }
    notifyListeners();
  }

  void focusMapOn(LatLng target, {double? zoom}) {
    _mapCenter = target;
    if (zoom != null) _zoomLevel = zoom;
    notifyListeners();
  }

  void updateClusteringParams({
    double? epsilonMeters,
    int? minPoints,
    double? slowSpeedThresholdKmh,
    bool regenerateAlerts = false,
  }) {
    if (epsilonMeters != null) {
      _dbscanEpsilonMeters = epsilonMeters.clamp(50.0, 350.0);
    }
    if (minPoints != null) {
      _dbscanMinPoints = minPoints.clamp(2, 12);
    }
    if (slowSpeedThresholdKmh != null) {
      _slowSpeedThresholdKmh = slowSpeedThresholdKmh.clamp(10.0, 42.0);
    }
    runTrafficClustering(generateAlerts: regenerateAlerts);
  }

  void _recordMobileTrajectoryPoint({
    required double lat,
    required double lng,
    required double speedKmh,
    required double headingDeg,
  }) {
    if (!_gpsConsentEnabled || !_isMonitoring) return;
    _mobileRecordedPoints.add(
      GpsTrajectoryPoint(
        id: 'mob_${DateTime.now().millisecondsSinceEpoch}',
        vehicleId: _userEmail.isEmpty ? 'DEVICE-SELF' : _userEmail,
        latitude: lat,
        longitude: lng,
        speedKmh: speedKmh,
        timestamp: DateTime.now(),
        source: TrajectorySource.mobileGps,
        headingDeg: headingDeg,
        roadName: _primaryRoadName,
      ),
    );
    if (_mobileRecordedPoints.length > 400) {
      _mobileRecordedPoints.removeAt(0);
    }
  }

  /// Captures an on-demand mobile GPS reading into the active trajectory store.
  void recordCurrentGpsSample({double? simulatedSpeedKmh}) {
    if (!_gpsConsentEnabled) return;
    final pos = _userGpsLocation ?? _mapCenter;
    final speed = simulatedSpeedKmh ?? _userSpeedKmh.toDouble();
    _mobileRecordedPoints.add(
      GpsTrajectoryPoint(
        id: 'mob_${DateTime.now().microsecondsSinceEpoch}',
        vehicleId: _userEmail.isEmpty ? 'DEVICE-SELF' : _userEmail,
        latitude: pos.latitude,
        longitude: pos.longitude,
        speedKmh: speed,
        timestamp: DateTime.now(),
        source: TrajectorySource.mobileGps,
        headingDeg: _userHeadingRad * 180.0 / math.pi,
        roadName: _primaryRoadName,
      ),
    );
    _addLog(
      'Recorded mobile GPS sample (${pos.latitude.toStringAsFixed(4)}, ${pos.longitude.toStringAsFixed(4)}, ${speed.toStringAsFixed(0)} km/h)',
    );
    runTrafficClustering(generateAlerts: false);
  }

  void clearMobileRecordedPoints() {
    _mobileRecordedPoints.clear();
    _addLog('Cleared recorded mobile GPS samples');
    runTrafficClustering(generateAlerts: false);
  }

  void loadPresetDataset(String presetId, {bool generateAlerts = true}) {
    _replayTimer?.cancel();
    _isReplayPlaying = false;
    final preset = GpsDatasetService.presets.firstWhere(
      (p) => p.id == presetId,
      orElse: () => GpsDatasetService.presets.first,
    );
    final anchor = _userGpsLocation ?? _mapCenter;
    final pts = _datasetService.loadPreset(
      preset.id,
      anchorCenter: anchor,
      primaryRoad: _primaryRoute,
      secondaryRoad: _secondaryRoute,
      primaryRoadName: _primaryRoadName,
      secondaryRoadName: _secondaryRoadName,
    );
    _datasetPoints
      ..clear()
      ..addAll(pts);
    _activeDatasetId = preset.id;
    _activeDatasetLabel = preset.shortTag;
    _selectedZoneId = null;
    _zoomLevel = 15.6;
    _refreshReplayBounds();
    _replayProgress = 1.0;
    _replayCurrentTime = _replayEndTime;
    _isReplayMode = false;
    _addLog('Loaded dataset "${preset.name}" (${pts.length} GPS points)');
    runTrafficClustering(generateAlerts: generateAlerts);
  }

  DatasetImportResult importCustomTrajectoryData(String rawInput) {
    final res = _datasetService.parseCustomData(rawInput);
    if (!res.success) return res;

    _replayTimer?.cancel();
    _isReplayPlaying = false;
    _datasetPoints
      ..clear()
      ..addAll(res.points);
    _activeDatasetId = 'custom_import';
    _activeDatasetLabel = 'Custom (${res.points.length} pts)';
    _selectedZoneId = null;

    // Recenter map to average location of imported dataset
    final avgLat = res.points.fold<double>(0, (s, p) => s + p.latitude) /
        res.points.length;
    final avgLng = res.points.fold<double>(0, (s, p) => s + p.longitude) /
        res.points.length;
    _mapCenter = LatLng(avgLat, avgLng);
    _zoomLevel = 15.4;

    _refreshReplayBounds();
    _replayProgress = 1.0;
    _replayCurrentTime = _replayEndTime;
    _isReplayMode = false;
    _addLog(res.message);
    runTrafficClustering(generateAlerts: true);
    return res;
  }

  void clearLoadedDataset() {
    _replayTimer?.cancel();
    _isReplayPlaying = false;
    _isReplayMode = false;
    _datasetPoints.clear();
    _activeDatasetId = null;
    _activeDatasetLabel = 'Live GPS Only';
    _selectedZoneId = null;
    _refreshReplayBounds();
    _addLog('Cleared public GPS dataset');
    runTrafficClustering(generateAlerts: false);
  }

  String exportTrajectoryCsv() => _datasetService.toCsv(allTrajectoryPoints);

  String exportZonesJson() => _datasetService.zonesToJson(_congestionZones);

  void _refreshReplayBounds() {
    final all = allTrajectoryPoints;
    if (all.isEmpty) {
      _replayStartTime = null;
      _replayEndTime = null;
      _replayCurrentTime = null;
      return;
    }
    all.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    _replayStartTime = all.first.timestamp;
    _replayEndTime = all.last.timestamp;
    _replayCurrentTime = _replayEndTime;
  }

  List<GpsTrajectoryPoint> _computeVisibleTrajectoryPoints() {
    final all = allTrajectoryPoints;
    if (!_isReplayMode || _replayStartTime == null || _replayEndTime == null) {
      return all;
    }
    final spanMs = _replayEndTime!.difference(_replayStartTime!).inMilliseconds;
    if (spanMs <= 0) return all;
    final cutoff = _replayStartTime!.add(
      Duration(milliseconds: (spanMs * _replayProgress.clamp(0.05, 1.0)).round()),
    );
    _replayCurrentTime = cutoff;
    return all.where((p) => !p.timestamp.isAfter(cutoff)).toList();
  }

  void toggleReplayMode() {
    if (_replayStartTime == null) _refreshReplayBounds();
    _isReplayMode = !_isReplayMode;
    if (!_isReplayMode) {
      _replayTimer?.cancel();
      _isReplayPlaying = false;
      _replayProgress = 1.0;
      _replayCurrentTime = _replayEndTime;
    } else if (_replayProgress >= 0.99) {
      _replayProgress = 0.25;
    }
    runTrafficClustering(generateAlerts: false);
  }

  void setReplayProgress(double value) {
    _isReplayMode = true;
    _replayProgress = value.clamp(0.1, 1.0);
    runTrafficClustering(generateAlerts: false);
  }

  void toggleReplayPlayback() {
    if (!_isReplayMode) {
      _isReplayMode = true;
      if (_replayProgress >= 0.99) _replayProgress = 0.15;
    }
    if (_isReplayPlaying) {
      _replayTimer?.cancel();
      _isReplayPlaying = false;
      notifyListeners();
      return;
    }

    if (_replayProgress >= 0.99) {
      _replayProgress = 0.15;
    }
    _isReplayPlaying = true;
    _replayTimer?.cancel();
    _replayTimer = Timer.periodic(const Duration(milliseconds: 850), (_) {
      if (!_isReplayPlaying) return;
      final next = _replayProgress + 0.08;
      if (next >= 1.0) {
        _replayProgress = 1.0;
        _isReplayPlaying = false;
        _replayTimer?.cancel();
      } else {
        _replayProgress = next;
      }
      runTrafficClustering(generateAlerts: false);
    });
    notifyListeners();
  }

  /// Executes DBSCAN density-based clustering and updates KPIs, map zones,
  /// and (optionally) auto-generated congestion alerts.
  void runTrafficClustering({bool generateAlerts = false}) {
    final visible = _computeVisibleTrajectoryPoints();
    final result = _clusteringService.analyze(
      points: visible,
      epsilonMeters: _dbscanEpsilonMeters,
      minPoints: _dbscanMinPoints,
      slowSpeedThresholdKmh: _slowSpeedThresholdKmh,
      fallbackRoadName: _primaryRoadName,
    );

    _congestionZones = result.zones;
    _trafficSummary = result.summary;
    _dbscanNoisePoints = result.noisePoints;
    _slowPointsEvaluated = result.slowPointsEvaluated;

    if (_selectedZoneId != null &&
        !_congestionZones.any((z) => z.id == _selectedZoneId)) {
      _selectedZoneId = null;
    }

    if (generateAlerts && _autoCongestionAlerts) {
      _syncCongestionAlertsFromZones();
    }

    notifyListeners();
  }

  void _syncCongestionAlertsFromZones() {
    final datasetKey = _activeDatasetId ?? 'live';
    final newAlerts = <VanetAlertItem>[];
    for (final z in _congestionZones) {
      if (!z.severity.isCongested) continue;
      final alertId = 'AI-$datasetKey-${z.id}';
      if (_dismissedAlertIds.contains(alertId)) continue;
      if (_alerts.any((a) => a.id == alertId)) continue;

      newAlerts.add(
        VanetAlertItem(
          id: alertId,
          title: '${z.severity.label} Congestion • ${z.roadName}',
          subtitle:
              '${z.vehicleCount} vehicles • Avg ${z.avgSpeedKmh.toStringAsFixed(0)} km/h • ${z.densityPerKm2.toStringAsFixed(0)} veh/km²',
          bannerTitle: '${z.severity.label} congestion zone detected',
          location: z.roadName,
          createdAt: DateTime.now(),
          vehicleId: '${z.vehicleCount} GPS probes',
          detailMessage: z.recommendation,
          pinLatLng: z.center,
          severity: VanetAlertSeverity.warning,
          showMapPreview: true,
          isAiCongestionAlert: true,
          zoneId: z.id,
          avgSpeedKmh: z.avgSpeedKmh,
          densityPerKm2: z.densityPerKm2,
          vehicleCount: z.vehicleCount,
          confidence: z.confidence,
          trafficSeverity: z.severity,
        ),
      );
    }

    if (newAlerts.isNotEmpty) {
      _alerts = [...newAlerts, ..._alerts];
      _selectedAlertIndex = 0;
      _addLog('AI Clustering generated ${newAlerts.length} congestion alert(s)');
    }
  }

  @override
  void dispose() {
    _replayTimer?.cancel();
    _mobileSampleTimer?.cancel();
    _authSub?.cancel();
    _reqSub?.cancel();
    _respSub?.cancel();
    _inviteSub?.cancel();
    _outgoingInviteSub?.cancel();
    _connSub?.cancel();
    _msgSub?.cancel();
    _gpsSub?.cancel();
    for (final sub in _peerLocationSubs.values) {
      sub.cancel();
    }
    super.dispose();
  }
}
