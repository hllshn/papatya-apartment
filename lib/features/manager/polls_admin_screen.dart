import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../data/providers.dart';
import '../shared/poll_card.dart';
import '../shared/widgets.dart';
import 'sheets.dart';

class PollsAdminScreen extends ConsumerWidget {
  const PollsAdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final polls = ref.watch(pollsProvider).value ?? const [];
    return Scaffold(
      appBar: AppBar(title: const Text('Oylamalar')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        backgroundColor: AppColors.purple,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Yeni Oylama'),
        onPressed: () => showPollSheet(context),
      ),
      body: Constrained(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: [
          if (polls.isEmpty) const EmptyState(icon: Icons.how_to_vote_outlined, text: 'Henüz oylama yok'),
          for (final p in polls) PollCard(poll: p, admin: true),
        ]),
      ),
    );
  }
}
