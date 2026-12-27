import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ruhr_transit/features/stop_search/domain/stop.dart';
import 'package:ruhr_transit/features/trip_planner/domain/trip_query.dart';

/// What the trip form shows. Plain values; nothing is loaded here.
class TripFormState {
  const TripFormState({
    this.from,
    this.to,
    this.via,
    this.time = const LeaveNow(),
    this.here,
  });

  final Stop? from;
  final Stop? to;

  /// An optional stop on the way, between [from] and [to].
  final Stop? via;
  final TripTime time;

  /// The address found for the user's location; the field holding it says
  /// "current location", also after swapping.
  final Stop? here;

  bool get isSameStop => from != null && from == to;

  /// The stop on the way is the start or the destination.
  bool get isViaAnEnd => via != null && (via == from || via == to);

  /// The query to search with, or null while the form is incomplete.
  TripQuery? get query => switch ((from, to)) {
    (final from?, final to?) when from != to && !isViaAnEnd => TripQuery(
      from: from,
      to: to,
      via: via,
      time: time,
    ),
    _ => null,
  };
}

/// The trip form: start, destination, an optional stop on the way, and
/// time.
class TripFormCubit extends Cubit<TripFormState> {
  TripFormCubit({Stop? from, DateTime Function() now = DateTime.now})
    : _now = now,
      super(TripFormState(from: from));

  final DateTime Function() _now;

  void setFrom(Stop stop) => _emit(from: stop);

  void setTo(Stop stop) => _emit(to: stop);

  void setVia(Stop stop) => _emit(via: stop);

  void clearVia() => emit(
    TripFormState(
      from: state.from,
      to: state.to,
      time: state.time,
      here: state.here,
    ),
  );

  /// Starts from where the user is.
  void setFromHere(Stop here) => _emit(from: here, here: here);

  /// Puts [query] back into the form, to change it.
  void edit(TripQuery query) => emit(
    TripFormState(
      from: query.from,
      to: query.to,
      via: query.via,
      time: query.time,
      here: state.here,
    ),
  );

  /// Swaps the ends; the stop on the way stays in the middle.
  void swap() => emit(
    TripFormState(
      from: state.to,
      to: state.from,
      via: state.via,
      time: state.time,
      here: state.here,
    ),
  );

  void leaveNow() => _emit(time: const LeaveNow());

  /// Keeps the chosen time when switching between depart and arrive, and
  /// starts from now when switching away from "now".
  void departAt([DateTime? time]) =>
      _emit(time: DepartAt(time ?? _chosenTime ?? _now()));

  void arriveBy([DateTime? time]) =>
      _emit(time: ArriveBy(time ?? _chosenTime ?? _now()));

  DateTime? get _chosenTime => switch (state.time) {
    DepartAt(:final time) || ArriveBy(:final time) => time,
    LeaveNow() => null,
  };

  /// The state with the given values changed; the rest kept.
  void _emit({Stop? from, Stop? to, Stop? via, TripTime? time, Stop? here}) =>
      emit(
        TripFormState(
          from: from ?? state.from,
          to: to ?? state.to,
          via: via ?? state.via,
          time: time ?? state.time,
          here: here ?? state.here,
        ),
      );
}
