import 'dart:io';

import 'local_store.dart';

/// Persistent [LocalStore] backed by one file per key inside a directory.
///
/// Why files instead of SharedPreferences:
///
/// - The app's values are whole JSON documents (item lists, entitlement
///   flags). Writing a file via a temporary sibling plus rename gives an
///   atomic replace, so a crash mid-write cannot leave a half-written
///   document behind.
/// - Restart behaviour is testable against a real on-disk directory in plain
///   Dart tests, with no platform-channel mocks.
/// - Only one extra dependency is needed (`path_provider`, used by the app
///   entry point to find the documents directory). This class itself depends
///   on `dart:io` only.
///
/// Keys are app-controlled constants (for example `pantry.items.v1`); they
/// are sanitised before becoming file names.
class FileLocalStore implements LocalStore {
  FileLocalStore(String directoryPath)
    : _directory = Directory(directoryPath);

  /// Creates a store rooted at [directory], creating it when missing.
  factory FileLocalStore.inDirectory(Directory directory) {
    return FileLocalStore(directory.path);
  }

  final Directory _directory;

  Future<File> _fileFor(String key) async {
    if (!await _directory.exists()) {
      await _directory.create(recursive: true);
    }
    final safeKey = key.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    return File('${_directory.path}${Platform.pathSeparator}$safeKey.json');
  }

  @override
  Future<String?> read(String key) async {
    final file = await _fileFor(key);
    if (!await file.exists()) {
      return null;
    }
    return file.readAsString();
  }

  @override
  Future<void> write(String key, String value) async {
    final file = await _fileFor(key);
    // Write to a sibling temp file, then rename over the target. Rename is
    // atomic on the same filesystem, so readers never see a partial value
    // and a crash during the write keeps the previous value intact.
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(value, flush: true);
    await temp.rename(file.path);
  }

  @override
  Future<void> delete(String key) async {
    final file = await _fileFor(key);
    if (await file.exists()) {
      await file.delete();
    }
  }
}
