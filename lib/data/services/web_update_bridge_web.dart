import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'package:web/web.dart' as web;

String? getBootedBuildVersion() {
  try {
    final value = web.window.getProperty('__HAUJZO_BUILD_VERSION__'.toJS);
    if (value.isUndefinedOrNull) return null;
    final str = (value as JSString).toDart.trim();
    return str.isEmpty ? null : str;
  } catch (_) {
    return null;
  }
}

Future<String?> fetchFreshText(String relativePath) async {
  try {
    final resolvedUrl =
        Uri.parse(web.document.baseURI).resolve(relativePath).toString();
    final init = web.RequestInit(cache: 'no-store');
    final response = await web.window.fetch(resolvedUrl.toJS, init).toDart;
    if (!response.ok) return null;
    final text = await response.text().toDart;
    return text.toDart;
  } catch (_) {
    return null;
  }
}

Future<void> clearLegacyCachesAndReload() async {
  try {
    final swContainer = web.window.navigator.serviceWorker;
    final registrations = await swContainer.getRegistrations().toDart;
    for (final reg in registrations.toDart) {
      final activeUrl = reg.active?.scriptURL ?? '';
      final waitingUrl = reg.waiting?.scriptURL ?? '';
      final installingUrl = reg.installing?.scriptURL ?? '';
      final swUrl = activeUrl.isNotEmpty
          ? activeUrl
          : (waitingUrl.isNotEmpty ? waitingUrl : installingUrl);
      if (!swUrl.contains('firebase-messaging-sw.js')) {
        await reg.unregister().toDart;
      }
    }
  } catch (_) {}

  try {
    final keys = await web.window.caches.keys().toDart;
    for (final key in keys.toDart) {
      final keyStr = key.toDart;
      if (!keyStr.toLowerCase().contains('firebase')) {
        await web.window.caches.delete(keyStr).toDart;
      }
    }
  } catch (_) {}

  try {
    web.window.location.reload();
  } catch (_) {}
}

void Function()? registerVisibilityAndFocusListeners(void Function() onWake) {
  final visibilityListener = ((web.Event _) {
    if (web.document.visibilityState == 'visible') {
      onWake();
    }
  }).toJS;

  final focusListener = ((web.Event _) {
    onWake();
  }).toJS;

  web.document.addEventListener('visibilitychange', visibilityListener);
  web.window.addEventListener('focus', focusListener);

  return () {
    web.document.removeEventListener('visibilitychange', visibilityListener);
    web.window.removeEventListener('focus', focusListener);
  };
}
