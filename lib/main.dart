import 'dart:ui';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import 'bindings/general_bindings.dart';
import 'commons/widgets/update/web_update_banner.dart';
import 'data/services/maps/google_maps_config_service.dart';
import 'firebase_options.dart';
import 'routes/app_routes.dart';
import 'routes/routes.dart';
import 'utils/theme/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Clean Path-Based Web URLs (removes '#/' from web URLs)
  usePathUrlStrategy();

  // Initialize persistent local storage
  await GetStorage.init();

  // Initialize Firebase targeting shared trucks-9ba6d project
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Activate Firebase App Check immediately after Firebase initialization
  const String recaptchaSiteKey = '6LfjCCguAAAAABXw5_CmHQo9tWvyOqUbyICJdcUx';

  try {
    var appCheckActivated = false;

    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      await FirebaseAppCheck.instance.activate(
        providerAndroid: kReleaseMode
            ? const AndroidPlayIntegrityProvider()
            : const AndroidDebugProvider(),
        providerApple: kReleaseMode
            ? const AppleAppAttestWithDeviceCheckFallbackProvider()
            : const AppleDebugProvider(),
      );
      appCheckActivated = true;
    } else if (kIsWeb && recaptchaSiteKey.isNotEmpty) {
      await FirebaseAppCheck.instance.activate(
        providerWeb: ReCaptchaEnterpriseProvider(recaptchaSiteKey),
      );
      appCheckActivated = true;
    }

    if (appCheckActivated) {
      // Ensure token auto-refresh is enabled for long sessions
      await FirebaseAppCheck.instance.setTokenAutoRefreshEnabled(true);

      // Trigger debug secret logging & verify token retrieval in debug builds
      if (kDebugMode) {
        try {
          final token = await FirebaseAppCheck.instance.getToken();
          debugPrint('--- FIREBASE APP CHECK TOKEN ---');
          debugPrint('$token');
          debugPrint(
            'Register this debug token in Firebase Console > App Check > Apps > Manage Debug Tokens',
          );
          debugPrint('--------------------------------');
        } catch (e) {
          debugPrint('App Check Debug Token Error: $e');
        }
      }
    }
  } catch (e) {
    if (kDebugMode) {
      debugPrint('Firebase App Check Activation Error: $e');
    }
  }

  // Setup Error reporting (Crashlytics on supported native platforms)
  if (!kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS)) {
    FlutterError.onError = (errorDetails) {
      FirebaseCrashlytics.instance.recordFlutterFatalError(errorDetails);
    };

    PlatformDispatcher.instance.onError = (error, stack) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
      return true;
    };
  }

  // Load Google Maps API key from Firestore (`app_settings/google_map_api`)
  // and initialize native iOS / Web Maps SDK before any GoogleMap mounts.
  await GoogleMapsConfigService.initialize();

  runApp(const DriverApp());
}

class DriverScrollBehavior extends MaterialScrollBehavior {
  const DriverScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.stylus,
        PointerDeviceKind.trackpad,
      };
}

class DriverApp extends StatelessWidget {
  const DriverApp({super.key});

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      title: 'Haujzo Pro',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const DriverScrollBehavior(),
      defaultTransition: kIsWeb ? Transition.noTransition : null,
      initialBinding: GeneralBindings(),
      getPages: AppRoutes.pages,
      initialRoute: AvailRoutes.splash,
      themeMode: ThemeMode.system,
      theme: AvailAppTheme.lighttheme,
      darkTheme: AvailAppTheme.darktheme,
      builder: (context, child) {
        return _AppLifecycleObserver(
          child: Stack(
            children: [
              child ?? const SizedBox.shrink(),
              if (kIsWeb) const WebUpdateBanner(),
            ],
          ),
        );
      },
    );
  }
}

class _AppLifecycleObserver extends StatefulWidget {
  final Widget child;
  const _AppLifecycleObserver({required this.child});

  @override
  State<_AppLifecycleObserver> createState() => _AppLifecycleObserverState();
}

class _AppLifecycleObserverState extends State<_AppLifecycleObserver>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !kIsWeb) {
      if (kDebugMode) debugPrint('App resumed - scheduling repaint');
      WidgetsBinding.instance.scheduleFrame();
    }
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    if (!kIsWeb) {
      WidgetsBinding.instance.scheduleFrame();
    }
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}
