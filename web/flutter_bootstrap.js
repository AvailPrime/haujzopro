{{flutter_js}}
{{flutter_build_config}}

(function () {
  var buildVersion = {{flutter_service_worker_version}};
  var cacheTag = buildVersion ? String(buildVersion) : String(Date.now());

  window.__HAUJZO_BUILD_VERSION__ = buildVersion ? String(buildVersion) : '';

  if (_flutter && _flutter.buildConfig && Array.isArray(_flutter.buildConfig.builds)) {
    _flutter.buildConfig.builds.forEach(function (build) {
      if (build.mainJsPath && build.mainJsPath.indexOf('?') === -1) {
        build.mainJsPath = build.mainJsPath + '?v=' + encodeURIComponent(cacheTag);
      }
      if (build.mainWasmPath && build.mainWasmPath.indexOf('?') === -1) {
        build.mainWasmPath = build.mainWasmPath + '?v=' + encodeURIComponent(cacheTag);
      }
      if (build.jsSupportRuntimePath && build.jsSupportRuntimePath.indexOf('?') === -1) {
        build.jsSupportRuntimePath = build.jsSupportRuntimePath + '?v=' + encodeURIComponent(cacheTag);
      }
    });
  }

  // Intentionally omit serviceWorkerSettings so Flutter does not register
  // flutter_service_worker.js (preserving firebase-messaging-sw.js only).
  _flutter.loader.load();
})();
