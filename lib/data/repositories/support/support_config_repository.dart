import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../features/personalization/models/support_config_model.dart';

class SupportConfigRepository extends GetxController {
  static SupportConfigRepository get instance =>
      Get.isRegistered<SupportConfigRepository>()
          ? Get.find<SupportConfigRepository>()
          : Get.put(SupportConfigRepository(), permanent: true);

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final Rx<SupportConfigModel> supportConfig = SupportConfigModel.defaults().obs;

  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _sub;
  StreamSubscription<User?>? _authSub;

  @override
  void onInit() {
    super.onInit();
    if (FirebaseAuth.instance.currentUser != null) {
      _listenToSupportConfig();
    }
    _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user != null) {
        _listenToSupportConfig();
      } else {
        pauseListenerOnLogout();
      }
    });
  }

  void pauseListenerOnLogout() {
    _sub?.cancel();
    _sub = null;
  }

  @override
  void onClose() {
    _sub?.cancel();
    _sub = null;
    _authSub?.cancel();
    super.onClose();
  }

  void _listenToSupportConfig() {
    if (FirebaseAuth.instance.currentUser == null) return;
    if (_sub != null) return;
    try {
      _sub = _db
          .collection('app_settings')
          .doc('support_config')
          .snapshots()
          .listen(
        (doc) {
          if (doc.exists && doc.data() != null) {
            supportConfig.value = SupportConfigModel.fromJson(doc.data()!);
          }
        },
        onError: (e) {
          if (kDebugMode) {
            debugPrint('SupportConfigRepository stream error: $e');
          }
        },
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('SupportConfigRepository init error: $e');
      }
    }
  }

  Future<SupportConfigModel> fetchSupportConfig() async {
    try {
      final doc = await _db.collection('app_settings').doc('support_config').get();
      if (doc.exists && doc.data() != null) {
        final model = SupportConfigModel.fromJson(doc.data()!);
        supportConfig.value = model;
        return model;
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('SupportConfigRepository fetch error: $e');
      }
    }
    return supportConfig.value;
  }

  String _cleanDialNumber(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[^0-9+]'), '');
    return cleaned.isNotEmpty ? cleaned : raw.trim();
  }

  /// Builds an RFC 6068 compliant `mailto:` URI using `%20` for spaces
  /// instead of `+` (which Dart's `Uri.queryParameters` produces).
  @visibleForTesting
  static Uri buildMailtoUri({
    required String email,
    String? subject,
    String? body,
  }) {
    final params = <String, String>{};
    if (subject != null && subject.trim().isNotEmpty) {
      params['subject'] = subject.trim();
    }
    if (body != null && body.trim().isNotEmpty) {
      params['body'] = body;
    }

    final encodedQuery = params.isEmpty
        ? null
        : params.entries
            .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
            .join('&');

    return Uri(
      scheme: 'mailto',
      path: email.trim(),
      query: encodedQuery,
    );
  }

  Future<void> copySupportEmail() async {
    final rawEmail = supportConfig.value.supportEmail.trim();
    final email = rawEmail.isNotEmpty ? rawEmail : SupportConfigModel.defaults().supportEmail;
    await Clipboard.setData(ClipboardData(text: email));
    Get.snackbar(
      'Email Copied',
      '$email copied to clipboard.',
      snackPosition: SnackPosition.BOTTOM,
      duration: const Duration(seconds: 3),
    );
  }

  Future<void> callSupport() async {
    final phoneDisplay = supportConfig.value.supportPhone;
    final phoneUri = Uri(scheme: 'tel', path: _cleanDialNumber(phoneDisplay));
    try {
      final launched = await launchUrl(
        phoneUri,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: kIsWeb ? '_self' : null,
      );
      if (!launched) {
        Get.snackbar('Dispatcher Hotline', phoneDisplay, snackPosition: SnackPosition.BOTTOM);
      }
    } catch (_) {
      Get.snackbar('Dispatcher Hotline', phoneDisplay, snackPosition: SnackPosition.BOTTOM);
    }
  }

  Future<void> callEmergency() async {
    final emergencyDisplay = supportConfig.value.emergencyNumber;
    final phoneUri = Uri(scheme: 'tel', path: _cleanDialNumber(emergencyDisplay));
    try {
      final launched = await launchUrl(
        phoneUri,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: kIsWeb ? '_self' : null,
      );
      if (!launched) {
        Get.snackbar('Emergency Number', emergencyDisplay, snackPosition: SnackPosition.BOTTOM);
      }
    } catch (_) {
      Get.snackbar('Emergency Number', emergencyDisplay, snackPosition: SnackPosition.BOTTOM);
    }
  }

  /// Directly launches the user's configured default email client (native mail app
  /// or browser mail handler) with a pre-filled new email draft.
  Future<void> emailSupport({
    String subject = 'Haujzo Pro Driver Support Request',
    String? body,
  }) async {
    final rawEmail = supportConfig.value.supportEmail.trim();
    final email = rawEmail.isNotEmpty ? rawEmail : SupportConfigModel.defaults().supportEmail;
    final emailUri = buildMailtoUri(email: email, subject: subject, body: body);

    try {
      // Launch directly inside the tap gesture without awaiting canLaunchUrl first.
      // Using '_self' on web avoids spawning an empty blank tab in Chrome/Edge
      // when handing off mailto: to the OS or browser mail handler.
      final launched = await launchUrl(
        emailUri,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: kIsWeb ? '_self' : null,
      );
      if (!launched) {
        await _copyEmailFallback(email);
      } else if (kIsWeb) {
        Get.snackbar(
          'Opening Mail App',
          'Composing email to $email. If no mail app opens, copy the address.',
          snackPosition: SnackPosition.BOTTOM,
          duration: const Duration(seconds: 5),
          mainButton: TextButton(
            onPressed: () => copySupportEmail(),
            child: const Text('Copy', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        );
      }
    } catch (_) {
      await _copyEmailFallback(email);
    }
  }

  Future<void> _copyEmailFallback(String email) async {
    await Clipboard.setData(ClipboardData(text: email));
    Get.snackbar(
      'Support Email Copied',
      'Could not open a mail app. $email copied to clipboard.',
      snackPosition: SnackPosition.BOTTOM,
      duration: const Duration(seconds: 4),
    );
  }
}
