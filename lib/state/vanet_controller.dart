import 'dart:async';
import 'dart:math' as math;
import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../models/vanet_data.dart';
import '../services/authentication_service.dart';
import '../services/background_runner_service.dart';
import '../services/data_collection_service.dart';
import '../services/firebase_sync_service.dart';
import '../services/key_generation_service.dart';
import '../services/key_retrieval_service.dart';
import '../services/message_service.dart';
import '../services/real_location_service.dart';
import '../services/vanet_security_pipeline_service.dart';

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
  VanetController({bool skipFirebaseInit = false})
      : _skipFirebaseInit = skipFirebaseInit {
    _keyService = KeyGenerationService();
    _authService = AuthenticationService(keyService: _keyService);
    _keyRetrievalService = KeyRetrievalService(keyService: _keyService);
    _runPipelineInternal(forceHighThreat: false);

    if (skipFirebaseInit) {
      _isCheckingSession = false;
    } else {
      _initFirebaseAndLocation();
    }
  }

  final bool _skipFirebaseInit;
  final DataCollectionService _dataService = DataCollectionService();
  final VanetSecurityPipelineService _pipelineService =
      VanetSecurityPipelineService();
  late final KeyGenerationService _keyService;
  late final AuthenticationService _authService;
  late final KeyRetrievalService _keyRetrievalService;
  final MessageService _messageService = MessageService();
  final FirebaseSyncService _firebaseSync = FirebaseSyncService();
  final RealLocationService _realLocationService = RealLocationService();

  StreamSubscription<DatabaseEvent>? _reqSub;
  StreamSubscription<DatabaseEvent>? _respSub;
  StreamSubscription<DatabaseEvent>? _inviteSub;
  StreamSubscription<DatabaseEvent>? _outgoingInviteSub;
  StreamSubscription<DatabaseEvent>? _connSub;
  StreamSubscription<DatabaseEvent>? _msgSub;
  final Map<String, StreamSubscription<DatabaseEvent>> _peerLocationSubs = {};
  StreamSubscription<dynamic>? _gpsSub;
  StreamSubscription<User?>? _authSub;
  Timer? _bgHeartbeatTimer;

  // User session (Gmail / Google)
  bool _isCheckingSession = true;
  bool _isLoggedIn = false;
  String _uid = '';
  String _userName = '';
  String _userEmail = '';
  bool _locationSharingEnabled = true;

  // Real Map & OpenStreetMap Road Data
  LatLng _mapCenter = const LatLng(13.0827, 80.2707);
  LatLng? _userGpsLocation;
  double _userHeadingRad = 0.0;
  int _userSpeedKmh = 0;
  double _prevSpeedKmh = 0.0;
  DateTime _prevSpeedAt = DateTime.now();
  double _accelerationMs2 = 0.0;
  bool _brakeActivated = false;
  String _emergencyMessage = 'None';
  int _userPacketsSent = 0;
  int _successfulMessages = 10;
  int _failedMessages = 0;
  int _anomalousPackets = 0;

  List<LatLng> _primaryRoute = const [];
  List<LatLng> _secondaryRoute = const [];
  List<RealRoadSegment> _realRoads = const [];
  String? _selectedRoadId;
  String _primaryRoadName = 'Locating road...';
  String _currentAreaLabel = 'Locating real road...';
  bool _locatingGps = false;
  bool _hasResolvedRealLocation = false;

  bool _satelliteView = true;
  bool _useGoogleMaps = false;
  bool _trafficLayerEnabled = true;
  bool _followSelectedVehicle = false;
  bool _showVehicleInspector = false;
  double _zoomLevel = 16.5;
  int _selectedVehicleIndex = 0;
  int _selectedAlertIndex = 0;

  // Background Execution State
  bool _backgroundMonitoringEnabled = true;
  bool _isAppInBackground = false;
  bool _wakeLockActive = false;
  int _backgroundCycleCount = 0;
  DateTime? _lastBackgroundTick;

  // VANET Security Pipeline State (matches uploaded architecture diagram)
  bool _isMonitoring = true;
  int _activeMessages = 0;
  late VanetPipelineSnapshot _pipeline;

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
    _syncBackgroundRunner();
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
    _syncBackgroundRunner();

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

  void _runPipelineInternal({
    bool forceHighThreat = false,
  }) {
    final pos = _userGpsLocation ?? _mapCenter;
    final hasCongestionAlert = _alerts.any(
      (a) => a.severity == VanetAlertSeverity.warning,
    );
    final trafficInfo = hasCongestionAlert
        ? 'Congestion ahead'
        : (_userSpeedKmh > 0 && _userSpeedKmh < 15
            ? 'Slow moving'
            : 'Clear road');

    final telemetry = VehicleTelemetryRecord(
      vehicleId: _userEmail.isEmpty ? 'VEH001' : _userEmail.split('@').first.toUpperCase(),
      speedKmh: _userSpeedKmh.toDouble(),
      accelerationMs2: _accelerationMs2,
      brakeActivated: _brakeActivated,
      trafficInfo: trafficInfo,
      emergencyMessage: _emergencyMessage,
      timestamp: DateTime.now(),
      latitude: pos.latitude,
      longitude: pos.longitude,
      roadName: _primaryRoadName,
    );

    _pipeline = _pipelineService.executePipeline(
      telemetry: telemetry,
      totalPackets: math.max(10, _dataService.totalPackets + _userPacketsSent + 10),
      successfulMessages: _successfulMessages,
      failedMessages: _failedMessages,
      anomalousPackets: _anomalousPackets,
      emergencyActive: _emergencyMessage != 'None',
      forceHighThreatTest: forceHighThreat,
    );
  }

  // ==================== Background Execution ====================

  void onAppLifecycleChanged(AppLifecycleState state) {
    final inBg = state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden;
    if (_isAppInBackground != inBg) {
      _isAppInBackground = inBg;
      _addLog(
        inBg
            ? 'App moved to background — keeping GPS & VANET monitoring active'
            : 'App returned to foreground',
      );
      if (inBg && _backgroundMonitoringEnabled && _isMonitoring) {
        _performBackgroundTick();
      }
      notifyListeners();
    }
  }

  void toggleBackgroundMonitoring() {
    _backgroundMonitoringEnabled = !_backgroundMonitoringEnabled;
    _addLog(
      _backgroundMonitoringEnabled
          ? 'Background monitoring ENABLED (GPS + V2V + Pipeline)'
          : 'Background monitoring paused',
    );
    _syncBackgroundRunner();
    notifyListeners();
  }

  void _syncBackgroundRunner() {
    _bgHeartbeatTimer?.cancel();
    BackgroundRunnerService.stop();

    if (_skipFirebaseInit || !_backgroundMonitoringEnabled || !_isMonitoring) {
      if (_wakeLockActive) {
        _wakeLockActive = false;
        unawaited(BackgroundRunnerService.releaseWakeLock());
      }
      return;
    }

    // Start dedicated Web Worker on web so ticks stay active when tab is minimized
    BackgroundRunnerService.start(
      intervalMs: 12000,
      onTick: _performBackgroundTick,
    );

    // Request Screen Wake Lock where supported (helps mobile & PWA keep tracking)
    unawaited(
      BackgroundRunnerService.requestWakeLock().then((granted) {
        if (_wakeLockActive != granted) {
          _wakeLockActive = granted;
          notifyListeners();
        }
      }),
    );

    // Native / fallback periodic heartbeat (keeps Android/iOS/Desktop alive)
    _bgHeartbeatTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _performBackgroundTick(),
    );
  }

  void _performBackgroundTick() {
    if (!_backgroundMonitoringEnabled || !_isMonitoring) return;
    _backgroundCycleCount++;
    _lastBackgroundTick = DateTime.now();

    if (_isLoggedIn) {
      _publishSelfLocation();
    }
    _runPipelineInternal();
    _addLog(
      'Background sync #$_backgroundCycleCount • ${_pipeline.authAlgorithmLabel} (${_pipeline.telemetry.roadName})',
    );
    notifyListeners();
  }

  // ==================== Getters ====================

  List<RealVehicleNode> get vehicles {
    final selfPos = _userGpsLocation ?? _mapCenter;
    final list = <RealVehicleNode>[
      RealVehicleNode(
        id: _userEmail.isEmpty ? 'VEH001' : _userEmail,
        name: _userName.isEmpty ? 'Your Vehicle' : '$_userName (You)',
        email: _userEmail,
        isSelf: true,
        position: selfPos,
        headingRad: _userHeadingRad,
        speedKmh: _userSpeedKmh,
        bodyColor: const Color(0xFF1D4ED8),
        isTrusted: true,
        trustScore: _pipeline.trust.overallScore,
        authMethod: _pipeline.authMethod,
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

  bool get firebaseReady => _firebaseSync.firebaseReady;
  bool get isCheckingSession => _isCheckingSession;
  bool get isLoggedIn => _isLoggedIn;
  String get userName => _userName;
  String get userEmail => _userEmail;
  bool get locationSharingEnabled => _locationSharingEnabled;
  bool get useGoogleMaps => _useGoogleMaps;
  bool get trafficLayerEnabled => _trafficLayerEnabled;

  LatLng get mapCenter => _mapCenter;
  LatLng? get userGpsLocation => _userGpsLocation;
  List<LatLng> get primaryRoute => _primaryRoute;
  List<LatLng> get secondaryRoute => _secondaryRoute;
  List<RealRoadSegment> get realRoads => _realRoads;
  String? get selectedRoadId => _selectedRoadId;
  RealRoadSegment? get selectedRoad {
    if (_selectedRoadId == null) return null;
    for (final r in _realRoads) {
      if (r.id == _selectedRoadId) return r;
    }
    return null;
  }

  String get currentAreaLabel => _currentAreaLabel;
  String get primaryRoadName => _primaryRoadName;
  bool get locatingGps => _locatingGps;
  bool get hasResolvedRealLocation => _hasResolvedRealLocation;

  bool get backgroundMonitoringEnabled => _backgroundMonitoringEnabled;
  bool get isAppInBackground => _isAppInBackground;
  bool get wakeLockActive => _wakeLockActive;
  int get backgroundCycleCount => _backgroundCycleCount;
  DateTime? get lastBackgroundTick => _lastBackgroundTick;

  VanetPipelineSnapshot get pipeline => _pipeline;
  double get trustScore => _pipeline.trust.overallScore;
  ThreatLevel get threatLevel => _pipeline.threatLevel;
  AuthMethod get authMethod => _pipeline.authMethod;
  String get sessionKeyPreview =>
      '${_pipeline.selectedSessionKey.substring(0, 8).toLowerCase()}******';
  String get fullSessionKey => _pipeline.selectedSessionKey;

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
    if (_logs.length > 40) {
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
      _runPipelineInternal();
      _syncBackgroundRunner();
      notifyListeners();
      if (!_hasResolvedRealLocation) {
        unawaited(refreshRealLocation());
      } else {
        _publishSelfLocation();
      }
    }

    return (success: res.success, message: res.message);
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

    // 2. Watch incoming invitations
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

    // 4. Stream REAL device GPS continuously (foreground + background service!)
    _publishSelfLocation();
    _gpsSub = _firebaseSync.getDeviceGpsStream()?.listen((pos) {
      final now = DateTime.now();
      final speedKmh = (pos.speed * 3.6).clamp(0.0, 180.0);
      final dtSec =
          math.max(0.5, now.difference(_prevSpeedAt).inMilliseconds / 1000.0);
      _accelerationMs2 = ((speedKmh - _prevSpeedKmh) / 3.6) / dtSec;
      _brakeActivated = _accelerationMs2 <= -1.8;
      if (_brakeActivated) {
        _emergencyMessage = 'Hard braking detected';
      } else if (_emergencyMessage == 'Hard braking detected') {
        _emergencyMessage = 'None';
      }
      _prevSpeedKmh = speedKmh;
      _prevSpeedAt = now;

      _userGpsLocation = LatLng(pos.latitude, pos.longitude);
      _userSpeedKmh = speedKmh.round();
      _userHeadingRad = pos.heading * math.pi / 180.0;
      _runPipelineInternal();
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

    // 6. Watch YES / NO answers from peers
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
          _successfulMessages++;
          _runPipelineInternal();
          _addLog(
            'Decrypted V2V message from $fromName: ${dec.decryptedContent ?? "Encrypted"}',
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
      }
      notifyListeners();
    });

    if (sub != null) {
      _peerLocationSubs[normKey] = sub;
    }
  }

  Future<void> signOut() async {
    _bgHeartbeatTimer?.cancel();
    BackgroundRunnerService.stop();
    unawaited(BackgroundRunnerService.releaseWakeLock());
    _wakeLockActive = false;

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
    _selectedRoadId = null;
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

  void selectRealRoad(RealRoadSegment road) {
    _selectedRoadId = road.id;
    _primaryRoadName = road.name;
    if (road.lats.isNotEmpty) {
      final mid = road.lats.length ~/ 2;
      _mapCenter = LatLng(road.lats[mid], road.lngs[mid]);
      _zoomLevel = 16.8;
    }
    _runPipelineInternal();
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
        _realRoads = network.realRoads;
        _primaryRoadName = network.primaryRoadName;
        _currentAreaLabel =
            '${network.primaryRoadName} • ${network.areaLabel}';
        _addLog(
          'Real road data loaded: ${_realRoads.length} named road(s) around $_currentAreaLabel',
        );
      } else {
        _currentAreaLabel = resolved.city ?? 'Live Map';
        _primaryRoadName = resolved.city ?? 'Live GPS Road';
        _addLog(
          'GPS locked: ${resolved.position.latitude.toStringAsFixed(4)}, ${resolved.position.longitude.toStringAsFixed(4)}',
        );
      }
      _hasResolvedRealLocation = true;
      _runPipelineInternal();
      _publishSelfLocation();
    } finally {
      _locatingGps = false;
      notifyListeners();
    }
  }

  /// Triggers a live security pipeline run (Low or High threat test mode).
  void runSecurityCheck({bool simulateHighThreat = false}) {
    if (simulateHighThreat) {
      _emergencyMessage = 'Accident ahead';
      _brakeActivated = true;
      _anomalousPackets = 2;
      _failedMessages = 2;
    } else {
      _emergencyMessage = 'None';
      _brakeActivated = false;
      _anomalousPackets = 0;
      _failedMessages = 0;
    }
    _runPipelineInternal(forceHighThreat: simulateHighThreat);
    _addLog(
      'Pipeline executed: ${_pipeline.isHighThreat ? "HIGH THREAT" : "LOW THREAT"} '
      '(T=${_pipeline.threatScore.toStringAsFixed(2)}) → ${_pipeline.authAlgorithmLabel}',
    );
    notifyListeners();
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
    _runPipelineInternal();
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
    _syncBackgroundRunner();
    _addLog(_isMonitoring ? 'Monitoring active' : 'Monitoring paused');
    notifyListeners();
  }

  Future<String> sendEncryptedBeacon(int vehicleIndex) async {
    final v = vehicles[vehicleIndex];
    final selfId = _userEmail.isEmpty ? 'VEH001' : _userEmail;
    final auth = _authService.authenticate(
      vehicleId: selfId,
      method: _pipeline.authMethod,
    );
    final key = _keyService.generateKey(method: _pipeline.authMethod);
    _keyRetrievalService.retrieveKey(
      sessionId: auth.sessionId ?? 'sess_live',
      keyId: key.keyId,
      vehicleId: selfId,
    );

    final recipient = v.isSelf
        ? (_connections.where((c) => c.status == 'accepted').isNotEmpty
            ? _connections.firstWhere((c) => c.status == 'accepted').peerEmail
            : _userEmail)
        : v.email;

    _dataService.collectData(
      sourceVehicleId: selfId,
      destinationVehicleId: recipient,
      payload: {'speed': _userSpeedKmh, 'road': _primaryRoadName},
    );

    final msg = _messageService.encryptMessage(
      messageId: 'MSG-${DateTime.now().millisecondsSinceEpoch}',
      content:
          '${_pipeline.authAlgorithmLabel} OK ($_primaryRoadName, $_userSpeedKmh km/h)',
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
    _successfulMessages++;
    _runPipelineInternal();
    _addLog(
      'Sent via ${_pipeline.authAlgorithmLabel} to $recipient (${msg.messageId})',
    );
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
      detailMessage:
          'Verified via Hybrid FrodoKEM-AEGIS-256X check by $_userName.',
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
    _runPipelineInternal();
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
    _runPipelineInternal();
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

  @override
  void dispose() {
    _bgHeartbeatTimer?.cancel();
    BackgroundRunnerService.stop();
    unawaited(BackgroundRunnerService.releaseWakeLock());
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
