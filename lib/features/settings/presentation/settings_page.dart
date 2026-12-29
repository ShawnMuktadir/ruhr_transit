import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:ruhr_transit/core/l10n/app_language.dart';
import 'package:ruhr_transit/core/l10n/gen/app_localizations.dart';
import 'package:ruhr_transit/core/platform/system_settings.dart';
import 'package:ruhr_transit/core/widgets/cards.dart';
import 'package:ruhr_transit/core/widgets/choice_tile.dart';
import 'package:ruhr_transit/core/widgets/floating_dock.dart';
import 'package:ruhr_transit/core/widgets/open_page.dart';
import 'package:ruhr_transit/core/widgets/page_title.dart';
import 'package:ruhr_transit/features/language/presentation/locale_cubit.dart';
import 'package:ruhr_transit/features/legal/presentation/legal_page.dart';
import 'package:ruhr_transit/features/profile/domain/auth_repository.dart';
import 'package:ruhr_transit/features/profile/presentation/profile_cubit.dart';
import 'package:ruhr_transit/features/profile/presentation/profile_page.dart';
import 'package:ruhr_transit/features/reminders/presentation/reminders_page.dart';
import 'package:ruhr_transit/features/settings/presentation/accessibility_section.dart';
import 'package:ruhr_transit/features/settings/presentation/theme_cubit.dart';
import 'package:ruhr_transit/features/whats_new/presentation/whats_new.dart';

/// General (appearance and language, as dropdown rows), accessibility,
/// personal (profile and reminders), legal texts and about.
class SettingsPage extends StatelessWidget {
  const SettingsPage({
    this.packageInfo = PackageInfo.fromPlatform,
    this.openAccessibility = openAccessibilitySettings,
    super.key,
  });

  /// Reads the app version; tests pass their own.
  final Future<PackageInfo> Function() packageInfo;

  /// Opens the phone's accessibility settings; tests pass their own.
  final Future<void> Function() openAccessibility;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final language =
        context.watch<LocaleCubit>().state ??
        AppLanguages.forDevice(
          WidgetsBinding.instance.platformDispatcher.locales,
        );
    final themeMode = context.watch<ThemeCubit>().state;
    final profile = context.watch<ProfileCubit>().state;

    void open(Widget page) => context.openPage(page);

    return Scaffold(
      appBar: PageTitle.appBar(context, title: l10n.navSettings),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 16).clearOfDock(context),
        children: [
          _SectionHeader(l10n.settingsGeneral),
          GroupCard(
            children: [
              ChoiceTile<ThemeMode>(
                icon: Icons.brightness_6_outlined,
                title: l10n.settingsAppearance,
                value: themeMode,
                options: [
                  (ThemeMode.system, l10n.themeSystem),
                  (ThemeMode.light, l10n.themeLight),
                  (ThemeMode.dark, l10n.themeDark),
                ],
                onChanged: context.read<ThemeCubit>().select,
              ),
              ChoiceTile<AppLanguage>(
                icon: Icons.language,
                title: l10n.settingsLanguage,
                value: language,
                options: [
                  for (final language in AppLanguages.all)
                    (language, language.nativeName),
                ],
                onChanged: context.read<LocaleCubit>().select,
              ),
            ],
          ),
          _SectionHeader(l10n.settingsAccessibility),
          AccessibilitySection(openSettings: openAccessibility),
          _SectionHeader(l10n.settingsPersonal),
          GroupCard(
            children: [
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text(l10n.settingsProfile),
                subtitle: profile.isLoading
                    ? null
                    : Text(profile.displayName ?? l10n.profileNoName),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => open(const ProfilePage()),
              ),
              // Only with a real sign-in; until accounts exist there is nothing
              // to log out of, so no button that would do nothing.
              if (profile.auth is SignedIn)
                ListTile(
                  leading: const Icon(Icons.logout),
                  title: Text(l10n.logOut),
                  onTap: context.read<ProfileCubit>().signOut,
                ),
              ListTile(
                leading: const Icon(Icons.notifications_outlined),
                title: Text(l10n.remindersTitle),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => open(const RemindersPage()),
              ),
            ],
          ),
          _SectionHeader(l10n.settingsLegal),
          GroupCard(
            children: [
              ListTile(
                leading: const Icon(Icons.privacy_tip_outlined),
                title: Text(l10n.privacyPolicy),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => open(const LegalPage(LegalDocument.privacy)),
              ),
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: Text(l10n.termsOfUse),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => open(const LegalPage(LegalDocument.terms)),
              ),
              _LicensesTile(packageInfo: packageInfo),
            ],
          ),
          _SectionHeader(l10n.settingsAbout),
          GroupCard(
            children: [
              WhatsNewTile(packageInfo: packageInfo),
              _About(packageInfo: packageInfo),
            ],
          ),
        ],
      ),
    );
  }
}

class _About extends StatefulWidget {
  const _About({required this.packageInfo});

  final Future<PackageInfo> Function() packageInfo;

  @override
  State<_About> createState() => _AboutState();
}

class _AboutState extends State<_About> {
  late final Future<PackageInfo> _info = widget.packageInfo();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return FutureBuilder(
      future: _info,
      builder: (context, snapshot) {
        final version = switch (snapshot) {
          AsyncSnapshot(:final data?) =>
            '${data.version} (${data.buildNumber})',
          _ => null,
        };
        return ListTile(
          leading: const Icon(Icons.info_outline),
          title: Text(switch (snapshot) {
            AsyncSnapshot(hasError: true) => l10n.aboutVersionUnavailable,
            _ when version != null => l10n.aboutVersion(version),
            // Reading the version takes a moment; a blank line rather
            // than a spinner for so short a wait.
            _ => '',
          }),
          subtitle: Text(l10n.dataAttribution),
        );
      },
    );
  }
}

/// The licences of the code the app is built on, which their licences ask
/// to ship with the app. Under Legal, beside the privacy policy and terms.
class _LicensesTile extends StatelessWidget {
  const _LicensesTile({required this.packageInfo});

  final Future<PackageInfo> Function() packageInfo;

  Future<void> _open(BuildContext context) async {
    final title = AppLocalizations.of(context).appTitle;
    // The version heads the page; without it the page still opens.
    final version = await packageInfo().then<String?>(
      (info) => '${info.version} (${info.buildNumber})',
      onError: (Object _) => null,
    );
    if (!context.mounted) return;
    showLicensePage(
      context: context,
      applicationName: title,
      applicationVersion: version,
    );
  }

  @override
  Widget build(BuildContext context) => ListTile(
    leading: const Icon(Icons.article_outlined),
    title: Text(AppLocalizations.of(context).aboutLicenses),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => unawaited(_open(context)),
  );
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      container: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(
          text,
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
      ),
    );
  }
}
