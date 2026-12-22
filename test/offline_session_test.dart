import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:orchid/services/orchid_account.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('only the same previously verified session can reopen offline',
      () async {
    SharedPreferences.setMockInitialValues({'orchid_petal_token': 'sessionA'});
    final prefs = await SharedPreferences.getInstance();
    var status = 200;
    Future<OrchidAccount> restore() async {
      final account = OrchidAccount();
      await http.runWithClient(
          account.restore,
          () => MockClient((request) async {
                if (status == 0) throw http.ClientException('Offline');
                if (status == 401) return http.Response('Unauthorized', 401);
                return http.Response('{"user":{"username":"listener"}}', 200);
              }));
      return account;
    }

    final verified = await restore();
    expect(verified.signedIn, isTrue);
    expect(verified.downloadAccount, isNotNull);
    status = 0;
    final offline = await restore();
    expect(offline.signedIn, isFalse);
    expect(offline.downloadAccount, verified.downloadAccount);
    await prefs.setString('orchid_petal_token', 'sessionB');
    expect((await restore()).downloadAccount, isNull);
    await prefs.setString('orchid_petal_token', 'sessionA');
    status = 401;
    final rejected = await restore();
    expect(rejected.hasStoredSession, isFalse);
    expect(rejected.downloadAccount, isNull);
    expect(prefs.containsKey('orchid_download_account'), isFalse);
  });
}
