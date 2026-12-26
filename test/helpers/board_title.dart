import 'package:flutter_test/flutter_test.dart';
import 'package:ruhr_transit/core/widgets/page_title.dart';

/// The title of the departure board of [fullName] ("Bochum, Hbf"): the
/// stop's name over its town.
Finder findBoardTitle(String fullName) => find.byWidgetPredicate(
  (widget) => widget is PageTitle && widget.semanticsLabel == fullName,
);
