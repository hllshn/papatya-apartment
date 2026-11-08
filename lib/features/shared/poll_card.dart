import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/dates.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'widgets.dart';

/// Oylama kartı: sonuçlar + (sakin ise) oy verme. Her daire tek oy.
class PollCard extends ConsumerWidget {
  const PollCard({super.key, required this.poll, this.admin = false});
  final Poll poll;
  final bool admin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final votes = ref.watch(votesProvider(poll.id)).value ?? const [];
    final me = ref.watch(meProvider);
    final total = ref.watch(settingsValueProvider).unitCount;
    final myVote = votes.where((v) => v.unitId == me?.unitId).firstOrNull;
    final counts = List<int>.filled(poll.options.length, 0);
    for (final v in votes) {
      if (v.option >= 0 && v.option < counts.length) counts[v.option]++;
    }
    final canVote = !admin && !poll.closed && me?.unitId != null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const CircleIcon(Icons.how_to_vote, color: AppColors.purple, size: 40),
            const SizedBox(width: 12),
            Expanded(child: Text(poll.question, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
            Pill(poll.closed ? 'Kapandı' : 'Açık', color: poll.closed ? AppColors.grey : AppColors.green),
          ]),
          const SizedBox(height: 12),
          for (var i = 0; i < poll.options.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: canVote
                    ? () => guarded(context, () => ref.read(repositoryProvider).vote(poll.id, Vote(unitId: me!.unitId!, option: i, uid: me.uid)),
                        success: 'Oyunuz kaydedildi')
                    : null,
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: myVote?.option == i ? AppColors.purple : AppColors.border, width: myVote?.option == i ? 2 : 1),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      if (canVote || myVote != null)
                        Icon(myVote?.option == i ? Icons.radio_button_checked : Icons.radio_button_off, size: 20, color: AppColors.purple),
                      if (canVote || myVote != null) const SizedBox(width: 8),
                      Expanded(child: Text(poll.options[i])),
                      Text('${counts[i]} oy', style: const TextStyle(fontWeight: FontWeight.w700)),
                    ]),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: votes.isEmpty ? 0 : counts[i] / votes.length,
                        minHeight: 6,
                        color: AppColors.purple,
                        backgroundColor: AppColors.purpleSoft,
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          Text('${votes.length}/$total daire oy kullandı • ${fmtDate(poll.createdAt)}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
          if (canVote && myVote != null)
            const Text('Oyunuzu değiştirmek için başka seçeneğe dokunun.', style: TextStyle(color: AppColors.muted, fontSize: 12)),
          if (admin)
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              TextButton(
                onPressed: () => ref.read(repositoryProvider).savePoll(Poll(
                      id: poll.id,
                      question: poll.question,
                      options: poll.options,
                      createdAt: poll.createdAt,
                      closed: !poll.closed,
                    )),
                child: Text(poll.closed ? 'Yeniden aç' : 'Oylamayı kapat'),
              ),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: AppColors.red),
                onPressed: () async {
                  if (await confirm(context, 'Oylamayı sil', 'Oylama ve tüm oylar silinsin mi?') && context.mounted) {
                    await guarded(context, () => ref.read(repositoryProvider).deletePoll(poll.id));
                  }
                },
                child: const Text('Sil'),
              ),
            ]),
        ]),
      ),
    );
  }
}
