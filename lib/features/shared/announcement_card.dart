import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import 'attachments.dart';
import 'widgets.dart';

/// Duyuru kartı. [onDelete] verilirse (yönetici) silme düğmesi görünür.
class AnnouncementCard extends StatelessWidget {
  const AnnouncementCard(this.a, {super.key, this.onDelete});
  final Announcement a;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const CircleIcon(Icons.campaign, color: AppColors.blue, size: 38),
              const SizedBox(width: 10),
              Expanded(child: Text(a.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
              Text(fmtDate(a.createdAt), style: const TextStyle(color: AppColors.muted, fontSize: 12)),
              if (onDelete != null)
                IconButton(
                  tooltip: 'Duyuruyu sil',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.delete_outline, color: AppColors.red),
                  onPressed: onDelete,
                ),
            ]),
            const SizedBox(height: 8),
            SelectableText(a.body, style: const TextStyle(height: 1.4)),
            if (a.attachmentIds.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: AttachmentList(ids: a.attachmentIds)),
          ]),
        ),
      );
}
