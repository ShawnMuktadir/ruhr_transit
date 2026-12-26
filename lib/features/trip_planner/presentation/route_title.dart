import 'package:flutter/material.dart';
import 'package:ruhr_transit/core/widgets/page_title.dart';
import 'package:ruhr_transit/core/widgets/place_name.dart';

/// "Berlin, S+U Hauptbahnhof" over "→ Passau, Hauptbahnhof" in an app bar:
/// with towns, so both ends of a trip can be read.
abstract final class RouteTitle {
  static AppBar appBar(
    BuildContext context, {
    required String from,
    required String to,
    List<Widget> actions = const [],
    PreferredSizeWidget? bottom,
    VoidCallback? onTitleTap,
    String? titleTapHint,
  }) => PageTitle.appBar(
    context,
    title: from.isolatedIn(context),
    subtitle: '${routeArrow(context)} ${to.isolatedIn(context)}',
    semanticsLabel: '$from → $to',
    actions: actions,
    bottom: bottom,
    onTitleTap: onTitleTap,
    titleTapHint: titleTapHint,
  );
}
