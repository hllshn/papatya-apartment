import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../shared/announcement_card.dart';
import '../shared/widgets.dart';
import 'sheets.dart';

/// Yönetici: yayınlanan duyurular, yeni duyuru ve silme
class AnnouncementsAdminScreen extends ConsumerWidget {
  const AnnouncementsAdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final news = ref.watch(announcementsProvider).value ?? const [];
    return Scaffold(
      appBar: AppBar(title: const Text('Duyurular')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        backgroundColor: AppColors.blue,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Yeni Duyuru'),
        onPressed: () => showAnnouncementSheet(context),
      ),
      body: Constrained(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: [
          if (news.isEmpty) const EmptyState(icon: Icons.campaign_outlined, text: 'Henüz duyuru yok'),
          for (final a in news) AnnouncementCard(a, onDelete: () => _delete(context, ref, a)),
        ]),
      ),
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, Announcement a) async {
    if (!await confirm(context, 'Duyuruyu sil', '"${a.title}" tüm sakinlerden kaldırılsın mı?') || !context.mounted) return;
    final repo = ref.read(repositoryProvider);
    await guarded(context, () async {
      await repo.deleteAnnouncement(a.id);
      for (final id in a.attachmentIds) {
        await repo.deleteAttachment(id);
      }
    }, success: 'Duyuru silindi');
  }
}
