"""Rail Turnaround Checker: web app.

Serves the front end and a small JSON API. The checking itself is in rules.py.
"""

from pathlib import Path

from fastapi import FastAPI, HTTPException
from fastapi.responses import FileResponse
from fastapi.staticfiles import StaticFiles

import rules
from schemas import CheckRequest, CheckResponse, RuleIn, SampleResponse, Summary, TripOut

BASE_DIR = Path(__file__).parent
STATIC_DIR = BASE_DIR / "static"
SAMPLE_CSV = BASE_DIR / "data" / "sample_timetable.csv"

app = FastAPI(title="Rail Turnaround Checker")


def _rule_out(rule: rules.StationRule) -> RuleIn:
    return RuleIn(min=rule.min_minutes, max=rule.max_minutes)


@app.get("/health")
def health() -> dict[str, str]:
    """Used by Azure and the deploy pipeline to check the app is alive."""
    return {"status": "ok"}


@app.get("/api/sample", response_model=SampleResponse)
def sample() -> SampleResponse:
    """A made-up timetable with deliberate mistakes, and starting rules for its stations."""
    return SampleResponse(
        csv=SAMPLE_CSV.read_text(),
        rules={station: _rule_out(rule) for station, rule in rules.SAMPLE_RULES.items()},
    )


@app.post("/api/check", response_model=CheckResponse)
def check(request: CheckRequest) -> CheckResponse:
    """Check a timetable. Nothing is stored: everything needed is in the request."""
    try:
        trips = rules.parse_timetable(request.csv)
        used_rules = rules.rules_for(
            trips, {name: rules.StationRule(r.min, r.max) for name, r in request.rules.items()}
        )
        results = rules.check_timetable(trips, used_rules, {d.trip_id: d.minutes for d in request.delays})
    except rules.TimetableError as error:
        raise HTTPException(status_code=422, detail=str(error)) from error

    def count(status: str) -> int:
        return sum(1 for r in results if r.status == status)

    return CheckResponse(
        summary=Summary(total=len(results), red=count(rules.RED), amber=count(rules.AMBER), green=count(rules.GREEN)),
        rules={station: _rule_out(rule) for station, rule in used_rules.items()},
        trips=[
            TripOut(
                id=r.trip.id,
                train=r.trip.train,
                day=r.trip.day,
                origin=r.trip.origin,
                destination=r.trip.destination,
                departs=rules.format_time(r.trip.departs),
                arrives=rules.format_time(r.trip.arrives),
                actual_departs=rules.format_time(r.actual_departs),
                actual_arrives=rules.format_time(r.actual_arrives),
                delay_minutes=r.actual_departs - r.trip.departs,
                turnaround_minutes=r.turnaround,
                first_of_day=r.first_of_day,
                status=r.status,
                message=r.message,
            )
            for r in results
        ],
    )


@app.get("/", include_in_schema=False)
def index() -> FileResponse:
    return FileResponse(STATIC_DIR / "index.html")


app.mount("/static", StaticFiles(directory=STATIC_DIR), name="static")
