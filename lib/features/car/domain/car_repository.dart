import 'dart:convert';

import '../../../core/storage/local_store.dart';
import 'models.dart';

/// Persistence for the whole [CarData] document.
///
/// One JSON document per app, written atomically by the underlying
/// [LocalStore] (temp file + rename in production). Before each write the
/// previous value is copied to a rolling backup key, so a corrupted main
/// document falls back to the last good one instead of losing everything
/// (spec slice A acceptance).
class CarRepository {
  CarRepository(this._store, {this.storageKey = 'moto_car_log.v1'});

  final LocalStore _store;
  final String storageKey;

  String get _backupKey => '$storageKey.bak';

  Future<CarData> load() async {
    final raw = await _store.read(storageKey);
    final parsed = _tryParse(raw);
    if (parsed != null) {
      return parsed;
    }
    final backup = _tryParse(await _store.read(_backupKey));
    return backup ?? const CarData();
  }

  CarData? _tryParse(String? raw) {
    if (raw == null || raw.isEmpty) {
      return null;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return CarData.fromJson(decoded);
      }
    } catch (_) {
      // Corrupt document: caller falls back to the rolling backup.
    }
    return null;
  }

  Future<void> save(CarData data) async {
    final previous = await _store.read(storageKey);
    if (previous != null && previous.isNotEmpty && _tryParse(previous) != null) {
      await _store.write(_backupKey, previous);
    }
    await _store.write(storageKey, jsonEncode(data.toJson()));
  }
}
