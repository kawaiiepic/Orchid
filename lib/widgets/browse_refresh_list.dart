import 'package:flutter/cupertino.dart';
import 'orchid_style.dart';

/// Keep Home and Discover scroll positions while refreshing their content.
class BrowseRefreshList extends StatelessWidget {
  const BrowseRefreshList({
    super.key,
    required this.children,
    required this.padding,
    required this.onRefresh,
    this.controller,
  });

  final List<Widget> children;
  final EdgeInsets padding;
  final Future<void> Function() onRefresh;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    if (!OrchidStyle.isIOS) {
      return ListView(
          controller: controller, padding: padding, children: children);
    }
    return CustomScrollView(
      controller: controller,
      physics:
          const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
      slivers: [
        CupertinoSliverRefreshControl(onRefresh: onRefresh),
        SliverPadding(
            padding: padding, sliver: SliverList.list(children: children)),
      ],
    );
  }
}
