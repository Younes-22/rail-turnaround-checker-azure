"""Tests for the web endpoints."""

from fastapi.testclient import TestClient

from main import app

client = TestClient(app)
HEADER = "train_id,day,from,departs,to,arrives\n"


def test_health():
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


def test_front_end_page_is_served():
    response = client.get("/")
    assert response.status_code == 200
    assert "Rail Turnaround Checker" in response.text


def test_sample_returns_csv_and_rules():
    body = client.get("/api/sample").json()
    assert body["csv"].startswith("train_id,day,from,departs,to,arrives")
    assert body["rules"]["Northgate"] == {"min": 10, "max": 60}


def test_check_the_sample_end_to_end():
    sample = client.get("/api/sample").json()
    body = client.post("/api/check", json=sample | {"delays": []}).json()

    assert body["summary"] == {"total": 11, "red": 2, "amber": 1, "green": 8}
    assert len(body["trips"]) == 11
    first = body["trips"][0]
    assert first["departs"] == "06:00" and first["first_of_day"] is True


def test_check_uses_default_rules_when_none_given():
    body = client.post("/api/check", json={"csv": HEADER + "T1,Mon,A,06:00,B,06:30\nT1,Mon,B,06:36,A,07:00\n"}).json()
    assert body["rules"] == {"A": {"min": 5, "max": 60}, "B": {"min": 5, "max": 60}}
    assert body["summary"]["green"] == 2


def test_check_applies_a_delay():
    csv = HEADER + "T1,Mon,A,06:00,B,06:30\nT1,Mon,B,06:45,A,07:15\n"
    body = client.post(
        "/api/check",
        json={"csv": csv, "rules": {"B": {"min": 10, "max": 30}}, "delays": [{"trip_id": 0, "minutes": 20}]},
    ).json()
    second = body["trips"][1]
    assert (second["actual_departs"], second["delay_minutes"]) == ("07:00", 15)


def test_bad_csv_gives_422_with_a_readable_message():
    response = client.post("/api/check", json={"csv": HEADER + "T1,Mon,A,6:00,B,06:30\n"})
    assert response.status_code == 422
    assert "Row 2" in response.json()["detail"]


def test_bad_rule_gives_422():
    response = client.post(
        "/api/check", json={"csv": HEADER + "T1,Mon,A,06:00,B,06:30\n", "rules": {"A": {"min": 50, "max": 10}}}
    )
    assert response.status_code == 422
    assert "minimum" in response.json()["detail"]


def test_wrong_request_shape_gives_422():
    assert client.post("/api/check", json={"nope": 1}).status_code == 422
    assert client.post("/api/check", json={"csv": "x", "delays": [{"trip_id": 0, "minutes": -1}]}).status_code == 422
