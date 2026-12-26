import 'package:flutter/material.dart';
import 'package:ruhr_transit/core/widgets/heading.dart';

/// The app's sheets from the bottom: over the whole screen, tab bar
/// included, with a drag handle, an optional [title], and content that
/// stays clear of the system bars and scrolls on a short screen or at a
/// large text size.
abstract final class AppSheet {
  /// [tall] lets the sheet grow past half the screen, up to
  /// [maxHeightFactor] of it.
  static Future<T?> show<T>(
    BuildContext context, {
    required WidgetBuilder builder,
    String? title,
    EdgeInsetsGeometry padding = EdgeInsets.zero,
    bool tall = false,
    double? maxHeightFactor,
  }) => showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: tall,
    constraints: switch (maxHeightFactor) {
      final factor? => BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * factor,
      ),
      null => null,
    },
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        padding: padding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Heading(title),
              ),
            builder(sheet),
          ],
        ),
      ),
    ),
  );
}
