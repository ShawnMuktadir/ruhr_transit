import 'dart:async';

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:ruhr_transit/core/l10n/gen/app_localizations.dart';
import 'package:ruhr_transit/core/version/app_version.dart';
import 'package:ruhr_transit/core/widgets/app_sheet.dart';
import 'package:ruhr_transit/core/widgets/splash_handoff.dart';
import 'package:ruhr_transit/features/whats_new/data/whats_new_store.dart';
import 'package:ruhr_transit/features/whats_new/domain/release_notes.dart';

/// The sheet listing [notes], newest first.
abstract final class WhatsNewSheet {
  static Future<void> show(BuildContext context, List<ReleaseNote> notes) {
    final l10n = AppLocalizations.of(context);
    return AppSheet.show<void>(
      context,
      title: l10n.whatsNewTitle,
      tall: true,
      maxHeightFactor: 0.8,
      padding: const EdgeInsets.only(bottom: 16),
      builder: (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final note in notes) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
              child: Text(
                l10n.whatsNewVersion(note.version),
                style: Theme.of(sheet).textTheme.titleSmall,
              ),
            ),
            for (final item in note.items(l10n))
              ListTile(
                dense: true,
                leading: const Icon(Icons.check_circle_outline),
                title: Text(item),
              ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
            child: FilledButton(
              onPressed: () => Navigator.of(sheet).pop(),
              child: Text(l10n.whatsNewDone),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shows "What's new" once after an update, over [child]. A new install
/// shows nothing: it only records the version, so the first update after
/// it has something to compare with.
class WhatsNewGate extends StatefulWidget {
  const WhatsNewGate({
    required this.child,
    required this.store,
    this.packageInfo = PackageInfo.fromPlatform,
    this.notes = releaseNotes,
    super.key,
  });

  final Widget child;
  final WhatsNewStore store;
  final Future<PackageInfo> Function() packageInfo;
  final List<ReleaseNote> notes;

  @override
  State<WhatsNewGate> createState() => _WhatsNewGateState();
}

class _WhatsNewGateState extends State<WhatsNewGate> {
  @override
  void initState() {
    super.initState();
    unawaited(_check());
  }

  Future<void> _check() async {
    // Not under the splash, where it would open unseen.
    final splash = SplashHandoff.finished(context);
    try {
      final version = (await widget.packageInfo()).version;
      final current = AppVersion.tryParse(version);
      final seen = await widget.store.lastSeen();
      if (current == null) return;
      final seenVersion = seen == null ? null : AppVersion.tryParse(seen);
      if (seenVersion != null && !(current > seenVersion)) return;
      await widget.store.markSeen(version);
      if (seenVersion == null) return;
      final notes = notesAfter(seenVersion, current, widget.notes);
      if (notes.isEmpty) return;
      await splash;
      if (!mounted) return;
      await WhatsNewSheet.show(context, notes);
    } on Object catch (e) {
      // Only a nicety: the app works the same without it.
      debugPrint('Could not check what is new: $e');
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// "What's new" in Settings: the notes up to this version. Hidden while
/// there are none.
class WhatsNewTile extends StatelessWidget {
  const WhatsNewTile({
    required this.packageInfo,
    this.notes = releaseNotes,
    super.key,
  });

  final Future<PackageInfo> Function() packageInfo;
  final List<ReleaseNote> notes;

  Future<void> _open(BuildContext context) async {
    final current = await packageInfo().then(
      (info) => AppVersion.tryParse(info.version),
      onError: (Object _) => null,
    );
    if (current == null || !context.mounted) return;
    final shown = notesUpTo(current, notes);
    if (shown.isEmpty) return;
    await WhatsNewSheet.show(context, shown);
  }

  @override
  Widget build(BuildContext context) {
    if (notes.isEmpty) return const SizedBox.shrink();
    return ListTile(
      leading: const Icon(Icons.new_releases_outlined),
      title: Text(AppLocalizations.of(context).whatsNewTitle),
      onTap: () => unawaited(_open(context)),
    );
  }
}
