import 'package:flutter_test/flutter_test.dart';
import 'package:papatya_apt/core/update_check.dart';

void main() {
  const r = AndroidRelease(version: '1.0.12', build: 13, minBuild: 12, apkUrl: 'https://x/papatya.apk');

  test('minBuild altı zorunlu, build altı isteğe bağlı, güncel ise yok', () {
    expect(updateNeed(11, r), UpdateNeed.required);
    expect(updateNeed(12, r), UpdateNeed.optional);
    expect(updateNeed(13, r), UpdateNeed.none);
  });

  test('APK linki yoksa uyarı gösterilmez', () {
    expect(updateNeed(1, const AndroidRelease(version: '', build: 9, minBuild: 9, apkUrl: '')), UpdateNeed.none);
  });

  test('android.json okunur', () {
    final p = AndroidRelease.fromJson({'version': '1.0.12', 'build': 13, 'minBuild': 13, 'apkUrl': 'u', 'notes': 'n'});
    expect([p.version, p.build, p.minBuild, p.apkUrl, p.notes], ['1.0.12', 13, 13, 'u', 'n']);
  });
}
