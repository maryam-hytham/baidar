import 'boot_stage_stub.dart' if (dart.library.js_interop) 'boot_stage_web.dart' as impl;

/// Web only: shows the current start-up step on the loading screen (for diagnosing slow phones).
void bootStage(String stage) => impl.bootStage(stage);

/// Web only: waits until Firebase's JS (served from this site) has loaded.
Future<void> firebaseSdkReady() => impl.firebaseSdkReady();
