import 'package:flutter/widgets.dart';

/// Moves a list to [offset]: a short scroll, or a jump when the device has
/// animations turned off.
extension ScrollMove on ScrollPosition {
  void glideTo(BuildContext context, double offset) {
    if (MediaQuery.disableAnimationsOf(context)) {
      jumpTo(offset);
    } else {
      animateTo(
        offset,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }
}
