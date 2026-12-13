import 'dart:js_interop';

@JS('baidarDownload')
external JSFunction? get _download;

bool downloadTextFile(String name, String text) {
  try {
    final f = _download;
    if (f == null) return false;
    f.callAsFunction(null, name.toJS, text.toJS);
    return true;
  } catch (_) {
    return false;
  }
}
