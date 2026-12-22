import 'package:flutter_test/flutter_test.dart';
import 'package:orchid/app.dart';
import 'package:orchid/screens/replay_screen.dart';
import 'package:orchid/screens/settings_screen.dart';
import 'package:orchid/services/orchid_account.dart';
import 'package:orchid/services/addon_service.dart';
import 'package:orchid/services/discord_presence.dart';
import 'package:orchid/services/player_service.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Account extends OrchidAccount {
  @override
  Future<Map<String, dynamic>> replay(
          {required int year, required int month}) async =>
      {
        'stats': {'plays': 2}
      };
}

void main() {
  testWidgets(
      'short desktop windows scroll Replay and settings above the floating player',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final account = _Account(),
        addons = AddonService(),
        player = PlayerService(addonService: addons),
        discord = OrchidDiscordPresence(player);
    addTearDown(account.dispose);
    addTearDown(player.dispose);
    addTearDown(discord.dispose);
    for (final width in [850.0, 1100.0]) {
      t.view.physicalSize = Size(width, 420);
      Future<void> check(Widget page, Finder last) async {
        await t.pumpWidget(OrchidApp(
            key: UniqueKey(),
            home: Padding(
                padding: const EdgeInsets.only(left: 268), child: page)));
        await t.pumpAndSettle();
        await t.drag(find.byType(ListView).first, const Offset(0, -2400));
        await t.pumpAndSettle();
        expect(t.getBottomLeft(last.first).dy, lessThan(420 - 98));
      }

      await check(ReplayScreen(account: account),
          find.textContaining('No genre metadata'));
      await check(
          SettingsScreen(
              account: account,
              addonService: addons,
              discord: discord,
              addons: const [],
              onAddonsChanged: (_) {},
              onBack: () {}),
          find.text('App Info'));
    }
    await t.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
}
