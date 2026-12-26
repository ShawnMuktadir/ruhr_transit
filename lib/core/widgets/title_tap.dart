import 'package:flutter/material.dart';
import 'package:ruhr_transit/core/l10n/gen/app_localizations.dart';
import 'package:ruhr_transit/core/widgets/scroll_move.dart';

/// Makes an app bar title tappable. A tap brings the page's list back to
/// the top, like tapping the status bar on an iPhone; [onTap] and [hint]
/// replace that, e.g. to change a search.
class TitleTap extends StatelessWidget {
  const TitleTap({required this.child, this.onTap, this.hint, super.key});

  final Widget child;
  final VoidCallback? onTap;

  /// What a screen reader says the tap does; "scroll to the top" by
  /// default.
  final String? hint;

  /// Scrolls the lists of this page (its route) back to the top. Nothing
  /// when the page has no list or is already at the top.
  static void scrollToTop(BuildContext context) {
    final controller = PrimaryScrollController.maybeOf(context);
    if (controller == null) return;
    for (final position in controller.positions) {
      if (position.pixels > position.minScrollExtent) {
        position.glideTo(context, position.minScrollExtent);
      }
    }
  }

  @override
  // One node for screen readers: the title with its tap and hint.
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      onTapHint: hint ?? AppLocalizations.of(context).titleTapToTop,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap ?? () => scrollToTop(context),
        // At least the size of a button, for a one-line title too.
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: kMinInteractiveDimension,
          ),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: 1,
            child: child,
          ),
        ),
      ),
    ),
  );
}
