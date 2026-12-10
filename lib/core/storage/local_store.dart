/// Minimal key/value contract for local persistence.
///
/// Core code depends on this interface rather than a plug-in. A production
/// adapter can be backed by SharedPreferences, a file, or a database without
/// changing feature code.
abstract interface class LocalStore {
  Future<String?> read(String key);

  Future<void> write(String key, String value);

  Future<void> delete(String key);
}

/// In-memory [LocalStore] used by the scaffold, previews and tests.
///
/// It deliberately has the same async shape as a persistent store. It is not
/// a production persistence adapter: values disappear when the process ends.
class InMemoryLocalStore implements LocalStore {
  InMemoryLocalStore([Map<String, String>? initialValues])
    : _values = Map<String, String>.of(initialValues ?? const {});

  final Map<String, String> _values;

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _values.remove(key);
  }
}
