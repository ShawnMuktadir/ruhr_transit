import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:ruhr_transit/core/config/app_config.dart';
import 'package:ruhr_transit/core/l10n/gen/app_localizations.dart';
import 'package:ruhr_transit/core/platform/open_link.dart';
import 'package:ruhr_transit/core/version/app_version.dart';
import 'package:ruhr_transit/core/widgets/centered_message.dart';
import 'package:ruhr_transit/core/widgets/splash_handoff.dart';
import 'package:ruhr_transit/features/update_check/data/update_checker.dart';
import 'package:ruhr_transit/features/update_check/domain/update_info.dart';

/// The store page for [platform]; null where there is none yet.
Uri? storeLinkFor(TargetPlatform platform) {
  final url = platform == TargetPlatform.iOS
      ? AppConfig.appStoreUrl
      : AppConfig.playStoreUrl;
  return url.isEmpty ? null : Uri.parse(url);
}

/// Dark status bar icons on a light page and light ones on a dark page;
/// otherwise they keep the style of the sky on "Plan trip".
Widget _withStatusBar(BuildContext context, Widget child) =>
    AnnotatedRegion<SystemUiOverlayStyle>(
      value: Theme.of(context).brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: child,
    );

/// Checks for a newer version when the app starts and when it comes back
/// to the front. Shows a banner above
/// [child] that the user can close, or, below the lowest working version,
/// a page asking to update instead of [child].
class UpdateGate extends StatefulWidget {
  const UpdateGate({
    required this.child,
    required this.checker,
    this.packageInfo = PackageInfo.fromPlatform,
    this.platform,
    this.storeLink,
    super.key,
  });

  final Widget child;
  final UpdateChecker checker;
  final Future<PackageInfo> Function() packageInfo;

  /// Defaults to the phone's platform.
  final TargetPlatform? platform;

  /// Defaults to [storeLinkFor] the platform.
  final Uri? Function()? storeLink;

  @override
  State<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends State<UpdateGate> {
  UpdateStatus _status = UpdateStatus.upToDate;
  AppVersion? _latest;

  TargetPlatform get _platform => widget.platform ?? defaultTargetPlatform;

  Uri? get _storeLink => (widget.storeLink ?? () => storeLinkFor(_platform))();

  /// Checks again when the app comes back to the front: Android keeps
  /// apps open for days. The checker still asks the website once a day.
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    onResume: () => unawaited(_check()),
  );
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _lifecycle;
    unawaited(_check());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    if (_checking) return;
    _checking = true;
    // Not under the splash, where the notice would appear unseen.
    final splash = SplashHandoff.finished(context);
    try {
      final current = AppVersion.tryParse((await widget.packageInfo()).version);
      if (current == null) return;
      final json = await widget.checker.versionInfo();
      if (json == null) return;
      final info = UpdateInfo.tryParse(
        json,
        _platform == TargetPlatform.iOS ? 'ios' : 'android',
      );
      final dismissed = await widget.checker.dismissed();
      final status = updateStatus(
        current,
        info,
        dismissed: dismissed == null ? null : AppVersion.tryParse(dismissed),
      );
      if (status != UpdateStatus.upToDate) await splash;
      if (!mounted) return;
      setState(() {
        _status = status;
        _latest = info?.latest;
      });
    } on Object catch (e) {
      // Only a nicety: the app works the same without it.
      debugPrint('Could not check for updates: $e');
    } finally {
      _checking = false;
    }
  }

  void _dismiss() {
    final latest = _latest;
    if (latest != null) unawaited(widget.checker.dismiss('$latest'));
    setState(() => _status = UpdateStatus.upToDate);
  }

  void _openStore() {
    final link = _storeLink;
    if (link != null) unawaited(openLink(link));
  }

  @override
  Widget build(BuildContext context) {
    final link = _storeLink;
    return switch (_status) {
      UpdateStatus.upToDate => widget.child,
      UpdateStatus.required => _UpdateRequired(
        onUpdate: link == null ? null : _openStore,
      ),
      UpdateStatus.available => Column(
        // Bottom-up, so the banner is painted after the page and TalkBack
        // reads it (as in OfflineBanner).
        verticalDirection: VerticalDirection.up,
        children: [
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: widget.child,
            ),
          ),
          _UpdateBanner(
            onUpdate: link == null ? null : _openStore,
            onDismiss: _dismiss,
          ),
        ],
      ),
    };
  }
}

class _UpdateBanner extends StatelessWidget {
  const _UpdateBanner({required this.onUpdate, required this.onDismiss});

  final VoidCallback? onUpdate;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    return _withStatusBar(
      context,
      Semantics(
        container: true,
        child: Material(
          color: colors.secondaryContainer,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.system_update_outlined,
                        size: 20,
                        color: colors.onSecondaryContainer,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          l10n.updateAvailable,
                          style: TextStyle(
                            color: colors.onSecondaryContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  OverflowBar(
                    alignment: MainAxisAlignment.end,
                    spacing: 8,
                    children: [
                      TextButton(
                        onPressed: onDismiss,
                        child: Text(l10n.updateLater),
                      ),
                      // Not tonal: that is the banner's own colour.
                      if (onUpdate != null)
                        FilledButton(
                          onPressed: onUpdate,
                          child: Text(l10n.updateAction),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UpdateRequired extends StatelessWidget {
  const _UpdateRequired({required this.onUpdate});

  final VoidCallback? onUpdate;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _withStatusBar(
      context,
      Scaffold(
        body: SafeArea(
          child: CenteredMessage(
            l10n.updateRequired,
            icon: Icons.system_update_outlined,
            action: onUpdate == null
                ? null
                : FilledButton(
                    onPressed: onUpdate,
                    child: Text(l10n.updateAction),
                  ),
          ),
        ),
      ),
    );
  }
}
