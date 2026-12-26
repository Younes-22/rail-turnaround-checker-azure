"""Tests for the checking rules (no web server involved)."""

from pathlib import Path

import pytest

import rules
from rules import AMBER, GREEN, RED, StationRule, TimetableError

SAMPLE = Path(__file__).parent.parent / "data" / "sample_timetable.csv"
HEADER = "train_id,day,from,departs,to,arrives\n"

# Rules used by most tests: every station needs a stop of 10 to 30 minutes.
TEN_TO_THIRTY = {name: StationRule(10, 30) for name in ["A", "B", "C"]}


def check(csv_rows: str, station_rules=None, delays=None):
    trips = rules.parse_timetable(HEADER + csv_rows)
    return rules.check_timetable(trips, TEN_TO_THIRTY if station_rules is None else station_rules, delays)


def statuses(results):
    return [r.status for r in results]


# ---------- the sample timetable ----------


def sample_results(delays=None):
    trips = rules.parse_timetable(SAMPLE.read_text())
    return rules.check_timetable(trips, rules.SAMPLE_RULES, delays)


def test_sample_has_the_deliberate_mistakes():
    results = sample_results()
    by_status = {s: [r for r in results if r.status == s] for s in (RED, AMBER, GREEN)}

    assert len(results) == 11
    assert len(by_status[RED]) == 2
    assert len(by_status[AMBER]) == 1

    short, wrong_start = by_status[RED]
    assert "Only 5 min at Northgate" in short.message
    assert "Train is at Riverside but this trip starts at Millbrook" in wrong_start.message
    assert "105 min at Millbrook" in by_status[AMBER][0].message


def test_sample_without_delays_has_nothing_late():
    assert all(r.actual_departs == r.trip.departs for r in sample_results())


def test_delay_pushes_later_trips_back_then_recovers():
    # Delay the first T103 trip by 12 minutes.
    first_t103 = next(r.trip.id for r in sample_results() if r.trip.train == "T103")
    results = [r for r in sample_results({first_t103: 12}) if r.trip.train == "T103"]

    late_by = [r.actual_departs - r.trip.departs for r in results]
    assert late_by == [12, 7, 0]  # 08:05 can't leave until 08:12; the 09:10 is fine again


# ---------- stop length ----------


def test_stop_shorter_than_minimum_is_red():
    results = check("T1,Mon,A,06:00,B,06:30\nT1,Mon,B,06:35,A,07:05\n")
    assert statuses(results) == [GREEN, RED]
    assert results[1].turnaround == 5


def test_stop_longer_than_maximum_is_amber():
    results = check("T1,Mon,A,06:00,B,06:30\nT1,Mon,B,07:10,A,07:40\n")
    assert statuses(results) == [GREEN, AMBER]


@pytest.mark.parametrize("gap, expected", [(9, RED), (10, GREEN), (30, GREEN), (31, AMBER)])
def test_limits_are_inclusive(gap, expected):
    depart = 6 * 60 + 30 + gap  # arrives 06:30
    row2 = f"T1,Mon,B,{rules.format_time(depart)},A,{rules.format_time(depart + 30)}\n"
    assert check("T1,Mon,A,06:00,B,06:30\n" + row2)[1].status == expected


def test_overlapping_trips_are_red():
    results = check("T1,Mon,A,06:00,B,06:30\nT1,Mon,B,06:20,A,06:50\n")
    assert results[1].status == RED
    assert results[1].turnaround == -10


def test_first_trip_of_a_train_is_always_green():
    results = check("T1,Mon,A,06:00,B,06:30\n")
    assert results[0].status == GREEN
    assert results[0].first_of_day and results[0].turnaround is None


def test_station_without_a_rule_uses_the_default():
    # No custom rules: default is 5 to 60 minutes.
    results = check("T1,Mon,A,06:00,B,06:30\nT1,Mon,B,06:36,A,07:00\n", station_rules={})
    assert results[1].status == GREEN


# ---------- wrong start station ----------


def test_trip_starting_where_the_train_is_not_is_red():
    results = check("T1,Mon,A,06:00,B,06:30\nT1,Mon,C,06:45,A,07:15\n")
    assert results[1].status == RED
    assert "Train is at B but this trip starts at C" in results[1].message


# ---------- grouping and order ----------


def test_trips_are_checked_in_time_order_not_file_order():
    results = check("T1,Mon,B,06:45,A,07:15\nT1,Mon,A,06:00,B,06:30\n")
    assert [r.trip.departs for r in results] == [360, 405]
    assert statuses(results) == [GREEN, GREEN]


def test_trains_are_checked_separately():
    # T2's trip must not be compared with T1's.
    results = check("T1,Mon,A,06:00,B,06:30\nT2,Mon,C,06:31,A,07:00\n")
    assert statuses(results) == [GREEN, GREEN]


def test_days_are_checked_separately():
    # Tuesday's first trip must not be compared with Monday's last.
    results = check("T1,Mon,A,06:00,B,06:30\nT1,Tue,C,06:31,A,07:00\n")
    assert statuses(results) == [GREEN, GREEN]
    assert [r.trip.day for r in results] == ["Mon", "Tue"]


def test_days_are_sorted_monday_first():
    results = check("T1,Wed,A,06:00,B,06:30\nT1,Mon,A,06:00,B,06:30\nT1,Sun,A,06:00,B,06:30\n")
    assert [r.trip.day for r in results] == ["Mon", "Wed", "Sun"]


# ---------- delays ----------


def test_delay_moves_the_trip_and_its_arrival():
    results = check("T1,Mon,A,06:00,B,06:30\n", delays={0: 15})
    assert (results[0].actual_departs, results[0].actual_arrives) == (375, 405)


def test_delay_knocks_on_to_the_next_trip():
    # 20 min late arriving at B (06:50); next trip needs 10 min, so leaves 07:00 instead of 06:45.
    results = check("T1,Mon,A,06:00,B,06:30\nT1,Mon,B,06:45,A,07:15\n", delays={0: 20})
    assert results[1].actual_departs == 7 * 60
    assert results[1].actual_departs - results[1].trip.departs == 15


def test_a_short_stop_alone_is_not_treated_as_a_delay():
    results = check("T1,Mon,A,06:00,B,06:30\nT1,Mon,B,06:35,A,07:05\n")
    assert results[1].status == RED
    assert results[1].actual_departs == results[1].trip.departs


def test_delay_absorbed_by_a_long_stop_does_not_continue():
    # 5 min late, but the next trip leaves 25 min after arrival: still on time.
    results = check("T1,Mon,A,06:00,B,06:30\nT1,Mon,B,06:55,A,07:25\n", delays={0: 5})
    assert results[1].actual_departs == results[1].trip.departs


def test_delay_for_a_missing_trip_is_an_error():
    with pytest.raises(TimetableError, match="does not exist"):
        check("T1,Mon,A,06:00,B,06:30\n", delays={5: 10})


def test_negative_delay_is_an_error():
    with pytest.raises(TimetableError, match="negative"):
        check("T1,Mon,A,06:00,B,06:30\n", delays={0: -5})


# ---------- station rules ----------


def test_minimum_cannot_be_more_than_maximum():
    with pytest.raises(TimetableError, match="minimum"):
        StationRule(40, 10)


def test_changing_a_rule_changes_the_result():
    rows = "T1,Mon,A,06:00,B,06:30\nT1,Mon,B,06:35,A,07:05\n"
    assert check(rows)[1].status == RED
    assert check(rows, {"B": StationRule(3, 30)})[1].status == GREEN


def test_rules_for_covers_every_station():
    trips = rules.parse_timetable(HEADER + "T1,Mon,A,06:00,B,06:30\n")
    assert rules.rules_for(trips, {"A": StationRule(1, 2)}) == {"A": StationRule(1, 2), "B": rules.DEFAULT_RULE}


# ---------- reading the CSV ----------


def test_parses_a_valid_file():
    trips = rules.parse_timetable(HEADER + "T1,Mon,A,06:00,B,06:30\n")
    assert trips == [rules.Trip(0, "T1", "Mon", "A", "B", 360, 390)]


def test_handles_windows_line_endings_blank_lines_and_excel_marker():
    text = "\ufeff" + HEADER.replace("\n", "\r\n") + "\r\nT1,Mon,A,06:00,B,06:30\r\n\r\n"
    assert len(rules.parse_timetable(text)) == 1


def test_spaces_around_values_are_ignored():
    trips = rules.parse_timetable(HEADER + " T1 , Mon , A , 06:00 , B , 06:30 \n")
    assert (trips[0].train, trips[0].origin, trips[0].departs) == ("T1", "A", 360)


def test_quoted_station_names_with_commas():
    trips = rules.parse_timetable(HEADER + 'T1,Mon,"Newtown, Central",06:00,B,06:30\n')
    assert trips[0].origin == "Newtown, Central"


@pytest.mark.parametrize(
    "text, message",
    [
        ("", "empty"),
        ("train,day,from,departs,to,arrives\n", "first line must be"),
        (HEADER, "no trips"),
        (HEADER + "T1,Mon,A,06:00,B\n", "Row 2: expected 6 values"),
        (HEADER + "T1,Mon,,06:00,B,06:30\n", "Row 2: .* cannot be empty"),
        (HEADER + "T1,Mon,A,6:00,B,06:30\n", "Row 2: times must look like"),
        (HEADER + "T1,Mon,A,25:00,B,26:00\n", "Row 2: times must look like"),
        (HEADER + "T1,Mon,A,06:00,B,06:00\n", "Row 2: arrives must be after departs"),
        (HEADER + "T1,Mon,A,23:00,B,01:00\n", "Row 2: arrives must be after departs"),
        (HEADER + "T1,Mon,A,06:00,B,06:30\nT1,Mon,B,xx,A,07:00\n", "Row 3"),
    ],
)
def test_bad_files_give_a_clear_error(text, message):
    with pytest.raises(TimetableError, match=message):
        rules.parse_timetable(text)
