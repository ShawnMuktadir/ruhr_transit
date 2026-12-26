import 'package:flutter/material.dart';
import 'package:ruhr_transit/core/error/failure.dart';
import 'package:ruhr_transit/core/error/failure_message.dart';
import 'package:ruhr_transit/core/l10n/gen/app_localizations.dart';

/// A centred text with an optional button below, for idle, empty and error
/// states.
///
/// Scrollable, so a long message with buttons still fits at large font
/// sizes, and pull-to-refresh works around it.
class CenteredMessage extends StatelessWidget {
  const CenteredMessage(this.text, {this.action, this.icon, super.key})
    : failure = null;

  /// An error that a new try may fix, with a [RetryButton].
  CenteredMessage.retry(
    this.text, {
    required VoidCallback onRetry,
    this.icon,
    super.key,
  }) : action = RetryButton(onRetry),
       failure = null;

  /// A [failure], in words, with a [RetryButton].
  CenteredMessage.failure(
    Failure this.failure, {
    required VoidCallback onRetry,
    this.icon,
    super.key,
  }) : text = '',
       action = RetryButton(onRetry);

  /// Shown as its message instead of [text].
  final Failure? failure;

  final String text;
  final Widget? action;

  /// Shown large above the text; decorative, so screen readers skip it.
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          // Centred while it fits, scrolling once it does not.
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon case final icon?) ...[
                    Icon(
                      icon,
                      size: 48,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(height: 16),
                  ],
                  Text(
                    switch (failure) {
                      final failure? => failureMessage(
                        AppLocalizations.of(context),
                        failure,
                      ),
                      null => text,
                    },
                    style: Theme.of(context).textTheme.bodyLarge,
                    textAlign: TextAlign.center,
                  ),
                  if (action case final action?) ...[
                    const SizedBox(height: 16),
                    action,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Try again", the button of every error that a new try may fix.
class RetryButton extends StatelessWidget {
  const RetryButton(this.onPressed, {super.key});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.tonal(
    onPressed: onPressed,
    child: Text(AppLocalizations.of(context).retry),
  );
}
