import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ruhr_transit/core/l10n/gen/app_localizations.dart';
import 'package:ruhr_transit/core/widgets/cards.dart';
import 'package:ruhr_transit/core/widgets/clock_time.dart';
import 'package:ruhr_transit/core/widgets/optional_provider.dart';
import 'package:ruhr_transit/core/widgets/show_message.dart';
import 'package:ruhr_transit/features/reminders/domain/reminder.dart';
import 'package:ruhr_transit/features/reminders/presentation/reminders_cubit.dart';
import 'package:ruhr_transit/features/trip_planner/domain/journey.dart';
import 'package:ruhr_transit/features/trip_planner/domain/trip_query.dart';

/// In the trip details: sets a reminder to leave for [journey], or shows
/// the one that is set. Nothing for a walk alone or when it is too late;
/// nothing where no [RemindersCubit] is provided (tests of a single page).
class ReminderTile extends StatelessWidget {
  const ReminderTile(this.journey, {this.query, super.key});

  final Journey journey;

  /// What was searched: lets the notification open this trip again.
  final TripQuery? query;

  @override
  Widget build(BuildContext context) {
    if (Reminder.keyOf(journey) == null) return const SizedBox.shrink();
    if (context.maybeRead<RemindersCubit>() == null) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    final cubit = context.watch<RemindersCubit>();
    if (cubit.reminderFor(journey) case final reminder?) {
      return ListCard(
        child: ListTile(
          leading: Icon(
            Icons.notifications_active,
            color: Theme.of(context).colorScheme.primary,
          ),
          title: Text(
            l10n.reminderSetFor(formatClockTime(context, reminder.notifyAt)),
          ),
          subtitle: Text(l10n.reminderLeadOption(reminder.lead.inMinutes)),
          trailing: IconButton(
            icon: const Icon(Icons.close),
            tooltip: l10n.reminderRemove,
            onPressed: () => unawaited(cubit.remove(reminder)),
          ),
        ),
      );
    }
    final leads = cubit.leadsFor(journey);
    if (leads.isEmpty) return const SizedBox.shrink();
    return ListCard(
      child: ListTile(
        leading: const Icon(Icons.notifications_outlined),
        title: Text(l10n.reminderAdd),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => unawaited(_choose(context, leads)),
      ),
    );
  }

  Future<void> _choose(BuildContext context, List<Duration> leads) async {
    final cubit = context.read<RemindersCubit>();
    final languageCode = Localizations.localeOf(context).languageCode;
    final use24HourFormat = MediaQuery.alwaysUse24HourFormatOf(context);
    final l10n = AppLocalizations.of(context);
    await chooseReminder(
      context,
      cubit: cubit,
      leads: leads,
      label: (lead) => l10n.reminderLeadOption(lead.inMinutes),
      set: (lead) => cubit.add(
        journey,
        lead: lead,
        languageCode: languageCode,
        use24HourFormat: use24HourFormat,
        query: query,
      ),
    );
  }
}

/// On a ride in the trip details: a notification to get off, one stop
/// before [ride]'s last stop, or the one that is set. Nothing once it is too
/// late, or where no [RemindersCubit] is provided.
class GetOffAlertTile extends StatelessWidget {
  const GetOffAlertTile(this.ride, {super.key});

  final TransitLeg ride;

  @override
  Widget build(BuildContext context) {
    if (context.maybeRead<RemindersCubit>() == null) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    final cubit = context.watch<RemindersCubit>();
    final stop = ride.destination.name;
    if (cubit.getOffAlertFor(ride) case final alert?) {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        leading: Icon(
          Icons.notifications_active,
          color: Theme.of(context).colorScheme.primary,
        ),
        title: Text(l10n.getOffAlertOn(stop)),
        subtitle: Text(
          l10n.reminderSetFor(formatClockTime(context, alert.notifyAt)),
        ),
        trailing: IconButton(
          icon: const Icon(Icons.close),
          tooltip: l10n.getOffAlertRemove,
          onPressed: () => unawaited(cubit.remove(alert)),
        ),
      );
    }
    if (!cubit.canAlertGetOff(ride)) return const SizedBox.shrink();
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(
        icon: const Icon(Icons.notifications_outlined),
        label: Text(l10n.getOffAlertAdd(stop)),
        onPressed: () => unawaited(_set(context, cubit)),
      ),
    );
  }

  Future<void> _set(BuildContext context, RemindersCubit cubit) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final outcome = await cubit.addGetOff(
      ride,
      languageCode: Localizations.localeOf(context).languageCode,
      use24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    final (message, :action) = reminderOutcomeMessage(
      l10n,
      cubit,
      outcome,
      set: l10n.getOffAlertAdded,
      setInexact: l10n.getOffAlertInexact,
    );
    messenger.showMessage(message, action: action);
  }
}

/// Asks when the reminder should come, sets it with [set], and says how
/// that went. With [remove], also offers to take a set reminder away.
Future<void> chooseReminder(
  BuildContext context, {
  required RemindersCubit cubit,
  required List<Duration> leads,
  required String Function(Duration lead) label,
  required Future<ReminderOutcome> Function(Duration lead) set,
  VoidCallback? remove,
}) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final lead = await showModalBottomSheet<Duration>(
    context: context,
    // Over the whole screen, tab bar included, like the app's other sheets.
    useRootNavigator: true,
    showDragHandle: true,
    // At large text the choices need more than half the screen.
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Semantics(
                header: true,
                container: true,
                child: Text(
                  l10n.reminderSheetTitle,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ),
            for (final lead in leads)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                title: Text(label(lead)),
                onTap: () => Navigator.of(context).pop(lead),
              ),
            if (remove != null)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: const Icon(Icons.notifications_off_outlined),
                title: Text(l10n.reminderRemove),
                onTap: () {
                  remove();
                  Navigator.of(context).pop();
                },
              ),
          ],
        ),
      ),
    ),
  );
  if (lead == null) return;

  final outcome = await set(lead);
  final (message, :action) = reminderOutcomeMessage(l10n, cubit, outcome);
  messenger.showMessage(message, action: action);
}

/// What to tell the user after setting a reminder: the message, and a way
/// to fix it where there is one. [set] and [setInexact] replace the
/// messages on success.
(String, {SnackBarAction? action}) reminderOutcomeMessage(
  AppLocalizations l10n,
  RemindersCubit cubit,
  ReminderOutcome outcome, {
  String? set,
  String? setInexact,
}) {
  final (String message, SnackBarAction? action) = switch (outcome) {
    ReminderOutcome.set => (set ?? l10n.reminderAdded, null),
    ReminderOutcome.setInexact => (
      setInexact ?? l10n.reminderInexact,
      SnackBarAction(
        label: l10n.reminderAllowExact,
        onPressed: () => unawaited(cubit.allowExact()),
      ),
    ),
    ReminderOutcome.denied => (
      l10n.reminderDenied,
      SnackBarAction(
        label: l10n.actionSettings,
        onPressed: () => unawaited(cubit.openAppSettings()),
      ),
    ),
    ReminderOutcome.tooLate => (l10n.reminderTooLate, null),
    ReminderOutcome.failed => (l10n.reminderFailed, null),
  };
  return (message, action: action);
}
