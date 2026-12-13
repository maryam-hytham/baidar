import 'dart:js_interop';

@JS('baidarStage')
external JSFunction? get _stage;

void bootStage(String stage) {
  try {
    _stage?.callAsFunction(null, stage.toJS);
  } catch (_) {}
}
