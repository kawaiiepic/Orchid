import 'dart:convert';
import 'package:orchid/widgets/avatar_crop_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orchid/app.dart';
import 'package:orchid/screens/replay_screen.dart';
import 'package:orchid/screens/settings_screen.dart';
import 'package:orchid/services/addon_service.dart';
import 'package:orchid/services/discord_presence.dart';
import 'package:orchid/services/orchid_account.dart';
import 'package:orchid/services/player_service.dart';
import 'package:orchid/widgets/orchid_style.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _History extends OrchidAccount {
  (int, int)? requested;
  @override
  Future<Map<String, dynamic>> replay(
      {required int year, required int month}) async {
    requested = (year, month);
    return {
      'periods': ['2024-03', '2024-12'],
      'stats': {'plays': month == 0 ? 98 : 24}
    };
  }
}

void main() {
  testWidgets(
      'Dismissing the compact profile editor leaves the avatar unchanged',
      (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 568);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final image = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=');
    var saved = false;
    await t.pumpWidget(OrchidApp(
        home: Builder(
            builder: (context) => Center(
                child: GhostButton(
                    onPressed: () =>
                        showOverlay(context, const DialogConfiguration(),
                            builder: (_) => AvatarCropDialog(
                                image: image,
                                onSave: (_) async {
                                  saved = true;
                                })),
                    child: const Text('Edit'))))));
    await t.tap(find.text('Edit'));
    await t.pumpAndSettle();
    expect(find.text('Save'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(find.byType(AvatarCropDialog), findsNothing);
    expect(saved, isFalse);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets(
      'Replay switches between a month and the full year on a compact phone',
      (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 568);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final account = _History();
    addTearDown(account.dispose);
    await t.pumpWidget(OrchidApp(home: ReplayScreen(account: account)));
    await t.pumpAndSettle();
    expect(account.requested, (2024, 12));
    await t.tap(find.text('Dec 2024'));
    await t.pumpAndSettle();
    await t.tap(find.text('Full year · 2024'));
    await t.pumpAndSettle();
    expect(account.requested, (2024, 0));
    expect(find.text('98'), findsOneWidget);
    await t.tap(find.text('2024'));
    await t.pumpAndSettle();
    await t.tap(find.text('March 2024'));
    await t.pumpAndSettle();
    expect(account.requested, (2024, 3));
    await t.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  testWidgets(
      'iOS preferences keep timing and type controls reachable on a small phone',
      (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 568);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final account = _History(),
        addons = AddonService(),
        player = PlayerService(addonService: addons),
        discord = OrchidDiscordPresence(player);
    addTearDown(account.dispose);
    addTearDown(player.dispose);
    addTearDown(discord.dispose);
    await t.pumpWidget(OrchidApp(
        home: SettingsScreen(
            account: account,
            addons: const [],
            addonService: addons,
            discord: discord,
            onAddonsChanged: (_) {},
            onBack: () {})));
    await t.pumpAndSettle();
    await t.tap(find.text('Lyrics'));
    await t.pumpAndSettle();
    expect(find.text('In the afterglow'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Weight'), 300,
        scrollable: find.byType(Scrollable).first);
    await t.pumpAndSettle();
    expect(find.text('Bold'), findsOneWidget);
    await t.tap(find.byType(OrchidBackButton));
    await t.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}
