import Flutter
import UIKit
#if canImport(GoogleMaps)
import GoogleMaps
#endif

@main
@objc class AppDelegate: FlutterAppDelegate {
  private var hasProvidedGoogleMapsApiKey = false

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    #if DEBUG
    setenv("FIRAAppCheckDebugToken", "955ae9a9-10ef-467b-8c0f-970cc5331f88", 1)
    #endif

    // Optional build-time fallback via Info.plist / xcconfig if supplied in CI
    if let plistKey = Bundle.main.object(forInfoDictionaryKey: "GMSApiKey") as? String {
      let trimmed = plistKey.trimmingCharacters(in: .whitespacesAndNewlines)
      if !trimmed.isEmpty && !trimmed.hasPrefix("$(") {
        provideMapsApiKeyIfNeeded(trimmed)
      }
    }

    GeneratedPluginRegistrant.register(with: self)

    if let controller = window?.rootViewController as? FlutterViewController {
      let mapsChannel = FlutterMethodChannel(
        name: "com.haujzo/google_maps_config",
        binaryMessenger: controller.binaryMessenger
      )
      mapsChannel.setMethodCallHandler { [weak self] call, result in
        guard let self = self else {
          result(false)
          return
        }
        switch call.method {
        case "provideApiKey":
          guard let args = call.arguments as? [String: Any],
                let apiKey = args["apiKey"] as? String else {
            result(FlutterError(code: "INVALID_ARGS", message: "Missing apiKey", details: nil))
            return
          }
          let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
          guard !trimmed.isEmpty else {
            result(FlutterError(code: "EMPTY_KEY", message: "Empty apiKey", details: nil))
            return
          }
          DispatchQueue.main.async {
            let ok = self.provideMapsApiKeyIfNeeded(trimmed)
            result(ok)
          }
        case "isApiKeyProvided":
          result(self.hasProvidedGoogleMapsApiKey)
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  @discardableResult
  private func provideMapsApiKeyIfNeeded(_ apiKey: String) -> Bool {
    #if canImport(GoogleMaps)
    if !hasProvidedGoogleMapsApiKey {
      GMSServices.provideAPIKey(apiKey)
      hasProvidedGoogleMapsApiKey = true
    }
    return true
    #else
    return false
    #endif
  }
}
