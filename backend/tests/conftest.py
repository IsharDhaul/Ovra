import json
from pathlib import Path
from typing import Any

import pytest
from fastapi.testclient import TestClient

from app.main import app

FIXTURES = Path(__file__).resolve().parents[2] / "fixtures"


def load_fixture(name: str) -> dict[str, Any]:
    return json.loads((FIXTURES / f"{name}.json").read_text())


@pytest.fixture
def client() -> TestClient:
    return TestClient(app)


@pytest.fixture
def demo_lifter() -> dict[str, Any]:
    return load_fixture("demo_lifter")


@pytest.fixture
def demo_minor() -> dict[str, Any]:
    return load_fixture("demo_minor")


@pytest.fixture
def new_user() -> dict[str, Any]:
    return load_fixture("new_user")
