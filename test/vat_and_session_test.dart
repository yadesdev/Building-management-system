import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:building_management_system/models/room.dart';
import 'package:building_management_system/screens/dashboard.dart';
import 'package:building_management_system/services/remembered_login_service.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('monthly VAT counts occupied registered offices only', () {
    final dashboard = DashboardScreen(
      rooms: [
        Room(
          code: 'VAT-1',
          block: 'A',
          floor: '1',
          area: 40,
          rent: 1000,
          vatRegistered: true,
          vatRate: 15,
          tenantName: 'Tenant One',
        ),
        Room(
          code: 'VAT-2',
          block: 'A',
          floor: '1',
          area: 40,
          rent: 2000,
          vatRegistered: true,
          vatRate: 5,
          tenantName: 'Tenant Two',
        ),
        Room(
          code: 'VACANT',
          block: 'A',
          floor: '1',
          area: 40,
          rent: 3000,
          vatRegistered: true,
        ),
      ],
    );

    expect(dashboard.monthlyVat, 250);
    expect(dashboard.vatRegisteredOffices, 2);
  });

  test('remember-me persists only an on-device session flag', () async {
    expect(await RememberedLoginService.isRemembered(), isFalse);

    await RememberedLoginService.setRemembered(true);
    expect(await RememberedLoginService.isRemembered(), isTrue);

    await RememberedLoginService.clear();
    expect(await RememberedLoginService.isRemembered(), isFalse);
  });
}
