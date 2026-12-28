import 'grouped.dart';
import 'orchid_style.dart';
import 'orchid_adaptive_controls.dart';
import 'dart:typed_data';

import 'package:crop_your_image/crop_your_image.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

/// A square avatar editor shared with Petal's cropping approach.
/// Upload only after the user confirms the crop.
class AvatarCropDialog extends StatefulWidget {
  final Uint8List image;
  final Future<void> Function(Uint8List image) onSave;

  const AvatarCropDialog({
    super.key,
    required this.image,
    required this.onSave,
  });

  @override
  State<AvatarCropDialog> createState() => _AvatarCropDialogState();
}

class _AvatarCropDialogState extends State<AvatarCropDialog> {
  final CropController _controller = CropController();
  bool _saving = false;
  String? _error;

  Future<void> _save(Uint8List image) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(image);
      if (mounted) closeOverlay(context);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final side = (size.width - 72).clamp(120.0, 420.0).toDouble();
    return Center(
        child: ConstrainedBox(
            constraints: BoxConstraints(
                maxHeight: size.height * .88, maxWidth: side + 40),
            child: MenuSurface(
                solid: true,
                radius: OrchidStyle.isPhonePlatform ? 30 : 18,
                child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text('Profile picture',
                          style: TextStyle(
                              fontSize: 20, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 18),
                      ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: SizedBox.square(
                            dimension: side,
                            child: Crop(
                              image: widget.image,
                              controller: _controller,
                              aspectRatio: 1,
                              withCircleUi: true,
                              onCropped: (result) {
                                switch (result) {
                                  case CropSuccess(:final croppedImage):
                                    _save(croppedImage);
                                  case CropFailure():
                                    if (mounted) {
                                      setState(() => _error =
                                          'Could not crop the selected image.');
                                    }
                                }
                              },
                            ),
                          )),
                      if (_error != null)
                        Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Text(_error!, maxLines: 3).small()),
                      const SizedBox(height: 16),
                      Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            OrchidAdaptiveControls.button(
                                onPressed: _saving
                                    ? null
                                    : () => closeOverlay(context),
                                child: const Text('Cancel')),
                            OrchidAdaptiveControls.button(
                                prominent: true,
                                onPressed:
                                    _saving ? null : () => _controller.crop(),
                                child: Text(_saving ? 'Saving…' : 'Save')),
                          ]),
                    ])))));
  }
}
