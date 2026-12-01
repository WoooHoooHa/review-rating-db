import pytest
from fastapi.testclient import TestClient

from app.db import get_conn
from app.main import app

PASSWORD = "Demo1234!"
REVIEW = 18  # 範例資料中未分派的評論


@pytest.fixture(autouse=True)
def reset_review():
    """每個測試前把測試用評論還原成未分派，並解除帳號鎖定。"""
    with get_conn() as conn, conn.cursor() as cur:
        cur.execute("DELETE FROM verification_events WHERE review_id = %s", (REVIEW,))
        cur.execute("DELETE FROM review_verifications WHERE review_id = %s", (REVIEW,))
        cur.execute("UPDATE users SET status = 'active', failed_login_count = 0")
    yield


@pytest.fixture
def client():
    return TestClient(app)


def token(client, email):
    r = client.post("/auth/login", json={"email": email, "password": PASSWORD})
    assert r.status_code == 200, r.text
    return {"Authorization": f"Bearer {r.json()['access_token']}"}


@pytest.fixture
def supervisor(client):
    return token(client, "admin@example.com")


@pytest.fixture
def staff(client):
    return token(client, "lin.staff@example.com")


@pytest.fixture
def member(client):
    return token(client, "member.paid@example.com")
