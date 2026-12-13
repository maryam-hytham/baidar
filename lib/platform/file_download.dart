import 'file_download_stub.dart' if (dart.library.js_interop) 'file_download_web.dart' as impl;

/// Web: saves [text] as a file through the browser (it goes to the Downloads folder). Returns false where
/// that is not possible, so the caller can use the system share sheet instead.
bool downloadTextFile(String name, String text) => impl.downloadTextFile(name, text);
