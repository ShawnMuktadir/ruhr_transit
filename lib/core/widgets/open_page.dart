import 'package:flutter/material.dart';

/// Opens [page] on top of the current one, with the platform's page
/// transition: `context.openPage(DeparturesPage(stop: stop))`. Completes
/// when the page is closed.
extension OpenPage on NavigatorState {
  Future<void> openPage(Widget page) =>
      push(MaterialPageRoute<void>(builder: (_) => page));
}

/// [OpenPage] from a widget's context.
extension OpenPageFromContext on BuildContext {
  Future<void> openPage(Widget page) => Navigator.of(this).openPage(page);
}
