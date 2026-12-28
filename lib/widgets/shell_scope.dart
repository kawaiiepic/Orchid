import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../screens/profile_screen.dart' show ProfileAvatar;
import '../services/orchid_account.dart';
import 'orchid_style.dart';

/// Gives every tab root the account button shown beside its title.
class ShellScope extends InheritedWidget {
  const ShellScope(
      {super.key,
      required this.account,
      required this.openSettings,
      required super.child});

  final OrchidAccount account;
  final VoidCallback openSettings;

  static ShellScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellScope>();

  @override
  bool updateShouldNotify(ShellScope old) => account != old.account;
}

/// Account avatar that opens Settings.
class AccountButton extends StatelessWidget {
  const AccountButton({super.key, this.size = 38});
  final double size;

  @override
  Widget build(BuildContext context) {
    final shell = ShellScope.maybeOf(context);
    if (shell == null) return const SizedBox.shrink();
    return Semantics(
        button: true,
        container: true,
        label: 'Account settings',
        child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: shell.openSettings,
                child: SizedBox.square(
                    dimension: 44,
                    child: Center(
                        child: ProfileAvatar(
                            account: shell.account, size: size))))));
  }
}

/// Large title at the top of a tab. Phones also show the account button.
class RootHeader extends StatelessWidget {
  const RootHeader(this.title, {super.key, this.actions = const []});
  final String title;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < 850;
    return SizedBox(
        height: 48,
        child: Row(children: [
          Expanded(
              child: Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: OrchidStyle.heading)),
          ...actions,
          if (phone) ...[
            if (actions.isNotEmpty) const SizedBox(width: 8),
            const AccountButton(),
          ],
        ]));
  }
}
