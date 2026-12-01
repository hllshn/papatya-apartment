/// Veri tutarlılığı: onaylanmış her ödeme bildiriminin bir ödeme kaydı olmalı.
library;

import '../data/models.dart';

/// Bildirimden oluşan ödemenin sabit kimliği → aynı bildirim iki kez ödemeye dönüşemez.
String noticePaymentId(String noticeId) => 'notice_$noticeId';

/// Onaylanmış ama ödemesi olmayan bildirimler için eksik ödeme kayıtlarını üretir.
List<Payment> missingNoticePayments({
  required List<PaymentNotice> notices,
  required List<Payment> payments,
  required List<AppUser> users,
}) {
  final linked = {for (final p in payments) ?p.noticeId, for (final p in payments) p.id};
  return [
    for (final n in notices)
      if (n.status == NoticeStatus.approved && !linked.contains(n.id) && !linked.contains(noticePaymentId(n.id)))
        Payment(
          id: noticePaymentId(n.id),
          unitId: n.unitId,
          amount: n.amount,
          date: n.date,
          payerName: n.senderName,
          note: n.note,
          attachmentIds: n.attachmentIds,
          noticeId: n.id,
          target: n.target,
          party: users.where((u) => u.uid == n.uid).firstOrNull?.residentType,
        ),
  ];
}
