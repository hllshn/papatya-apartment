/// Android APK güncelleme kontrolü.
///
/// APK Play Store'dan gelmediği için kendiliğinden güncellenmez. Uygulama açılışta
/// `https://papatya-apt.web.app/android.json` dosyasını okur (yayın sırasında
/// `tool/release.sh` üretir):
///
/// ```json
/// {"version": "1.0.12", "build": 13, "minBuild": 13, "apkUrl": "https://papatya-apt.web.app/papatya.apk", "notes": "..."}
/// ```
///
/// * Kurulu sürüm `minBuild`'den eskiyse → kapatılamayan "Güncelleme gerekli" ekranı.
/// * `build`'den eskiyse → kapatılabilir "Yeni sürüm var" penceresi.
/// * Web'de ve iOS'ta hiçbir şey yapmaz; internet yoksa sessizce geçer.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'theme.dart';

const _manifestUrl = 'https://papatya-apt.web.app/android.json';

class AndroidRelease {
  final String version;
  final int build;
  final int minBuild;
  final String apkUrl;
  final String notes;
  const AndroidRelease({required this.version, required this.build, required this.minBuild, required this.apkUrl, this.notes = ''});

  factory AndroidRelease.fromJson(Map<String, dynamic> m) => AndroidRelease(
        version: '${m['version'] ?? ''}',
        build: (m['build'] as num?)?.toInt() ?? 0,
        minBuild: (m['minBuild'] as num?)?.toInt() ?? 0,
        apkUrl: '${m['apkUrl'] ?? ''}',
        notes: '${m['notes'] ?? ''}',
      );
}

enum UpdateNeed { none, optional, required }

UpdateNeed updateNeed(int installedBuild, AndroidRelease r) {
  if (r.apkUrl.isEmpty) return UpdateNeed.none;
  if (installedBuild < r.minBuild) return UpdateNeed.required;
  if (installedBuild < r.build) return UpdateNeed.optional;
  return UpdateNeed.none;
}

/// Uygulamayı sarar; gerekiyorsa güncelleme ekranını / penceresini gösterir.
class UpdateGate extends StatefulWidget {
  const UpdateGate({super.key, required this.child});
  final Widget child;
  @override
  State<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends State<UpdateGate> {
  AndroidRelease? _release;
  UpdateNeed _need = UpdateNeed.none;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) _check();
  }

  Future<void> _check() async {
    try {
      final res = await http.get(Uri.parse('$_manifestUrl?t=${DateTime.now().millisecondsSinceEpoch}')).timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return;
      final r = AndroidRelease.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
      final installed = int.tryParse((await PackageInfo.fromPlatform()).buildNumber) ?? 0;
      final need = updateNeed(installed, r);
      if (!mounted || need == UpdateNeed.none) return;
      setState(() {
        _release = r;
        _need = need;
      });
      if (need == UpdateNeed.optional) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _askOptional(r));
      }
    } catch (e) {
      debugPrint('Güncelleme kontrolü yapılamadı: $e');
    }
  }

  Future<void> _askOptional(AndroidRelease r) async {
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Yeni sürüm: ${r.version}'),
        content: Text(r.notes.isEmpty ? 'Uygulamanın yeni sürümü yayınlandı.' : r.notes),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Sonra')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Güncelle')),
        ],
      ),
    );
    if (ok == true) await _download(r);
  }

  Future<void> _download(AndroidRelease r) => launchUrl(Uri.parse(r.apkUrl), mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context) {
    final r = _release;
    if (_need != UpdateNeed.required || r == null) return widget.child;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.system_update, size: 72, color: AppColors.green),
              const SizedBox(height: 16),
              const Text('Güncelleme gerekli', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text(
                'Devam etmek için ${r.version} sürümünü yükleyin.${r.notes.isEmpty ? '' : '\n\n${r.notes}'}',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              const Text(
                'İndirilen dosyayı açıp "Yükle"ye dokunun. Verileriniz silinmez.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, fontSize: 13),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.green, minimumSize: const Size(220, 48)),
                icon: const Icon(Icons.download),
                label: const Text('Yeni Sürümü İndir'),
                onPressed: () => _download(r),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
