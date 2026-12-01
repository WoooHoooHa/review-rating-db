from .conftest import REVIEW


def test_health(client):
    assert client.get("/health").json() == {"ok": 1}


def test_login_wrong_password(client):
    r = client.post("/auth/login", json={"email": "admin@example.com", "password": "wrong"})
    assert r.status_code == 401
    # 帳號不存在與密碼錯誤回應相同
    r2 = client.post("/auth/login", json={"email": "nobody@example.com", "password": "wrong"})
    assert r2.status_code == 401 and r2.json() == r.json()


def test_account_locked_after_5_failures(client):
    for _ in range(5):
        client.post("/auth/login", json={"email": "guest@example.com", "password": "wrong"})
    r = client.post("/auth/login", json={"email": "guest@example.com", "password": "Demo1234!"})
    assert r.status_code == 401


def test_me(client, member):
    r = client.get("/me", headers=member)
    assert r.status_code == 200 and r.json()["display_name"] == "怡君"


def test_ranking_public(client):
    rows = client.get("/reviewers/ranking").json()
    assert [r["nickname"] for r in rows[:2]] == ["阿哲", "Ivy"]
    assert rows[-1]["nickname"] == "Ken" and rows[-1]["accuracy_pct"] is None


def test_search(client):
    rows = client.get("/reviews/search", params={"q": "電池"}).json()
    assert rows and all("電池" in (r["content"] + r["product_name"]) for r in rows)


def test_new_products(client):
    rows = client.get("/products/new").json()
    assert len(rows) == 10 and rows[0]["product_name"] == "CleanBot X3"


def test_verifications_require_login(client, member):
    assert client.get("/verifications").status_code == 401
    assert client.get("/verifications", headers=member).status_code == 403


def test_staff_cannot_assign(client, staff):
    r = client.post(f"/verifications/{REVIEW}/assign", json={"assignee_id": 4}, headers=staff)
    assert r.status_code == 403


def test_full_verification_flow(client, supervisor, staff):
    r = client.post(f"/verifications/{REVIEW}/assign", json={"assignee_id": 4}, headers=supervisor)
    assert r.json()["verify_status"] == "assigned" and r.json()["assignee"] == "涂涂"

    # 未點開不能完成
    assert client.post(f"/verifications/{REVIEW}/complete", headers=staff).status_code == 409

    assert client.post(f"/verifications/{REVIEW}/open", headers=staff).json()["verify_status"] == "in_progress"
    for chk in ("check_purchase", "check_photo", "check_complaints"):
        client.post(f"/verifications/{REVIEW}/checks", json={"check": chk, "result": "pass"}, headers=staff)

    # 專員不能做主管確認
    assert client.post(f"/verifications/{REVIEW}/confirm", headers=staff).status_code == 403

    r = client.post(f"/verifications/{REVIEW}/complete", headers=staff)
    assert r.json()["verify_status"] == "completed" and r.json()["completed_by"] == "涂涂"

    r = client.post(f"/verifications/{REVIEW}/confirm", headers=supervisor)
    body = r.json()
    assert body["verify_status"] == "confirmed" and body["confirmed_by"] == "百米七秒雪狐"
    assert [e["action"] for e in body["events"]] == [
        "assign", "open", "check_purchase", "check_photo", "check_complaints", "complete", "confirm"]


def test_cannot_assign_after_complete(client, supervisor):
    client.post(f"/verifications/{REVIEW}/open", headers=supervisor)
    client.post(f"/verifications/{REVIEW}/complete", headers=supervisor)
    r = client.post(f"/verifications/{REVIEW}/assign", json={"assignee_id": 5}, headers=supervisor)
    assert r.status_code == 409
