import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

bool _isNotificationSupported() {
  try {
    return web.window.hasProperty('Notification'.toJS).toDart &&
        web.window.isSecureContext;
  } catch (_) {
    return false;
  }
}

Future<String> getWebNotificationPermission() async {
  if (!_isNotificationSupported()) return 'unsupported';
  try {
    return web.Notification.permission;
  } catch (_) {
    return 'unsupported';
  }
}

Future<String> requestWebNotificationPermission() async {
  if (!_isNotificationSupported()) return 'unsupported';
  try {
    final result = await web.Notification.requestPermission().toDart;
    return result.toDart;
  } catch (e) {
    if (kDebugMode) {
      debugPrint('[WEB NOTIF] Permission request failed: $e');
    }
    return 'denied';
  }
}

bool showWebBrowserNotification({
  required String title,
  required String body,
  String iconUrl = 'icons/Icon-192.png',
  String badgeUrl = 'icons/Icon-192.png',
  String? tag,
  void Function()? onClick,
}) {
  if (!_isNotificationSupported()) return false;
  try {
    if (web.Notification.permission != 'granted') return false;

    final options = web.NotificationOptions(
      body: body,
      icon: iconUrl,
      badge: badgeUrl,
      tag: tag ?? 'haujzo-pro-alert',
    );

    final notification = web.Notification(title, options);
    notification.onclick = ((web.Event _) {
      try {
        web.window.focus();
      } catch (_) {}
      notification.close();
      onClick?.call();
    }).toJS;

    return true;
  } catch (e) {
    if (kDebugMode) {
      debugPrint('[WEB NOTIF] Browser notification display error: $e');
    }
    return false;
  }
}

void updateWebDocumentTitle(int unreadCount) {
  try {
    web.document.title =
        unreadCount > 0 ? '($unreadCount) Haujzo Pro' : 'Haujzo Pro';
  } catch (_) {}
}

Future<void> registerWebMessagingServiceWorker() async {
  try {
    final swContainer = web.window.navigator.serviceWorker;
    await swContainer.register('firebase-messaging-sw.js'.toJS).toDart;
  } catch (e) {
    if (kDebugMode) {
      debugPrint('[WEB SW] firebase-messaging-sw.js registration skipped: $e');
    }
  }
}
