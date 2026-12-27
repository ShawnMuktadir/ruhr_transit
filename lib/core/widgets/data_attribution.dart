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

  /// The part of the credit shown as a link; it is in every language.
  static const linkText = 'www.vrr.de';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final text = AppLocalizations.of(context).dataAttribution;
    final style = theme.textTheme.bodySmall?.copyWith(
      height: 1.2,
      color: scheme.onSurfaceVariant,
    );
    // The address looks like a link: the app's colour, underlined.
    final at = text.indexOf(linkText);
    final content = at < 0
        ? Text(text, style: style, textAlign: TextAlign.center)
        : Text.rich(
            TextSpan(
              children: [
                TextSpan(text: text.substring(0, at)),
                TextSpan(
                  text: linkText,
                  style: TextStyle(
                    color: scheme.primary,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.underline,
                    decorationColor: scheme.primary,
                  ),
                ),
                TextSpan(text: text.substring(at + linkText.length)),
              ],
            ),
            style: style,
            textAlign: TextAlign.center,
          );
    final credit = Semantics(
      link: true,
      child: InkWell(
        onTap: () => _open(context),
        borderRadius: BorderRadius.circular(12),
        // Compact: it sits under every data screen, and on a small phone
        // its three lines took about a tenth of the height. The wording is
        // VRR's and stays whole; only the space around it shrinks.
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 16,
            vertical: inline ? 12 : 6,
          ),
          child: content,
        ),
      ),
    );
    if (!inline) return SafeArea(child: credit);
    // At the end of a page a quiet tonal box sets it apart from the content
    // above, so it is noticed and reads as something to tap.
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Material(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: credit,
      ),
    );
  }
}
