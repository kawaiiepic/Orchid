import 'package:flutter/widgets.dart';

import '../services/player_service.dart';
import '../services/system_volume.dart';

/// Builds a slider for the volume that this device should control.
class VolumeBuilder extends StatefulWidget {
  const VolumeBuilder({super.key, required this.player, required this.builder});

  final PlayerService player;
  final Widget Function(
      BuildContext context, double volume, ValueChanged<double> onChanged) builder;

  @override
  State<VolumeBuilder> createState() => _VolumeBuilderState();
}

class _VolumeBuilderState extends State<VolumeBuilder> {
  final _system = SystemVolume.instance;

  @override
  void initState() {
    super.initState();
    _system.watch();
  }

  @override
  void dispose() {
    _system.unwatch();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([widget.player, _system.level]),
      builder: (context, _) {
        final phone = _system.level.value;
        return widget.builder(
            context,
            (phone ?? widget.player.volume).clamp(0.0, 1.0),
            phone == null ? widget.player.setVolume : _system.set);
      });
}
