import 'package:flutter/material.dart';
import 'package:ruhr_transit/core/l10n/gen/app_localizations.dart';

/// The app's frame for a widget test: its texts and languages, shown in
/// [locale]. [use24HourFormat] fixes the clock pattern, as times show in
/// the device's format; [textScale] sets the text size;
/// [disableAnimations] stands for the system setting. [builder] wraps
/// every page, as in [MaterialApp.builder].
MaterialApp testApp({
  Widget? home,
  Locale locale = const Locale('en'),
  ThemeData? theme,
  ThemeData? darkTheme,
  ThemeMode? themeMode,
  bool use24HourFormat = false,
  double textScale = 1,
  bool disableAnimations = false,
  TransitionBuilder? builder,
}) => MaterialApp(
  locale: locale,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  theme: theme,
  darkTheme: darkTheme,
  themeMode: themeMode,
  builder: !use24HourFormat && textScale == 1 && !disableAnimations
      ? builder
      : (context, child) {
          final page = MediaQuery(
            data: MediaQuery.of(context).copyWith(
              alwaysUse24HourFormat: use24HourFormat ? true : null,
              textScaler: textScale == 1 ? null : TextScaler.linear(textScale),
              disableAnimations: disableAnimations ? true : null,
            ),
            child: child!,
          );
          return builder == null ? page : builder(context, page);
        },
  home: home,
);
