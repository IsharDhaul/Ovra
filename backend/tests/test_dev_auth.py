"""The dev-only sign-in stub. Off unless it is switched on in development."""

import pytest
from fastapi.testclient import TestClient
from pydantic import ValidationError
from sync_fakes import TOKEN, URL, USER, FakeStore, dev_settings, settings

from app.main import create_app


def post(app_settings, headers):
    store = FakeStore()
    client = TestClient(create_app(settings=app_settings, store=store))
    return client.post(URL, json={}, headers=headers), store


@pytest.mark.parametrize(
    "header",
    [
        None,
        "",
        "Bearer",
        "Bearer ",
        f"Basic {TOKEN}",
        TOKEN,
        f"Bearer {TOKEN}x",
        f"Bearer {TOKEN[:-1]}",
        "Bearer wröng".encode(),
    ],
)
def test_sync_needs_the_dev_token_in_development(header):
    headers = {} if header is None else {"Authorization": header}
    response, store = post(dev_settings(), headers)
    assert response.status_code == 401
    assert response.headers["www-authenticate"] == "Bearer"
    assert store.transactions == 0

    good = {"Authorization": f"Bearer {TOKEN}"}
    assert post(dev_settings(), good)[0].status_code == 200
    for off in (settings(), settings(ovra_env="development")):
        response, store = post(off, good)
        assert response.status_code == 401
        assert store.transactions == 0


@pytest.mark.parametrize(
    "values",
    [
        {"ovra_dev_user_id": USER, "ovra_dev_token": TOKEN},
        {"ovra_env": "production", "ovra_dev_token": TOKEN},
        {"ovra_env": "production", "ovra_dev_user_id": USER},
        {"ovra_env": "development", "ovra_dev_token": TOKEN},
        {"ovra_env": "development", "ovra_dev_user_id": USER},
        {"ovra_env": "development", "ovra_dev_user_id": USER, "ovra_dev_token": TOKEN[:31]},
        {"ovra_env": "development", "ovra_dev_user_id": "me", "ovra_dev_token": TOKEN},
        {"ovra_env": "staging", "ovra_dev_user_id": USER, "ovra_dev_token": TOKEN},
    ],
)
def test_dev_auth_cannot_be_on_in_production(values):
    with pytest.raises(ValidationError) as error:
        create_app(settings=settings(**values))
    # Pydantic shortens long values, so look for either end of the token, not all of it.
    assert TOKEN[:6] not in str(error.value)
    assert TOKEN[-6:] not in str(error.value)


def test_blank_names_copied_from_the_example_count_as_unset(monkeypatch):
    for name in ("OVRA_ENV", "OVRA_DEV_USER_ID", "OVRA_DEV_TOKEN"):
        monkeypatch.setenv(name, "")
    blank = settings()
    assert (blank.ovra_env, blank.ovra_dev_user_id, blank.ovra_dev_token) == (
        "production",
        None,
        None,
    )
