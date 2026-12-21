"""Guards the shared fixtures so tests on both sides (Swift and Python) can trust them."""

from datetime import date


def test_every_hrv_reading_names_its_metric_and_source(demo_lifter):
    for reading in demo_lifter["hrv"]:
        assert reading["metric"] in {"sdnn", "rmssd"}
        expected = "sdnn" if reading["source"] == "apple_health" else "rmssd"
        assert reading["metric"] == expected


def test_demo_minor_is_under_18_on_fixture_dates(demo_minor):
    born = date.fromisoformat(demo_minor["profile"]["birth_date"])
    on = date(2026, 11, 11)
    age = on.year - born.year - ((on.month, on.day) < (born.month, born.day))
    assert age == 17


def test_new_user_has_no_logged_data(new_user):
    for key in ("weigh_ins", "food_logs", "workouts", "sleep", "hrv"):
        assert new_user[key] == []


def test_profiles_have_time_zone_and_display_units(demo_lifter, demo_minor, new_user):
    for fixture in (demo_lifter, demo_minor, new_user):
        assert fixture["profile"]["time_zone"]
        assert fixture["profile"]["display_units"] in {"kg", "lb"}
