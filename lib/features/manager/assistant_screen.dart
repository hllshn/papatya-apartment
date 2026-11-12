import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../shared/widgets.dart';
import 'announcements_admin_screen.dart';
import 'dues_screen.dart';
import 'forms.dart';
import 'inbox_screen.dart';
import 'manager_shell.dart';
import 'polls_admin_screen.dart';
import 'receipts_screen.dart';
import 'sheets.dart';

class AssistantScreen extends ConsumerWidget {
  const AssistantScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = ref.watch(tasksProvider).value ?? const [];
    final sorted = [...tasks]..sort((a, b) => a.done == b.done ? b.createdAt.compareTo(a.createdAt) : (a.done ? 1 : -1));
    final repo = ref.read(repositoryProvider);

    final actions = <_Action>[
      _Action(Icons.campaign, 'Duyurular', AppColors.blue, () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AnnouncementsAdminScreen()))),
      _Action(Icons.how_to_vote, 'Oylama', AppColors.purple, () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PollsAdminScreen()))),
      _Action(Icons.request_quote, 'Ek Ödeme', AppColors.orange, () => showChargeSheet(context, title: 'Ek ödeme')),
      _Action(Icons.calculate, 'Gider\nPaylaştır', AppColors.teal, () => showChargeSheet(context, split: true)),
      _Action(Icons.notification_important, 'Borç\nHatırlat', AppColors.red, () => _remind(context, ref)),
      _Action(Icons.groups, 'Toplantı\nDaveti', AppColors.navy, () => showMeetingSheet(context)),
      _Action(Icons.description, 'Aylık\nÖzet', AppColors.blue, () => showSummarySheet(context, yearly: false)),
      _Action(Icons.bar_chart, 'Yıl Sonu\nÖzet', AppColors.navyDark, () => showSummarySheet(context, yearly: true)),
      _Action(Icons.warning_rounded, 'Acil\nDurum', AppColors.red, () => showEmergencySheet(context)),
      _Action(Icons.handshake, 'Hoşgeldin\n& Veda', AppColors.green, () => showWelcomeSheet(context)),
      _Action(Icons.folder_copy, 'Dekont\nArşivi', AppColors.navy, () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ReceiptsScreen()))),
      _Action(Icons.fact_check, 'Onaylar', AppColors.teal, () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const InboxScreen()))),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Asistan'), actions: managerActions(context, ref)),
      body: Constrained(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
          const SectionHeader('Hızlı İşlemler'),
          LayoutBuilder(
            builder: (context, c) => GridView.count(
              crossAxisCount: c.maxWidth > 560 ? 4 : 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.05,
              children: [for (final a in actions) _ActionTile(a)],
            ),
          ),
          SectionHeader('Ajandam (Yapılacaklar)', action: 'Ekle', onAction: () => addTaskDialog(context, ref)),
          if (sorted.isEmpty) const AppCard(child: Text('Yapılacak bir iş yok.')),
          for (final t in sorted)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: AppCard(
                padding: EdgeInsets.zero,
                child: ListTile(
                  leading: Checkbox(
                    value: t.done,
                    shape: const CircleBorder(),
                    onChanged: (v) => repo.saveTask(TodoTask(id: t.id, title: t.title, done: v ?? false, createdAt: t.createdAt)),
                  ),
                  title: Text(
                    t.title,
                    style: TextStyle(
                      fontSize: 16,
                      decoration: t.done ? TextDecoration.lineThrough : null,
                      color: t.done ? AppColors.muted : AppColors.text,
                    ),
                  ),
                  trailing: IconButton(icon: const Icon(Icons.close, color: AppColors.grey), onPressed: () => repo.deleteTask(t.id)),
                ),
              ),
            ),
        ]),
      ),
    );
  }

  void _remind(BuildContext context, WidgetRef ref) {
    // Aidatlar ekranındaki toplu hatırlatmayla aynı içerik
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DuesScreen()));
  }
}

class _Action {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _Action(this.icon, this.label, this.color, this.onTap);
}

class _ActionTile extends StatelessWidget {
  const _ActionTile(this.a);
  final _Action a;
  @override
  Widget build(BuildContext context) => Material(
        color: a.color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: a.onTap,
          child: Container(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: a.color.withValues(alpha: 0.3))),
            padding: const EdgeInsets.all(8),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(a.icon, color: a.color, size: 30),
              const SizedBox(height: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(a.label, textAlign: TextAlign.center, style: TextStyle(color: a.color, fontWeight: FontWeight.w600, height: 1.2)),
                ),
              ),
            ]),
          ),
        ),
      );
}
