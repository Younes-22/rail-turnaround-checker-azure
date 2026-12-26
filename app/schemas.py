"""Shapes of the data going in and out of the API."""

from pydantic import BaseModel, Field


class RuleIn(BaseModel):
    min: int = Field(ge=0, le=1440)
    max: int = Field(ge=0, le=1440)


class DelayIn(BaseModel):
    trip_id: int = Field(ge=0)
    minutes: int = Field(ge=0, le=1440)


class CheckRequest(BaseModel):
    csv: str = Field(max_length=1_000_000)  # about 1 MB of text is far more than we need
    rules: dict[str, RuleIn] = {}  # stations not listed get the default
    delays: list[DelayIn] = []


class TripOut(BaseModel):
    id: int
    train: str
    day: str
    origin: str
    destination: str
    departs: str
    arrives: str
    actual_departs: str
    actual_arrives: str
    delay_minutes: int
    turnaround_minutes: int | None
    first_of_day: bool
    status: str
    message: str


class Summary(BaseModel):
    total: int
    red: int
    amber: int
    green: int


class CheckResponse(BaseModel):
    summary: Summary
    rules: dict[str, RuleIn]  # the rules that were used, including defaults
    trips: list[TripOut]


class SampleResponse(BaseModel):
    csv: str
    rules: dict[str, RuleIn]
