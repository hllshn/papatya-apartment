import 'dart:convert';
import 'dart:typed_data';

import '../../data/models.dart';
import 'file_store_stub.dart' if (dart.library.io) 'file_store_io.dart' as store;

/// Dekontların cihazda saklanması.
///
/// Ekler değiştirilemez (kurallarda `update: false`), bu yüzden bir kez indirilen
/// dosya kalıcı olarak cihazda tutulur ve tekrar Firestore'dan okunmaz.
/// Mobilde uygulama klasörüne yazılır; web'de yalnızca oturum boyunca bellekte kalır.
class AttachmentCache {
  AttachmentCache._();
  static final instance = AttachmentCache._();

  final _infos = <String, Attachment>{};
  final _bytes = <String, Uint8List>{};

  static const _memoryLimit = 20; // bellekte tutulan dosya sayısı

  Future<Attachment?> info(String id) async {
    final hit = _infos[id];
    if (hit != null) return hit;
    try {
      final raw = await store.read('$id.json');
      if (raw == null) return null;
      final m = jsonDecode(utf8.decode(raw)) as Map<String, dynamic>;
      return _infos[id] = Attachment.fromMap(id, m);
    } catch (_) {
      return null;
    }
  }

  Future<void> putInfo(Attachment a) async {
    _infos[a.id] = a;
    try {
      final m = a.toMap()..['createdAt'] = a.createdAt?.toIso8601String();
      await store.write('${a.id}.json', Uint8List.fromList(utf8.encode(jsonEncode(m))));
    } catch (_) {}
  }

  Future<Uint8List?> bytes(String id) async {
    final hit = _bytes[id];
    if (hit != null) return hit;
    try {
      final b = await store.read('$id.bin');
      if (b != null) _remember(id, b);
      return b;
    } catch (_) {
      return null;
    }
  }

  Future<void> putBytes(String id, Uint8List b) async {
    _remember(id, b);
    try {
      await store.write('$id.bin', b);
    } catch (_) {}
  }

  Future<void> remove(String id) async {
    _infos.remove(id);
    _bytes.remove(id);
    try {
      await store.delete('$id.json');
      await store.delete('$id.bin');
    } catch (_) {}
  }

  void _remember(String id, Uint8List b) {
    _bytes.remove(id);
    _bytes[id] = b;
    while (_bytes.length > _memoryLimit) {
      _bytes.remove(_bytes.keys.first);
    }
  }
}
