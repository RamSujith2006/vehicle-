import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

class ConnectionRecord {
  final String id;
  final String peerName;
  final String peerEmail;
  final String status; // 'pending_incoming', 'pending_outgoing', 'accepted'
  final bool peerSharingEnabled;
  final LatLng? peerLocation;
  final double peerHeadingDeg;
  final int peerSpeedKmh;

  const ConnectionRecord({
    required this.id,
    required this.peerName,
    required this.peerEmail,
    required this.status,
    this.peerSharingEnabled = false,
    this.peerLocation,
    this.peerHeadingDeg = 0,
    this.peerSpeedKmh = 0,
  });

  ConnectionRecord copyWith({
    String? peerName,
    String? status,
    bool? peerSharingEnabled,
    LatLng? peerLocation,
    bool clearPeerLocation = false,
    double? peerHeadingDeg,
    int? peerSpeedKmh,
  }) {
    return ConnectionRecord(
      id: id,
      peerName: peerName ?? this.peerName,
      peerEmail: peerEmail,
      status: status ?? this.status,
      peerSharingEnabled: peerSharingEnabled ?? this.peerSharingEnabled,
      peerLocation:
          clearPeerLocation ? null : (peerLocation ?? this.peerLocation),
      peerHeadingDeg: peerHeadingDeg ?? this.peerHeadingDeg,
      peerSpeedKmh: peerSpeedKmh ?? this.peerSpeedKmh,
    );
  }
}

class TrafficCheckRequest {
  final String id;
  final String fromName;
  final String fromEmail;
  final String toEmail;
  final String roadName;
  final LatLng location;
  final String status; // 'pending', 'yes_traffic', 'no_clear'
  final DateTime createdAt;

  const TrafficCheckRequest({
    required this.id,
    required this.fromName,
    required this.fromEmail,
    required this.toEmail,
    required this.roadName,
    required this.location,
    required this.status,
    required this.createdAt,
  });

  TrafficCheckRequest copyWith({String? status}) {
    return TrafficCheckRequest(
      id: id,
      fromName: fromName,
      fromEmail: fromEmail,
      toEmail: toEmail,
      roadName: roadName,
      location: location,
      status: status ?? this.status,
      createdAt: createdAt,
    );
  }
}

class FirebaseSyncService {
  static const String _databaseUrl =
      'https://vehicle-25ed0-default-rtdb.asia-southeast1.firebasedatabase.app';

  static const FirebaseOptions _webAndDefaultOptions = FirebaseOptions(
    apiKey: 'AIzaSyDJCjgrMKkqS1k4VT32JQNwFDrmD6PY2eY',
    appId: '1:794870210869:android:502e1dca03a6e562ecac7c',
    messagingSenderId: '794870210869',
    projectId: 'vehicle-25ed0',
    databaseURL: _databaseUrl,
    storageBucket: 'vehicle-25ed0.firebasestorage.app',
  );

  bool _firebaseReady = false;
  bool get firebaseReady => _firebaseReady;

  FirebaseAuth? get _auth => _firebaseReady ? FirebaseAuth.instance : null;
  FirebaseDatabase? get _db {
    if (!_firebaseReady) return null;
    try {
      return FirebaseDatabase.instanceFor(
        app: Firebase.app(),
        databaseURL: _databaseUrl,
      );
    } catch (_) {
      return null;
    }
  }

  /// Converts a Gmail/email address into a safe Firebase RTDB key.
  static String emailKey(String email) {
    final normalized = email.trim().toLowerCase();
    if (normalized.isEmpty) return 'unknown';
    return normalized
        .replaceAll('@', '_at_')
        .replaceAll('.', '_dot_')
        .replaceAll(RegExp(r'[^a-z0-9_-]'), '_');
  }

  Future<bool> initialize() async {
    try {
      if (Firebase.apps.isEmpty) {
        if (kIsWeb) {
          await Firebase.initializeApp(options: _webAndDefaultOptions);
        } else {
          await Firebase.initializeApp();
        }
      }
      _firebaseReady = Firebase.apps.isNotEmpty;
      if (_firebaseReady && kIsWeb && _auth != null) {
        try {
          await _auth!.setPersistence(Persistence.LOCAL);
        } catch (e) {
          debugPrint('Firebase auth persistence note: $e');
        }
        try {
          await _auth!.getRedirectResult();
        } catch (e) {
          debugPrint('Firebase redirect result note: $e');
        }
      }
    } catch (e) {
      debugPrint('Firebase init error: $e');
      _firebaseReady = false;
    }
    return _firebaseReady;
  }

  User? get currentUser => _auth?.currentUser;
  String? get currentUid => _auth?.currentUser?.uid;
  String? get currentEmail => _auth?.currentUser?.email;

  Stream<User?> authStateChanges() {
    if (!_firebaseReady || _auth == null) return const Stream<User?>.empty();
    return _auth!.authStateChanges();
  }

  Future<User?> waitForInitialUser() async {
    if (!_firebaseReady || _auth == null) return null;
    if (_auth!.currentUser != null) return _auth!.currentUser;
    try {
      return await _auth!.authStateChanges().first.timeout(
            const Duration(seconds: 3),
            onTimeout: () => _auth?.currentUser,
          );
    } catch (_) {
      return _auth?.currentUser;
    }
  }

  Future<Map<String, dynamic>?> fetchUserProfile(String uid) async {
    if (!_firebaseReady || _db == null) return null;
    try {
      final snap = await _db!.ref('users/$uid').get();
      if (snap.value is Map) {
        return Map<String, dynamic>.from(snap.value as Map);
      }
    } catch (_) {}
    return null;
  }

  Future<({bool success, String? uid, String message})> signInOrRegister({
    required String email,
    required String password,
    required String displayName,
    required bool isRegister,
  }) async {
    if (!_firebaseReady || _auth == null) {
      return (
        success: true,
        uid: 'local_${emailKey(email)}',
        message: 'Signed in locally (Firebase offline)',
      );
    }

    try {
      UserCredential cred;
      if (isRegister) {
        cred = await _auth!.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
        await cred.user?.updateDisplayName(displayName);
      } else {
        cred = await _auth!.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
      }

      final uid = cred.user?.uid;
      if (uid != null && _db != null) {
        await _db!.ref('users/$uid').update({
          'displayName': displayName,
          'email': email.trim().toLowerCase(),
          'emailKey': emailKey(email),
          'updatedAt': ServerValue.timestamp,
        });
      }

      return (success: true, uid: uid, message: 'Connected to Firebase');
    } on FirebaseAuthException catch (e) {
      return (
        success: false,
        uid: null,
        message: e.message ?? 'Authentication failed',
      );
    } catch (e) {
      return (success: false, uid: null, message: e.toString());
    }
  }

  Future<({bool success, String? uid, String? email, String? name, String message})>
      signInWithGoogle() async {
    if (!_firebaseReady || _auth == null) {
      return (
        success: true,
        uid: 'google_local_${DateTime.now().millisecondsSinceEpoch}',
        email: 'driver@gmail.com',
        name: 'Google Driver',
        message: 'Signed in locally',
      );
    }

    try {
      final provider = GoogleAuthProvider();
      provider.addScope('email');
      provider.addScope('profile');

      final UserCredential cred;
      if (kIsWeb) {
        try {
          cred = await _auth!.signInWithPopup(provider);
        } on FirebaseAuthException catch (e) {
          if (e.code == 'popup-blocked' ||
              e.code == 'operation-not-supported-in-this-environment') {
            await _auth!.signInWithRedirect(provider);
            return (
              success: false,
              uid: null,
              email: null,
              name: null,
              message: 'Redirecting to Google sign-in...',
            );
          }
          rethrow;
        }
      } else {
        cred = await _auth!.signInWithProvider(provider);
      }

      final user = cred.user;
      final uid = user?.uid;
      final email = (user?.email ?? '').trim().toLowerCase();
      final name = (user?.displayName?.trim().isNotEmpty ?? false)
          ? user!.displayName!.trim()
          : (email.isNotEmpty ? email.split('@').first : 'Google Driver');

      if (uid != null && _db != null && email.isNotEmpty) {
        await _db!.ref('users/$uid').update({
          'displayName': name,
          'email': email,
          'emailKey': emailKey(email),
          'provider': 'google',
          'updatedAt': ServerValue.timestamp,
        });
      }

      return (
        success: true,
        uid: uid,
        email: email,
        name: name,
        message: 'Signed in with Google',
      );
    } on FirebaseAuthException catch (e) {
      return (
        success: false,
        uid: null,
        email: null,
        name: null,
        message: e.message ?? 'Google sign-in failed',
      );
    } catch (e) {
      return (
        success: false,
        uid: null,
        email: null,
        name: null,
        message: e.toString(),
      );
    }
  }

  Future<void> signOut() async {
    if (_firebaseReady && _auth != null) {
      await _auth!.signOut();
    }
  }

  Future<void> publishLocation({
    required String uid,
    required String email,
    required String name,
    required LatLng position,
    required double headingDeg,
    required int speedKmh,
    required bool sharingEnabled,
    bool isOnline = true,
  }) async {
    if (!_firebaseReady || _db == null || email.trim().isEmpty) return;
    final key = emailKey(email);
    final ref = _db!.ref('locations/$key');

    if (isOnline && sharingEnabled) {
      // Automatically mark this device offline on Firebase server if connection drops / tab closes
      try {
        await ref.onDisconnect().update({
          'isOnline': false,
          'sharingEnabled': false,
          'updatedAt': ServerValue.timestamp,
        });
      } catch (_) {}
    } else {
      try {
        await ref.onDisconnect().cancel();
      } catch (_) {}
    }

    await ref.set({
      'uid': uid,
      'email': email.trim().toLowerCase(),
      'name': name,
      'lat': position.latitude,
      'lng': position.longitude,
      'heading': headingDeg,
      'speed': speedKmh,
      'sharingEnabled': sharingEnabled,
      'isOnline': isOnline,
      'updatedAt': ServerValue.timestamp,
    });
  }

  Stream<DatabaseEvent>? watchPeerLocation(String peerEmail) {
    if (!_firebaseReady || _db == null) return null;
    return _db!.ref('locations/${emailKey(peerEmail)}').onValue;
  }

  /// Watches all active app users so everyone using the app is automatically connected.
  Stream<DatabaseEvent>? watchAllLocations() {
    if (!_firebaseReady || _db == null) return null;
    return _db!.ref('locations').onValue;
  }

  Future<void> sendConnectionInvitation({
    required String fromEmail,
    required String fromName,
    required String toEmail,
    required String toName,
  }) async {
    if (!_firebaseReady || _db == null) return;
    final toKey = emailKey(toEmail);
    final fromKey = emailKey(fromEmail);
    await _db!.ref('invitations/$toKey/$fromKey').set({
      'fromEmail': fromEmail.trim().toLowerCase(),
      'fromName': fromName,
      'status': 'pending',
      'createdAt': ServerValue.timestamp,
    });
    await _db!.ref('outgoing_invitations/$fromKey/$toKey').set({
      'toEmail': toEmail.trim().toLowerCase(),
      'toName': toName,
      'status': 'pending',
      'createdAt': ServerValue.timestamp,
    });
  }

  Stream<DatabaseEvent>? watchIncomingInvitations(String myEmail) {
    if (!_firebaseReady || _db == null) return null;
    return _db!.ref('invitations/${emailKey(myEmail)}').onValue;
  }

  Stream<DatabaseEvent>? watchOutgoingInvitations(String myEmail) {
    if (!_firebaseReady || _db == null) return null;
    return _db!.ref('outgoing_invitations/${emailKey(myEmail)}').onValue;
  }

  Stream<DatabaseEvent>? watchConnections(String myEmail) {
    if (!_firebaseReady || _db == null) return null;
    return _db!.ref('connections/${emailKey(myEmail)}').onValue;
  }

  Future<void> respondToInvitation({
    required String myEmail,
    required String myName,
    required String peerEmail,
    required String peerName,
    required bool accept,
  }) async {
    if (!_firebaseReady || _db == null) return;
    final meKey = emailKey(myEmail);
    final peerKey = emailKey(peerEmail);
    await _db!.ref('invitations/$meKey/$peerKey').update({
      'status': accept ? 'accepted' : 'declined',
      'respondedAt': ServerValue.timestamp,
    });
    await _db!.ref('outgoing_invitations/$peerKey/$meKey').update({
      'status': accept ? 'accepted' : 'declined',
    });

    if (accept) {
      await _db!.ref('connections/$meKey/$peerKey').set({
        'peerEmail': peerEmail.trim().toLowerCase(),
        'peerName': peerName,
        'acceptedAt': ServerValue.timestamp,
      });
      await _db!.ref('connections/$peerKey/$meKey').set({
        'peerEmail': myEmail.trim().toLowerCase(),
        'peerName': myName,
        'acceptedAt': ServerValue.timestamp,
      });
    }
  }

  Future<void> removeConnection({
    required String myEmail,
    required String peerEmail,
  }) async {
    if (!_firebaseReady || _db == null) return;
    final meKey = emailKey(myEmail);
    final peerKey = emailKey(peerEmail);
    await _db!.ref('connections/$meKey/$peerKey').remove();
    await _db!.ref('connections/$peerKey/$meKey').remove();
    await _db!.ref('invitations/$meKey/$peerKey').remove();
    await _db!.ref('outgoing_invitations/$meKey/$peerKey').remove();
  }

  Future<void> sendTrafficCheckRequest(TrafficCheckRequest req) async {
    if (!_firebaseReady || _db == null) return;
    final toKey = emailKey(req.toEmail);
    await _db!.ref('traffic_requests/$toKey/${req.id}').set({
      'id': req.id,
      'fromName': req.fromName,
      'fromEmail': req.fromEmail.trim().toLowerCase(),
      'toEmail': req.toEmail.trim().toLowerCase(),
      'roadName': req.roadName,
      'lat': req.location.latitude,
      'lng': req.location.longitude,
      'status': req.status,
      'createdAt': ServerValue.timestamp,
    });
  }

  Future<void> answerTrafficCheckRequest({
    required String myEmail,
    required String myName,
    required String fromEmail,
    required String requestId,
    required String roadName,
    required LatLng location,
    required bool hasTraffic,
  }) async {
    if (!_firebaseReady || _db == null) return;
    final meKey = emailKey(myEmail);
    final fromKey = emailKey(fromEmail);
    final status = hasTraffic ? 'yes_traffic' : 'no_clear';
    await _db!.ref('traffic_requests/$meKey/$requestId').update({
      'status': status,
    });
    await _db!.ref('traffic_responses/$fromKey/$requestId').set({
      'requestId': requestId,
      'fromEmail': myEmail.trim().toLowerCase(),
      'fromName': myName,
      'roadName': roadName,
      'lat': location.latitude,
      'lng': location.longitude,
      'status': status,
      'respondedAt': ServerValue.timestamp,
    });
  }

  Future<void> sendEncryptedMessage({
    required String toEmail,
    required String fromEmail,
    required String fromName,
    required String messageId,
    required String encryptedPayload,
    required String keyId,
  }) async {
    if (!_firebaseReady || _db == null) return;
    await _db!.ref('messages/${emailKey(toEmail)}/$messageId').set({
      'messageId': messageId,
      'fromEmail': fromEmail.trim().toLowerCase(),
      'fromName': fromName,
      'encryptedPayload': encryptedPayload,
      'keyId': keyId,
      'sentAt': ServerValue.timestamp,
    });
  }

  Stream<DatabaseEvent>? watchTrafficRequests(String myEmail) {
    if (!_firebaseReady || _db == null) return null;
    return _db!.ref('traffic_requests/${emailKey(myEmail)}').onValue;
  }

  Stream<DatabaseEvent>? watchTrafficResponses(String myEmail) {
    if (!_firebaseReady || _db == null) return null;
    return _db!.ref('traffic_responses/${emailKey(myEmail)}').onValue;
  }

  Stream<DatabaseEvent>? watchIncomingMessages(String myEmail) {
    if (!_firebaseReady || _db == null) return null;
    return _db!.ref('messages/${emailKey(myEmail)}').onValue;
  }

  Future<void> deleteTrafficResponse({
    required String myEmail,
    required String requestId,
  }) async {
    if (!_firebaseReady || _db == null || myEmail.trim().isEmpty) return;
    await _db!
        .ref('traffic_responses/${emailKey(myEmail)}/$requestId')
        .remove();
  }

  Future<void> clearTrafficResponses(String myEmail) async {
    if (!_firebaseReady || _db == null || myEmail.trim().isEmpty) return;
    await _db!.ref('traffic_responses/${emailKey(myEmail)}').remove();
  }

  Future<void> deleteIncomingMessage({
    required String myEmail,
    required String messageId,
  }) async {
    if (!_firebaseReady || _db == null || myEmail.trim().isEmpty) return;
    await _db!.ref('messages/${emailKey(myEmail)}/$messageId').remove();
  }

  Future<void> clearIncomingMessages(String myEmail) async {
    if (!_firebaseReady || _db == null || myEmail.trim().isEmpty) return;
    await _db!.ref('messages/${emailKey(myEmail)}').remove();
  }

  /// Checks/requests background location permission on native mobile platforms.
  Future<LocationPermission> ensureLocationPermission() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      return perm;
    } catch (_) {
      return LocationPermission.unableToDetermine;
    }
  }

  Future<bool> openAppLocationSettings() async {
    try {
      return await Geolocator.openAppSettings();
    } catch (_) {
      return false;
    }
  }

  Stream<Position>? getDeviceGpsStream() {
    try {
      LocationSettings settings;
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        settings = AndroidSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 5,
          intervalDuration: const Duration(seconds: 5),
          foregroundNotificationConfig: const ForegroundNotificationConfig(
            notificationTitle: 'VANET LiveTrack Active',
            notificationText:
                'Monitoring real road GPS & V2V security in the background',
            enableWakeLock: true,
            setOngoing: true,
          ),
        );
      } else if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        settings = AppleSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 5,
          allowBackgroundLocationUpdates: true,
          showBackgroundLocationIndicator: true,
          pauseLocationUpdatesAutomatically: false,
        );
      } else {
        settings = const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 5,
        );
      }

      return Geolocator.getPositionStream(locationSettings: settings);
    } catch (_) {
      return null;
    }
  }
}
