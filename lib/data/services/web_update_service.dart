import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import 'web_update_bridge_stub.dart'
    if (dart.library.js_interop) 'web_update_bridge_web.dart' as web_bridge;

/// Monitors deployed web artifacts (`version.json` and `flutter_bootstrap.js`)
/// so any new web deployment is detected quickly in already-open browser tabs.
class WebUpdateService extends GetxService {
  static WebUpdateService get instance => Get.find();

  static const Duration _pollInterval = Duration(seconds: 45);
  static const Duration _focusDebounce = Duration(seconds: 12);
  static const Duration _dismissCooldown = Duration(minutes: 3);
  static const int _autoReloadSeconds = 10;

  final RxBool isUpdateAvailable = false.obs;
  final RxBool isBannerDismissed = false.obs;
  final RxBool isReloading = false.obs;
  final RxInt countdownSeconds = _autoReloadSeconds.obs;
  final RxString latestVersionLabel = ''.obs;

  String? _baselineSignature;
  DateTime? _lastCheckAt;
  bool _isChecking = false;

  Timer? _pollTimer;
  Timer? _countdownTimer;
  Timer? _reminderTimer;
  void Function()? _disposeListeners;

  @override
  void onInit() {
    super.onInit();
    if (!kIsWeb || kDebugMode) return;

    _initializeWatcher();
  }

  @override
  void onClose() {
    _pollTimer?.cancel();
    _countdownTimer?.cancel();
    _reminderTimer?.cancel();
    _disposeListeners?.call();
    super.onClose();
  }

  Future<void> _initializeWatcher() async {
    // Capture the currently running build signature shortly after boot.
    final snapshot = await _fetchServerSnapshot();
    _baselineSignature = snapshot?.signature ?? web_bridge.getBootedBuildVersion();

    _disposeListeners = web_bridge.registerVisibilityAndFocusListeners(() {
      _checkWithDebounce();
    });

    _pollTimer = Timer.periodic(_pollInterval, (_) {
      checkForUpdate();
    });
  }

  void _checkWithDebounce() {
    final now = DateTime.now();
    if (_lastCheckAt != null && now.difference(_lastCheckAt!) < _focusDebounce) {
      return;
    }
    checkForUpdate();
  }

  Future<void> checkForUpdate() async {
    if (!kIsWeb || kDebugMode || _isChecking || isReloading.value) return;
    _isChecking = true;
    _lastCheckAt = DateTime.now();

    try {
      final snapshot = await _fetchServerSnapshot();
      if (snapshot == null || snapshot.signature.isEmpty) return;

      if (_baselineSignature == null || _baselineSignature!.isEmpty) {
        _baselineSignature = snapshot.signature;
        return;
      }

      if (snapshot.signature != _baselineSignature) {
        latestVersionLabel.value = snapshot.displayVersion;
        if (!isUpdateAvailable.value) {
          isUpdateAvailable.value = true;
          isBannerDismissed.value = false;
          _startAutoReloadCountdown();
        }
      }
    } finally {
      _isChecking = false;
    }
  }

  Future<_WebBuildSnapshot?> _fetchServerSnapshot() async {
    final ts = DateTime.now().millisecondsSinceEpoch;

    // Fetch version.json and flutter_bootstrap.js with cache-busting timestamps.
    final results = await Future.wait<String?>([
      web_bridge.fetchFreshText('version.json?_t=$ts'),
      web_bridge.fetchFreshText('flutter_bootstrap.js?_t=$ts'),
    ]);

    final versionText = results[0];
    final bootstrapText = results[1];

    String version = '';
    String buildNumber = '';
    String buildId = '';

    if (versionText != null && versionText.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(versionText);
        if (decoded is Map<String, dynamic>) {
          version = (decoded['version'] ?? '').toString().trim();
          buildNumber = (decoded['build_number'] ?? '').toString().trim();
          buildId = (decoded['build_id'] ?? '').toString().trim();
        }
      } catch (_) {}
    }

    String bootstrapHash = '';
    if (bootstrapText != null && bootstrapText.isNotEmpty) {
      final buildVerMatch = RegExp(
        r'''buildVersion\s*=\s*["']([^"']+)["']''',
      ).firstMatch(bootstrapText);
      if (buildVerMatch != null) {
        bootstrapHash = buildVerMatch.group(1) ?? '';
      } else {
        final configMatch = RegExp(
          r'_flutter\.buildConfig\s*=\s*(\{[^\n]+\});',
        ).firstMatch(bootstrapText);
        if (configMatch != null) {
          bootstrapHash = configMatch.group(1) ?? '';
        }
      }
    }

    final parts = <String>[
      if (version.isNotEmpty) 'v:$version',
      if (buildNumber.isNotEmpty) 'b:$buildNumber',
      if (buildId.isNotEmpty) 'id:$buildId',
      if (bootstrapHash.isNotEmpty) 'sw:$bootstrapHash',
    ];

    if (parts.isEmpty) return null;

    final displayVersion = version.isNotEmpty
        ? (buildNumber.isNotEmpty ? 'v$version ($buildNumber)' : 'v$version')
        : '';

    return _WebBuildSnapshot(
      signature: parts.join('|'),
      displayVersion: displayVersion,
    );
  }

  void _startAutoReloadCountdown() {
    _countdownTimer?.cancel();
    _reminderTimer?.cancel();
    countdownSeconds.value = _autoReloadSeconds;

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (isBannerDismissed.value || isReloading.value) {
        timer.cancel();
        return;
      }

      if (countdownSeconds.value <= 1) {
        timer.cancel();
        applyUpdateNow();
      } else {
        countdownSeconds.value -= 1;
      }
    });
  }

  void snoozeUpdatePrompt() {
    _countdownTimer?.cancel();
    isBannerDismissed.value = true;

    _reminderTimer?.cancel();
    _reminderTimer = Timer(_dismissCooldown, () {
      if (isUpdateAvailable.value && !isReloading.value) {
        isBannerDismissed.value = false;
        _startAutoReloadCountdown();
      }
    });
  }

  Future<void> applyUpdateNow() async {
    if (!kIsWeb || isReloading.value) return;
    isReloading.value = true;
    _countdownTimer?.cancel();
    _reminderTimer?.cancel();
    await web_bridge.clearLegacyCachesAndReload();
  }
}

class _WebBuildSnapshot {
  final String signature;
  final String displayVersion;

  const _WebBuildSnapshot({
    required this.signature,
    required this.displayVersion,
  });
}
