import 'dart:js_interop';

@JS('baidarStage')
external JSFunction? get _stage;

@JS('baidarFirebase')
external JSPromise<JSAny?>? get _firebaseSdk;

void bootStage(String stage) {
  try {
    _stage?.callAsFunction(null, stage.toJS);
  } catch (_) {}
}

/// Waits for index.html to load Firebase's JS from this site. If that fails, FlutterFire
/// falls back to loading it from Google's CDN itself.
Future<void> firebaseSdkReady() async {
  try {
    final p = _firebaseSdk;
    if (p != null) await p.toDart.timeout(const Duration(seconds: 40));
  } catch (_) {}
}
