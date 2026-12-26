"""Timetable checking rules.

Plain Python with no web code in it, so it is easy to test.

Times are stored as minutes since midnight (06:30 -> 390). Overnight trips
are not supported.
"""

import csv
import io
import re
from dataclasses import dataclass

EXPECTED_COLUMNS = ["train_id", "day", "from", "departs", "to", "arrives"]
TIME_PATTERN = re.compile(r"^([01]\d|2[0-3]):[0-5]\d$")
DAY_ORDER = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"]

RED = "red"      # a mistake: stop too short, or trip starts in the wrong place
AMBER = "amber"  # a warning: stop longer than the station maximum
GREEN = "green"  # fine


class TimetableError(ValueError):
    """The timetable, rules or delays are not valid. The message is shown to the user."""


@dataclass(frozen=True)
class Trip:
    id: int  # position in the file, used to refer to a trip (for delays)
    train: str
    day: str
    origin: str
    destination: str
    departs: int
    arrives: int


@dataclass(frozen=True)
class StationRule:
    """How long a train should stand at a station between two trips."""

    min_minutes: int
    max_minutes: int

    def __post_init__(self) -> None:
        if self.min_minutes < 0 or self.max_minutes < 0:
            raise TimetableError("Station times cannot be negative")
        if self.min_minutes > self.max_minutes:
            raise TimetableError("A station's minimum cannot be more than its maximum")


DEFAULT_RULE = StationRule(5, 60)

# Starting rules for the made-up sample timetable.
SAMPLE_RULES = {
    "Northgate": StationRule(10, 60),
    "Millbrook": StationRule(8, 45),
    "Riverside": StationRule(10, 45),
    "Ashford Park": StationRule(8, 40),
}


@dataclass(frozen=True)
class TripResult:
    trip: Trip
    first_of_day: bool
    status: str
    message: str
    turnaround: int | None  # minutes at the station before this trip; None for the first trip
    actual_departs: int  # after delays and knock-on effects
    actual_arrives: int


# ---------- reading the CSV ----------


def format_time(minutes: int) -> str:
    return f"{minutes // 60 % 24:02d}:{minutes % 60:02d}"


def _to_minutes(hhmm: str) -> int:
    hours, minutes = hhmm.split(":")
    return int(hours) * 60 + int(minutes)


def parse_timetable(text: str) -> list[Trip]:
    """Turn CSV text into trips. Raises TimetableError with a row number if something is wrong."""
    reader = csv.reader(io.StringIO(text.lstrip("\ufeff").strip()))  # \ufeff: Excel's hidden marker

    header = [h.strip().lower() for h in next(reader, [])]
    if not header:
        raise TimetableError("The file is empty")
    if header != EXPECTED_COLUMNS:
        raise TimetableError("The first line must be: " + ", ".join(EXPECTED_COLUMNS))

    trips: list[Trip] = []
    for row in reader:
        if not row:
            continue
        line = reader.line_num
        if len(row) != len(EXPECTED_COLUMNS):
            raise TimetableError(f"Row {line}: expected {len(EXPECTED_COLUMNS)} values, found {len(row)}")

        train, day, origin, departs, destination, arrives = (value.strip() for value in row)
        if not all([train, day, origin, destination]):
            raise TimetableError(f"Row {line}: train, day and stations cannot be empty")
        if not TIME_PATTERN.match(departs) or not TIME_PATTERN.match(arrives):
            raise TimetableError(f"Row {line}: times must look like 06:30")
        if _to_minutes(arrives) <= _to_minutes(departs):
            raise TimetableError(f"Row {line}: arrives must be after departs (overnight trips are not supported)")

        trips.append(Trip(len(trips), train, day, origin, destination, _to_minutes(departs), _to_minutes(arrives)))

    if not trips:
        raise TimetableError("The file has no trips")
    return trips


def rules_for(trips: list[Trip], custom: dict[str, StationRule] | None = None) -> dict[str, StationRule]:
    """A rule for every station in the timetable: the custom one if given, else the default."""
    custom = custom or {}
    stations = {station for t in trips for station in (t.origin, t.destination)}
    return {station: custom.get(station, DEFAULT_RULE) for station in sorted(stations)}


# ---------- the checks ----------


def _day_rank(day: str) -> int:
    name = day.lower()[:3]
    return DAY_ORDER.index(name) if name in DAY_ORDER else len(DAY_ORDER)


def check_timetable(
    trips: list[Trip],
    rules: dict[str, StationRule] | None = None,
    delays: dict[int, int] | None = None,
) -> list[TripResult]:
    """Check every trip against the stop before it.

    Each train on each day is checked on its own, in time order. `delays` maps
    a trip id to minutes late. A late train pushes later trips back if it can
    no longer make the station's minimum stop time.
    """
    rules = rules_for(trips, rules)
    delays = delays or {}

    unknown = set(delays) - {t.id for t in trips}
    if unknown:
        raise TimetableError(f"Delay given for a trip that does not exist: {sorted(unknown)[0]}")
    if any(minutes < 0 for minutes in delays.values()):
        raise TimetableError("Delays cannot be negative")

    groups: dict[tuple[str, str], list[Trip]] = {}
    for trip in trips:
        groups.setdefault((trip.train, trip.day), []).append(trip)

    results: list[TripResult] = []
    for train, day in sorted(groups, key=lambda key: (key[0], _day_rank(key[1]), key[1])):
        previous: TripResult | None = None
        for trip in sorted(groups[(train, day)], key=lambda t: (t.departs, t.id)):
            previous = _check_trip(trip, previous, rules, delays.get(trip.id, 0))
            results.append(previous)
    return results


def _check_trip(trip: Trip, previous: TripResult | None, rules: dict[str, StationRule], delay: int) -> TripResult:
    status, message, turnaround = GREEN, "", None
    actual_departs = trip.departs

    if previous is not None:
        station = previous.trip.destination
        rule = rules[station]
        turnaround = trip.departs - previous.trip.arrives

        if trip.origin != station:
            status = RED
            message = f"Train is at {station} but this trip starts at {trip.origin}"
        elif turnaround < rule.min_minutes:
            status = RED
            message = f"Only {turnaround} min at {station} (minimum {rule.min_minutes})"
        elif turnaround > rule.max_minutes:
            status = AMBER
            message = f"{turnaround} min at {station} (maximum {rule.max_minutes})"
        else:
            message = f"{turnaround} min at {station}"

        # Knock-on: only when the previous trip is running late. A stop that is
        # too short in the timetable itself is a mistake to flag, not a delay.
        if previous.actual_arrives > previous.trip.arrives:
            actual_departs = max(trip.departs, previous.actual_arrives + rule.min_minutes)

    actual_departs += delay
    return TripResult(
        trip=trip,
        first_of_day=previous is None,
        status=status,
        message=message,
        turnaround=turnaround,
        actual_departs=actual_departs,
        actual_arrives=actual_departs + (trip.arrives - trip.departs),
    )
