import os
import sys

import pytest

# use an in-memory database for tests
os.environ["DATABASE_URL"] = "sqlite://"
os.environ["SEED_FILE"] = ""
sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))

from app import create_app, db  # noqa: E402


@pytest.fixture
def client():
    app = create_app("sqlite://")
    app.config["TESTING"] = True
    with app.app_context():
        db.drop_all()
        db.create_all()
        yield app.test_client()
