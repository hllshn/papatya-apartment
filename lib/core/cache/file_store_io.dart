import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

Directory? _dir;

Future<Directory> _root() async {
  if (_dir != null) return _dir!;
  final base = await getApplicationSupportDirectory();
  return _dir = await Directory('${base.path}/dekontlar').create(recursive: true);
}

Future<Uint8List?> read(String name) async {
  final f = File('${(await _root()).path}/$name');
  return await f.exists() ? f.readAsBytes() : null;
}

Future<void> write(String name, Uint8List bytes) async {
  final dir = await _root();
  // Önce geçici dosyaya yaz, sonra taşı: yarım kalan dosya önbellekte görünmesin
  final tmp = File('${dir.path}/$name.tmp');
  await tmp.writeAsBytes(bytes, flush: true);
  await tmp.rename('${dir.path}/$name');
}

Future<void> delete(String name) async {
  final f = File('${(await _root()).path}/$name');
  if (await f.exists()) await f.delete();
}
