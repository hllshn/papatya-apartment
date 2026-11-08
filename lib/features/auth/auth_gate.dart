import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/contact.dart';
import '../../core/push.dart';
import '../../core/theme.dart';
import '../../data/demo_repository.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../manager/manager_shell.dart';
import '../resident/resident_shell.dart';
import '../shared/widgets.dart';

/// Oturum durumuna göre doğru ekranı seçer.
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authUserProvider);
    return auth.when(
      loading: () => const _Splash(),
      error: (e, _) => _ErrorScreen(message: '$e'),
      data: (user) {
        if (user == null) {
          PushService.instance.reset();
          return const LoginScreen();
        }
        if (user.isApproved) PushService.instance.register(ref.read(repositoryProvider), user.uid);
        if (user.isManager) return const ManagerShell();
        if (user.isApproved && user.unitId != null) return const ResidentShell();
        return PendingScreen(user: user);
      },
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();
  @override
  Widget build(BuildContext context) => const Scaffold(
        backgroundColor: AppColors.navy,
        body: Center(child: Text('🌼', style: TextStyle(fontSize: 72))),
      );
}

class _ErrorScreen extends ConsumerWidget {
  const _ErrorScreen({required this.message});
  final String message;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.cloud_off, size: 56, color: AppColors.grey),
              const SizedBox(height: 12),
              Text('Bağlantı hatası\n$message', textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(onPressed: () => ref.read(repositoryProvider).signOut(), child: const Text('Çıkış yap')),
            ]),
          ),
        ),
      );
}

class _Brand extends StatelessWidget {
  const _Brand();
  @override
  Widget build(BuildContext context) => Column(children: [
        Container(
          width: 96,
          height: 96,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(28)),
          alignment: Alignment.center,
          child: const Text('🌼', style: TextStyle(fontSize: 56)),
        ),
        const SizedBox(height: 16),
        const Text('Papatya Apartmanı', style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text('Aidat ve borç takip', style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 16)),
      ]);
}

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});
  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() f) async {
    setState(() => _busy = true);
    await guarded(context, f);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repositoryProvider);
    final isIOS = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    return Scaffold(
      backgroundColor: AppColors.navy,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const _Brand(),
                const SizedBox(height: 40),
                if (repo is DemoRepository) ...[
                  const _DemoBanner(),
                  const SizedBox(height: 16),
                  _LoginButton(icon: Icons.admin_panel_settings, label: 'Yönetici olarak dene', onTap: () => repo.signInAs(DemoRepository.managerUid)),
                  const SizedBox(height: 12),
                  _LoginButton(icon: Icons.home_outlined, label: 'Sakin olarak dene (Daire 3)', onTap: () => repo.signInAs(DemoRepository.residentUid)),
                  const SizedBox(height: 12),
                  _LoginButton(icon: Icons.hourglass_top, label: 'Onay bekleyen kullanıcı', onTap: () => repo.signInAs(DemoRepository.pendingUid)),
                ] else ...[
                  _LoginButton(
                    leading: const Text('G', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF4285F4))),
                    label: 'Google ile Giriş Yap',
                    onTap: _busy ? null : () => _run(repo.signInWithGoogle),
                  ),
                  if (isIOS) ...[
                    const SizedBox(height: 12),
                    _LoginButton(icon: Icons.apple, label: 'Apple ile Giriş Yap', onTap: _busy ? null : () => _run(repo.signInWithApple)),
                  ],
                ],
                const SizedBox(height: 24),
                if (_busy) const Center(child: CircularProgressIndicator(color: Colors.white)),
                Text(
                  'İlk girişten sonra hesabınız apartman yöneticisinin onayına gönderilir. '
                  'Onaylandığınızda yalnızca kendi dairenizin borç bilgilerini görürsünüz.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.8), height: 1.4),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _DemoBanner extends StatelessWidget {
  const _DemoBanner();
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: AppColors.orange.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(14)),
        child: const Row(children: [
          Icon(Icons.science_outlined, color: Colors.white),
          SizedBox(width: 10),
          Expanded(
            child: Text('DEMO MODU — Firebase bağlanmadı. Örnek verilerle deneyebilirsiniz; değişiklikler kaydedilmez.',
                style: TextStyle(color: Colors.white)),
          ),
        ]),
      );
}

class _LoginButton extends StatelessWidget {
  const _LoginButton({this.icon, this.leading, required this.label, required this.onTap});
  final IconData? icon;
  final Widget? leading;
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: AppColors.text,
          minimumSize: const Size(0, 56),
        ),
        onPressed: onTap,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          leading ?? Icon(icon, color: AppColors.navy),
          const SizedBox(width: 12),
          Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
        ]),
      );
}

/// Onay bekleyen / reddedilen kullanıcı ekranı
class PendingScreen extends ConsumerStatefulWidget {
  const PendingScreen({super.key, required this.user});
  final AppUser user;
  @override
  ConsumerState<PendingScreen> createState() => _PendingScreenState();
}

class _PendingScreenState extends ConsumerState<PendingScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.user.name);
  late final _phone = TextEditingController(text: phoneToField(widget.user.phone));
  late int? _unitNo = widget.user.requestedUnitNo;
  late ResidentType _type = widget.user.requestedType;
  bool _sent = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.user;
    final s = ref.watch(settingsValueProvider);
    final rejected = u.status == UserStatus.rejected;
    final submitted = _sent || (u.requestedUnitNo != null && u.phone.isNotEmpty);
    return Scaffold(
      appBar: AppBar(title: const Text('Hesap Onayı'), actions: [
        IconButton(tooltip: 'Çıkış', icon: const Icon(Icons.logout), onPressed: () => ref.read(repositoryProvider).signOut()),
      ]),
      body: Constrained(
        maxWidth: 560,
        child: ListView(padding: const EdgeInsets.all(20), children: [
          AppCard(
            color: rejected ? AppColors.redSoft : AppColors.orangeSoft,
            child: Row(children: [
              Icon(rejected ? Icons.block : Icons.hourglass_top, color: rejected ? AppColors.red : AppColors.orange, size: 36),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  rejected
                      ? 'Hesabınız yönetici tarafından onaylanmadı. Bir yanlışlık olduğunu düşünüyorsanız yöneticiyle iletişime geçin.'
                      : (u.isApproved
                          ? 'Hesabınız onaylandı ancak henüz bir daireye atanmadınız. Yönetici atama yaptığında ekranınız açılacak.'
                          : submitted
                              ? 'Bilgileriniz yöneticiye iletildi. Onaylandığında bu ekran otomatik olarak açılacak.'
                              : 'Hoş geldiniz! Yöneticinin sizi doğru daireye atayabilmesi için aşağıdaki bilgileri doldurun.'),
                  style: const TextStyle(height: 1.4),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 20),
          if (!rejected)
            Form(
              key: _form,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Ad Soyad', prefixIcon: Icon(Icons.person_outline)),
                  validator: (v) => (v ?? '').trim().length < 3 ? 'Ad soyad girin' : null,
                ),
                const SizedBox(height: 12),
                PhoneField(controller: _phone),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: _unitNo,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Daire No', prefixIcon: Icon(Icons.door_front_door_outlined)),
                  items: [
                    for (var i = 1; i <= s.unitCount; i++) DropdownMenuItem(value: i, child: Text('Daire $i  •  ${(i - 1) ~/ 2 + 1}. Kat')),
                  ],
                  onChanged: (v) => setState(() => _unitNo = v),
                  validator: (v) => v == null ? 'Daire seçin' : null,
                ),
                const SizedBox(height: 12),
                SegmentedButton<ResidentType>(
                  segments: const [
                    ButtonSegment(value: ResidentType.owner, label: Text('Kat Maliki'), icon: Icon(Icons.key_outlined)),
                    ButtonSegment(value: ResidentType.tenant, label: Text('Kiracı'), icon: Icon(Icons.home_outlined)),
                  ],
                  selected: {_type},
                  onSelectionChanged: (v) => setState(() => _type = v.first),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  icon: const Icon(Icons.send),
                  label: Text(submitted ? 'Bilgilerimi Güncelle' : 'Onaya Gönder'),
                  onPressed: () async {
                    if (!_form.currentState!.validate()) return;
                    final ok = await guarded(
                      context,
                      () => ref.read(repositoryProvider).updateOwnProfile(u.copyWith(
                            name: _name.text.trim(),
                            phone: phoneFromField(_phone.text),
                            requestedUnitNo: _unitNo,
                            requestedType: _type,
                          )),
                      success: 'Bilgileriniz yöneticiye iletildi',
                    );
                    if (ok && mounted) setState(() => _sent = true);
                  },
                ),
              ]),
            ),
          if (s.managerPhone.isNotEmpty) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.chat, color: AppColors.whatsapp),
              label: const Text('Yöneticiye WhatsApp\'tan Yaz'),
              onPressed: () => openWhatsApp(context, s.managerPhone,
                  text: 'Merhaba, ${s.buildingName} uygulamasına ${_name.text} adıyla kayıt oldum'
                      '${_unitNo != null ? ' (Daire $_unitNo)' : ''}. Onayınızı rica ederim.'),
            ),
          ],
        ]),
      ),
    );
  }
}
