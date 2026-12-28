import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../services/spatial_audio.dart';

class SpatialAudioControls extends StatelessWidget {
  const SpatialAudioControls({
    super.key,
    required this.mode,
    required this.onChanged,
  });

  final SpatialAudioMode mode;
  final ValueChanged<SpatialAudioMode> onChanged;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Spatial stereo',
              style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final option in SpatialAudioMode.values)
                Semantics(
                  selected: mode == option,
                  inMutuallyExclusiveGroup: true,
                  child: Button(
                    style: mode == option
                        ? ButtonVariance.primary
                        : ButtonVariance.outline,
                    onPressed: () => onChanged(option),
                    child: Text(option.label),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(mode.description,
              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.mutedForeground)),
        ],
      );
}
