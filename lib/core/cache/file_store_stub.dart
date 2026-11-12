import 'dart:typed_data';

// Web: kalıcı dosya deposu yok, yalnızca bellek önbelleği kullanılır.
Future<Uint8List?> read(String name) async => null;
Future<void> write(String name, Uint8List bytes) async {}
Future<void> delete(String name) async {}
