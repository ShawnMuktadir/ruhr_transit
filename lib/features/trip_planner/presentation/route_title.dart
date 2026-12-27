import 'package:flutter/material.dart';
import 'package:ruhr_transit/core/l10n/gen/app_localizations.dart';
import 'package:ruhr_transit/core/widgets/page_title.dart';
import 'package:ruhr_transit/core/widgets/place_name.dart';

/// "Berlin, S+U Hauptbahnhof" over "→ Passau, Hauptbahnhof" in an app bar:
/// with towns, so both ends of a trip can be read. A stop on the way goes
/// before the destination: "→ via Gelsenkirchen, Hbf → Essen, Hbf".
abstract final class RouteTitle {
  static AppBar appBar(
    BuildContext context, {
    required String from,
    required String to,
    String? via,
    List<Widget> actions = const [],
    PreferredSizeWidget? bottom,
    VoidCallback? onTitleTap,
    String? titleTapHint,
  }) => PageTitle.appBar(
    context,
    title: from.isolatedIn(context),
    subtitle: [
      if (via != null) ...[
        routeArrow(context),
        AppLocalizations.of(context).tripViaStop(via.isolatedIn(context)),
      ],
      routeArrow(context),
      to.isolatedIn(context),
    ].join(' '),
    semanticsLabel: via == null ? '$from → $to' : '$from → $via → $to',
    actions: actions,
    bottom: bottom,
    onTitleTap: onTitleTap,
    titleTapHint: titleTapHint,
  );
}
