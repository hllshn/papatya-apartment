import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:papatya_apt/data/demo_repository.dart';
import 'package:papatya_apt/data/models.dart';
import 'package:papatya_apt/data/providers.dart';
import 'package:papatya_apt/main.dart';

void main() {
  testWidgets('dairesiz yönetici, kayıtta seçtiği daireye otomatik bağlanır', (tester) async {
    await initializeDateFormatting('tr_TR');
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    final repo = DemoRepository();
    final mgr = (await repo.users().first).firstWhere((u) => u.uid == DemoRepository.managerUid);
    await repo.updateOwnProfile(AppUser.fromMap(mgr.uid, {
      ...mgr.toMap(),
      'unitId': null,
      'residentId': null,
      'requestedUnitNo': 5,
      'requestedType': 'tenant',
    }));
    await tester.pumpWidget(ProviderScope(overrides: [repositoryProvider.overrideWithValue(repo)], child: const PapatyaApp()));
    await tester.pumpAndSettle();
    repo.signInAs(DemoRepository.managerUid);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    final u = (await repo.users().first).firstWhere((u) => u.uid == DemoRepository.managerUid);
    expect(u.unitId, 'd05');
    expect(u.role, UserRole.manager);
    expect(find.textContaining('Benim Dairem'), findsOneWidget);
  });
}
