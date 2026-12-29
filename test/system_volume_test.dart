import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orchid/services/addon_service.dart';
import 'package:orchid/services/player_service.dart';
import 'package:orchid/widgets/volume_builder.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('on iPhone the slider is the phone volume', (tester) async {
    SharedPreferences.setMockInitialValues({});
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    const channel = MethodChannel('orchid/system_volume');
    final messenger = tester.binding.defaultBinaryMessenger;
    var phone = .3;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'set') phone = call.arguments as double;
      return call.method == 'unwatch' || call.method == 'set' ? null : phone;
    });
    Future<void> button(double value) async {
      phone = value;
      await messenger.handlePlatformMessage(channel.name,
          channel.codec.encodeMethodCall(MethodCall('changed', value)), (_) {});
      await tester.pump();
    }

    final player = PlayerService(addonService: AddonService());
    addTearDown(player.dispose);
    late ValueChanged<double> drag;
    await tester.pumpWidget(ShadcnApp(home: VolumeBuilder(player: player,
        builder: (_, volume, onChanged) {
      drag = onChanged;
      return Text('$volume');
    })));
    await tester.pump();
    expect(find.text('0.3'), findsOneWidget);

    await button(.5);
    expect(find.text('0.5'), findsOneWidget);

    // A late report of an earlier step does not pull the slider back.
    drag(.8);
    await button(.6);
    expect(find.text('0.8'), findsOneWidget);
    // Once the drag settles, the phone has the last word.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.text('0.6'), findsOneWidget);
    // Orchid itself stays at full level, so the two never multiply.
    expect(player.volume, 1);

    await tester.pumpWidget(const SizedBox());
    expect(calls.last, 'unwatch');
    debugDefaultTargetPlatformOverride = null;
  });
}
