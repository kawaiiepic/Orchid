import 'package:flutter_test/flutter_test.dart';
import 'package:orchid/services/orchid_account.dart';

void main() {
  test('account and music requests use separate hosts', () {
    expect(
      OrchidAccount.apiUri('/users/verify').toString(),
      '${OrchidAccount.baseUrl}/users/verify',
    );
    expect(
      OrchidAccount.apiUri('/library').toString(),
      '${OrchidAccount.orchidBaseUrl}/library',
    );
    expect(
      OrchidAccount.apiUri('/connect/devices').toString(),
      '${OrchidAccount.orchidBaseUrl}/connect/devices',
    );
    expect(
      OrchidAccount.apiUri('/apple/search?term=A%20B').queryParameters['term'],
      'A B',
    );
  });
}
