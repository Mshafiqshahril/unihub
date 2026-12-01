import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'chat.dart';
import 'mycircle.dart';

// ============================================================
// PUSH NOTIFICATIONS (FCM) — mesej baru
// ------------------------------------------------------------
// Dua jenis (dihantar oleh Cloud Functions):
//   circle_message  : group chat circle  (notifyCircleMessage)
//   private_message : chat peribadi A->B (notifyChatMessage)
// - App ditutup / di background : Android papar notif sendiri.
// - App terbuka                 : kita papar guna local notification,
//   KECUALI user sedang buka chat yang sama.
// - Tekan notif                 : buka terus chat tu.
// - Token phone disimpan dalam users/{uid}.fcmTokens
// ============================================================
class PushNotifications {
  PushNotifications._();

  /// Dipasang pada MaterialApp supaya boleh buka page dari notif.
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  /// Circle yang sedang dibuka (jangan papar notif untuk circle ni).
  static String? activeCircleId;

  /// Chat peribadi yang sedang dibuka (jangan papar notif untuk chat ni).
  static String? activeChatId;

  static const _knownTypes = {'circle_message', 'private_message'};

  /// ID chat (circle atau peribadi) yang notif ni rujuk.
  static String? _chatKeyOf(Map<String, dynamic> data) {
    switch (data['type']) {
      case 'circle_message':
        return data['circleId']?.toString();
      case 'private_message':
        return data['chatId']?.toString();
    }
    return null;
  }

  /// True kalau user sedang buka chat yang notif ni rujuk.
  static bool _isViewing(Map<String, dynamic> data) {
    final key = _chatKeyOf(data);
    if (key == null) return false;
    return data['type'] == 'circle_message'
        ? key == activeCircleId
        : key == activeChatId;
  }

  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    'mycircle_messages', // mesti sama dengan channelId dalam Cloud Function
    'MyCircle messages',
    description: 'Mesej baru dalam circle anda',
    importance: Importance.high,
  );

  static const String _smallIcon = 'ic_stat_unihub';

  /// Android FCM papar notif dengan id 0 + tag (chatId/circleId).
  static const int _notifId = 0;

  /// Padam notif di status bar untuk chat/circle ni (contohnya bila user
  /// buka chat tu terus dari app). Ini juga buang badge pada icon app.
  static Future<void> clearNotificationsFor(String chatKey) async {
    try {
      await _local.cancel(id: _notifId, tag: chatKey);
    } catch (e) {
      debugPrint('Push clear error: $e');
    }
  }

  static final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();
  static final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  static bool _initialized = false;
  static bool _homeReady = false;
  static Map<String, dynamic>? _pendingOpen;
  static StreamSubscription<String>? _tokenRefreshSub;

  // ==================== INIT ====================
  static Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    try {
      await _local.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings(_smallIcon),
        ),
        onDidReceiveNotificationResponse: (response) {
          final payload = response.payload;
          if (payload == null) return;
          _handleOpen(Map<String, dynamic>.from(jsonDecode(payload)));
        },
      );

      await _local
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(_channel);

      // App terbuka -> papar sendiri
      FirebaseMessaging.onMessage.listen(_showForeground);

      // App di background -> user tekan notif
      FirebaseMessaging.onMessageOpenedApp
          .listen((message) => _handleOpen(message.data));

      // App ditutup sepenuhnya -> dibuka melalui notif
      final initial = await _messaging.getInitialMessage();
      if (initial != null) _handleOpen(initial.data);

      final launch = await _local.getNotificationAppLaunchDetails();
      final launchPayload = launch?.notificationResponse?.payload;
      if (launch?.didNotificationLaunchApp == true && launchPayload != null) {
        _handleOpen(Map<String, dynamic>.from(jsonDecode(launchPayload)));
      }
    } catch (e) {
      debugPrint('Push init error: $e');
    }
  }

  // ==================== LOGIN / LOGOUT ====================

  /// Dipanggil bila homepage muncul (user dah login & verified).
  static Future<void> onHomeReady(String uid) async {
    _homeReady = true;
    await _registerToken(uid);

    final pending = _pendingOpen;
    _pendingOpen = null;
    if (pending != null) _openChat(pending);
  }

  /// Dipanggil bila AuthGate kesan user dah logout.
  static void onLoggedOut() {
    _homeReady = false;
  }

  /// Panggil SEBELUM FirebaseAuth.signOut() supaya phone ni
  /// tak terima notif akaun lama lagi.
  static Future<void> unregisterToken() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    await _tokenRefreshSub?.cancel();
    _tokenRefreshSub = null;

    // Buang semua notif akaun ni dari status bar (& badge icon app)
    try {
      await _local.cancelAll();
    } catch (_) {}

    if (uid == null) return;

    try {
      final token = await _messaging.getToken();
      if (token != null) {
        await FirebaseFirestore.instance.collection('users').doc(uid).set({
          'fcmTokens': FieldValue.arrayRemove([token]),
        }, SetOptions(merge: true));
      }
      await _messaging.deleteToken();
    } catch (e) {
      debugPrint('Push unregister error: $e');
    }
  }

  static Future<void> _registerToken(String uid) async {
    try {
      final settings = await _messaging.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        debugPrint('User tolak izin notifikasi');
        return;
      }

      final token = await _messaging.getToken();
      if (token != null) await _saveToken(uid, token);

      await _tokenRefreshSub?.cancel();
      _tokenRefreshSub = _messaging.onTokenRefresh.listen((newToken) {
        final current = FirebaseAuth.instance.currentUser?.uid;
        if (current != null) _saveToken(current, newToken);
      });
    } catch (e) {
      debugPrint('Push register error: $e');
    }
  }

  static Future<void> _saveToken(String uid, String token) {
    return FirebaseFirestore.instance.collection('users').doc(uid).set({
      'fcmTokens': FieldValue.arrayUnion([token]),
    }, SetOptions(merge: true));
  }

  // ==================== PAPAR & BUKA NOTIF ====================

  static Future<void> _showForeground(RemoteMessage message) async {
    final data = message.data;
    if (!_knownTypes.contains(data['type'])) return;

    final key = _chatKeyOf(data);
    if (key == null || _isViewing(data)) return;

    final title = message.notification?.title ??
        data['circleName'] ??
        data['senderName'] ??
        'UniHub';
    final body = message.notification?.body ?? 'New message';

    try {
      await _local.show(
        // id 0 + tag = chatId: sama macam notif FCM (Cloud Function),
        // jadi satu notif untuk setiap chat & senang dipadam
        id: _notifId,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channel.id,
            _channel.name,
            channelDescription: _channel.description,
            importance: Importance.high,
            priority: Priority.high,
            icon: _smallIcon,
            color: const Color(0xFF0288D1),
            tag: key,
          ),
        ),
        payload: jsonEncode(data),
      );
    } catch (e) {
      debugPrint('Push show error: $e');
    }
  }

  static void _handleOpen(Map<String, dynamic> data) {
    if (!_knownTypes.contains(data['type'])) return;
    if (!_homeReady) {
      // Tunggu splash & login siap dulu
      _pendingOpen = data;
      return;
    }
    _openChat(data);
  }

  static void _openChat(Map<String, dynamic> data) {
    final key = _chatKeyOf(data);
    if (key == null || _isViewing(data)) return;

    final Widget page;
    if (data['type'] == 'circle_message') {
      page = CircleRoomChatPage(
        roomId: key,
        roomName: data['circleName']?.toString() ?? 'Circle',
      );
    } else {
      final photo = data['senderPhoto']?.toString() ?? '';
      final productId = data['productId']?.toString() ?? '';
      page = ChatRoomPage(
        chatId: key,
        otherUserId: data['senderId']?.toString() ?? '',
        otherUserName: data['senderName']?.toString() ?? 'User',
        otherUserPhoto: photo.isEmpty ? null : photo,
        productId: productId.isEmpty ? null : productId,
      );
    }

    navigatorKey.currentState?.push(MaterialPageRoute(builder: (_) => page));
  }
}
