import 'package:flutter/material.dart';
import 'package:ruhr_transit/core/l10n/gen/app_localizations.dart';

/// VRR source credit. The API usage agreement requires it wherever VRR data
/// is shown, so every data screen uses this as its `bottomNavigationBar`.
class DataAttribution extends StatelessWidget {
  const DataAttribution({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      // Compact: it sits under every data screen, and on a small phone its
      // three lines took about a tenth of the height. The wording is VRR's
      // and stays whole; only the space around it shrinks.
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Text(
          AppLocalizations.of(context).dataAttribution,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            height: 1.2,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
