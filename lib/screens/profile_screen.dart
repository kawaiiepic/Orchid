import '../widgets/feature_artwork.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:flutter/cupertino.dart' as ios;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:file_picker/file_picker.dart';
import '../services/orchid_account.dart';
import '../widgets/avatar_crop_dialog.dart';
import '../widgets/orchid_style.dart';
import '../widgets/orchid_adaptive_controls.dart';

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({super.key, required this.account, required this.size});
  final OrchidAccount account;
  final double size;
  @override
  Widget build(BuildContext context) {
    final name = account.username?.trim() ?? '';
    final image = account.avatarUrl;
    final fallback = Center(
        child: name.isEmpty
            ? Icon(ios.CupertinoIcons.person_fill,
                color: OrchidStyle.musicText, size: size * .48)
            : Text(name.characters.first.toUpperCase(),
                style: TextStyle(
                    fontSize: size * .46,
                    fontWeight: FontWeight.w600,
                    color: OrchidStyle.musicText)));
    return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFBB91FB), Color(0xFF6A48C0)]),
            border: Border.all(width: 1.5, color: const Color(0xABFFFFFF))),
        child: ClipOval(
            child: image == null
                ? fallback
                : Image.network(image,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => fallback)));
  }
}

class ProfileScreen extends StatefulWidget {
  final OrchidAccount account;
  final bool embedded;
  final String section;
  const ProfileScreen(
      {super.key,
      required this.account,
      this.embedded = false,
      this.section = 'all'});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final email = TextEditingController(),
      password = TextEditingController(),
      username = TextEditingController();
  bool registering = false, busy = false;
  String? error;
  String? avatarStatus;
  @override
  void initState() {
    super.initState();
    widget.account.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.account.removeListener(_changed);
    email.dispose();
    password.dispose();
    username.dispose();
    super.dispose();
  }

  void _submit() {
    if (busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final account = widget.account;
    _run(() => registering
        ? account.register(
            username.text.trim(), email.text.trim(), password.text)
        : account.login(email.text.trim(), password.text));
  }

  Widget _accountInput(TextEditingController controller, String hint,
      {bool password = false}) {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      return OrchidGlassPanel(
          radius: 22,
          child: ios.CupertinoTextField(
            controller: controller,
            textInputAction:
                password ? ios.TextInputAction.done : ios.TextInputAction.next,
            autocorrect: false,
            autofillHints: [
              password
                  ? (registering
                      ? ios.AutofillHints.newPassword
                      : ios.AutofillHints.password)
                  : controller == email
                      ? ios.AutofillHints.email
                      : ios.AutofillHints.username
            ],
            onSubmitted: password ? (_) => _submit() : null,
            keyboardType: controller == email
                ? ios.TextInputType.emailAddress
                : ios.TextInputType.text,
            prefix: Padding(
                padding: const EdgeInsets.only(left: 16),
                child: Icon(
                    password
                        ? ios.CupertinoIcons.lock
                        : controller == email
                            ? ios.CupertinoIcons.mail
                            : ios.CupertinoIcons.person,
                    size: 19,
                    color: Theme.of(context).colorScheme.mutedForeground)),
            placeholder: hint,
            obscureText: password,
            padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 14),
            decoration: null,
            style: DefaultTextStyle.of(context).style.copyWith(
                fontSize: 16, color: Theme.of(context).colorScheme.foreground),
            placeholderStyle: DefaultTextStyle.of(context).style.copyWith(
                fontSize: 16,
                color: Theme.of(context).colorScheme.mutedForeground),
          ));
    }
    return TextField(
        controller: controller,
        obscureText: password,
        placeholder: Text(hint),
        onSubmitted: password ? (_) => _submit() : null);
  }

  Future<void> _chooseAvatar() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
        withData: true,
      );
      if (!mounted || result == null || result.files.isEmpty) return;
      final file = result.files.single;
      // Desktop file_picker may return a path without eagerly loading bytes.
      // XFile works for Linux/Windows/mobile/web without a dart:io dependency.
      final bytes = file.bytes ?? await file.xFile.readAsBytes();
      if (!mounted) return;
      if (bytes.isEmpty) {
        setState(() => error = 'Could not read the selected image.');
        return;
      }
      if (bytes.lengthInBytes > 10 * 1024 * 1024) {
        setState(() => error = 'Please choose an image smaller than 10 MB.');
        return;
      }
      setState(() {
        error = null;
        avatarStatus = null;
      });
      // Match Petal's circular crop workflow, but upload the account avatar
      // (not Petal's separate viewing-profile avatar).
      showOverlay(
        context,
        const DialogConfiguration(),
        builder: (_) => AvatarCropDialog(
          image: bytes,
          onSave: (cropped) async {
            if (cropped.lengthInBytes > 5 * 1024 * 1024) {
              throw StateError('Cropped avatar must be smaller than 5 MB.');
            }
            // crop_your_image 2.x preserves JPEG/PNG/WebP source encoding.
            // Sending JPEG bytes labeled PNG can break serving the new avatar.
            final mime = OrchidAccount.avatarMimeType(cropped);
            if (mime == null) {
              throw StateError(
                  'Unsupported cropped image format. Choose a PNG or JPEG.');
            }
            try {
              await widget.account.uploadAccountAvatar(cropped, mime);
              if (mounted) {
                setState(() {
                  error = null;
                  avatarStatus = 'Profile picture updated.';
                });
              }
            } catch (uploadError) {
              debugPrint('[Orchid Avatar] Upload failed: $uploadError');
              rethrow;
            }
          },
        ),
      );
    } catch (e) {
      if (mounted) setState(() => error = 'Could not select an avatar: $e');
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.account;
    final children = <Widget>[
      if (widget.section == 'connections' && !a.signedIn)
        const Text('Sign in to connect services.').muted()
      else if (a.loading)
        const Text('Loading account…')
      else if (!a.signedIn) ...[
        Center(
            child: Container(
                decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: const [
                      BoxShadow(
                          color: Color(0x456A38C9),
                          blurRadius: 50,
                          spreadRadius: 6,
                          offset: Offset(0, 12))
                    ]),
                child: Image.asset('assets/branding/orchid_icon.png',
                    width: 96, height: 96, filterQuality: FilterQuality.high))),
        const SizedBox(height: 18),
        const Text('Orchid',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 42,
                fontWeight: FontWeight.w800,
                letterSpacing: -1.8)),
        const SizedBox(height: 6),
        Text(
                registering
                    ? 'Create a Petal account to start listening.'
                    : 'Sign in with your Petal account.',
                textAlign: TextAlign.center)
            .muted(),
        const SizedBox(height: 32),
        if (registering) ...[
          _accountInput(username, 'Username'),
          const SizedBox(height: 12),
        ],
        _accountInput(email, 'Email address'),
        const SizedBox(height: 12),
        _accountInput(password, 'Password', password: true),
        const SizedBox(height: 14),
        DecoratedBox(
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: OrchidStyle.liquid(context) && !busy
                    ? const LinearGradient(
                        colors: [Color(0xFF7842DA), Color(0xFF9B48CF)])
                    : null),
            child: SizedBox(
                height: 48,
                child: OrchidAdaptiveControls.button(
                    prominent: true,
                    useShadcn: true,
                    onPressed: busy ? null : _submit,
                    child: Center(
                        child: busy
                            ? const OrchidLoadingIndicator()
                            : Text(
                                registering ? 'Create account' : 'Sign in'))))),
        const SizedBox(height: 8),
        GhostButton(
            onPressed: busy
                ? null
                : () => setState(() {
                      registering = !registering;
                      password.clear();
                      error = null;
                    }),
            child: Center(
                child: Text(
                    registering
                        ? 'Already have a Petal account? Sign in'
                        : 'Create a Petal account',
                    textAlign: TextAlign.center))),
      ] else ...[
        if (widget.section != 'connections') ...[
          FeatureArtwork(FeatureArt.profile,
              child: Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(vertical: 28, horizontal: 18),
                  child: Column(children: [
                    ProfileAvatar(account: a, size: 88),
                    const SizedBox(height: 12),
                    Text(a.username ?? 'Account',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                            color: OrchidStyle.musicText,
                            letterSpacing: -.6,
                            shadows: [
                              Shadow(color: Color(0xAA210C3F), blurRadius: 10)
                            ])),
                    if (a.email != null)
                      Text(a.email!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: OrchidStyle.musicText,
                              fontSize: 15,
                              shadows: [
                                Shadow(color: Color(0xAA210C3F), blurRadius: 8)
                              ])),
                  ]))),
          const SizedBox(height: 18),
          OrchidAdaptiveControls.button(
              onPressed: busy ? null : _chooseAvatar,
              child: const Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(ios.CupertinoIcons.camera_fill, size: 19),
                SizedBox(width: 8),
                Text('Change avatar')
              ])),
          const SizedBox(height: 12),
          ios.CupertinoButton(
              onPressed: busy ? null : () => _run(a.logout),
              child: Text('Sign out',
                  style: DefaultTextStyle.of(context)
                      .style
                      .copyWith(color: const Color(0xFFDC3A45), fontSize: 17))),
        ],
        if (widget.section != 'account') ...[
          if (!widget.embedded || MediaQuery.sizeOf(context).width >= 850)
            const Text('Connected services').large().semiBold(),
          const SizedBox(height: 10),
          OrchidGlassPanel(
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Container(
                              width: 38,
                              height: 38,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                  color: const Color(0xFFCC2633),
                                  borderRadius: BorderRadius.circular(12)),
                              child: const Icon(ios.CupertinoIcons.waveform,
                                  color: Color(0xFFFFFFFF), size: 24)),
                          const SizedBox(width: 12),
                          const Text('Last.fm').large().semiBold(),
                        ]),
                        const SizedBox(height: 5),
                        Text(a.lastfmConnected
                                ? 'Connected as ${a.lastfmUsername}'
                                : 'Connect Last.fm to scrobble music you play.')
                            .muted(),
                        const SizedBox(height: 12),
                        if (a.lastfmConnected)
                          OrchidAdaptiveControls.button(
                              onPressed:
                                  busy ? null : () => _run(a.unlinkLastfm),
                              child: const Text('Disconnect'))
                        else ...[
                          OrchidAdaptiveControls.button(
                              prominent: true,
                              onPressed:
                                  busy ? null : () => _run(a.startLastfm),
                              child: const Text('Authorize Last.fm')),
                          if (a.connecting) ...[
                            const SizedBox(height: 10),
                            const Text(
                                    'After approving access in your browser, return here.')
                                .small()
                                .muted(),
                            const SizedBox(height: 8),
                            OrchidAdaptiveControls.button(
                                onPressed:
                                    busy ? null : () => _run(a.completeLastfm),
                                child:
                                    const Text('I approved, finish linking')),
                          ]
                        ],
                      ]))),
        ],
      ],
      if (avatarStatus != null) ...[
        const SizedBox(height: 14),
        Text(avatarStatus!).small()
      ],
      if (error != null) ...[
        const SizedBox(height: 14),
        Text(error!,
                style:
                    TextStyle(color: Theme.of(context).colorScheme.destructive))
            .small()
      ],
    ];
    if (!widget.embedded && !a.signedIn) {
      final scheme = Theme.of(context).colorScheme;
      return DecoratedBox(
          decoration: BoxDecoration(
              gradient: RadialGradient(
                  center: const Alignment(.08, -.58),
                  radius: 1.12,
                  colors: [
                Color.alphaBlend(
                    OrchidStyle.pink.withValues(alpha: .25), scheme.background),
                Color.alphaBlend(
                    scheme.primary.withValues(alpha: .15), scheme.background),
                scheme.background
              ])),
          child: LayoutBuilder(
              builder: (context, bounds) => SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: bounds.maxHeight),
                      child: Center(
                          child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 380),
                              child: Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 32),
                                  child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: children))))))));
    }
    return widget.embedded
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch, children: children)
        : ListView(padding: const EdgeInsets.all(20), children: children);
  }
}
