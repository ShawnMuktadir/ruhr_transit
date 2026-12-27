import 'package:flutter/material.dart';
import 'package:ruhr_transit/core/l10n/gen/app_localizations.dart';
import 'package:ruhr_transit/core/platform/open_link.dart';
import 'package:ruhr_transit/core/widgets/show_message.dart';

/// VRR source credit, with the link to vrr.de. The API usage agreement
/// requires both wherever VRR data is used: screens that show it use this
/// as their `bottomNavigationBar`, so it stays in view; the planner, which
/// only asks for a trip, puts [DataAttribution.inline] at its end.
class DataAttribution extends StatelessWidget {
  const DataAttribution({super.key}) : inline = false;

  /// The credit as the last item of a scrolling page.
  const DataAttribution.inline({super.key}) : inline = true;

  final bool inline;

  static final vrr = Uri.parse('https://www.vrr.de');

  Future<void> _open(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final failed = AppLocalizations.of(context).vrrLinkFailed;
    if (!await openLink(vrr)) messenger.showMessage(failed);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final credit = Semantics(
      link: true,
      child: InkWell(
        onTap: () => _open(context),
        borderRadius: BorderRadius.circular(8),
        // Compact: it sits under every data screen, and on a small phone
        // its three lines took about a tenth of the height. The wording is
        // VRR's and stays whole; only the space around it shrinks.
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, inline ? 24 : 6, 16, inline ? 8 : 6),
          child: Text(
            AppLocalizations.of(context).dataAttribution,
            style: theme.textTheme.bodySmall?.copyWith(
              height: 1.2,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
    return inline ? credit : SafeArea(child: credit);
  }
}
