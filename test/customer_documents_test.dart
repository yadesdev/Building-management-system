import 'dart:io';

import 'package:building_management_system/database/store.dart';
import 'package:building_management_system/models/room.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'uploads append to one customer and persist across database reopen',
    () async {
      final directory = await Directory.systemTemp.createTemp('bms-documents-');
      addTearDown(() => directory.delete(recursive: true));
      final dbPath = '${directory.path}/building.sqlite';
      await Store.open(customPath: dbPath);
      addTearDown(() async {
        if (Store.db.isOpen) await Store.db.close();
      });

      final roomId = await Store.insertRoom(
        Room(code: 'A-101', block: 'A', floor: '1', area: 40, rent: 2500),
      );
      await Store.upsertTenant(roomId, {
        'name': 'Customer',
        'identity_path': '/docs/primary.pdf',
        'rent': 2500.0,
      });
      final tenantId = (await Store.rooms()).single.tenantId!;

      await Future.wait([
        Store.addTenantDocuments(
          tenantId: tenantId,
          paths: ['/docs/passport.pdf', '/docs/license.jpg'],
        ),
        Store.addTenantDocuments(
          tenantId: tenantId,
          paths: ['/docs/permit.pdf'],
        ),
      ]);
      await Store.db.close();
      await Store.open(customPath: dbPath);

      final room = (await Store.rooms()).single;
      expect(room.identityPath, '/docs/primary.pdf');
      expect(
        room.otherDocumentPaths,
        unorderedEquals([
          '/docs/passport.pdf',
          '/docs/license.jpg',
          '/docs/permit.pdf',
        ]),
      );

      await Store.upsertTenant(roomId, {'rent': 2500.0}, remove: true);
      await Store.upsertTenant(roomId, {
        'name': 'Next customer',
        'rent': 2500.0,
      });
      await expectLater(
        Store.addTenantDocuments(tenantId: tenantId, paths: ['/docs/late.pdf']),
        throwsStateError,
      );
      expect((await Store.rooms()).single.otherDocumentPaths, isEmpty);
    },
  );
}
