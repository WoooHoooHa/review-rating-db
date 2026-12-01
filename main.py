"""第三方產品評鑑平台 REST API（FastAPI + MySQL）"""
from typing import Literal

from fastapi import Depends, FastAPI, HTTPException, Query, Request
from pydantic import BaseModel

from .auth import current_user, login, require_admin, require_supervisor
from .db import get_conn

app = FastAPI(title="第三方產品評鑑平台 API", version="5.0.0")


class LoginIn(BaseModel):
    email: str
    password: str


class AssignIn(BaseModel):
    assignee_id: int


class CheckIn(BaseModel):
    check: Literal["check_purchase", "check_photo", "check_complaints"]
    result: Literal["pass", "fail"]
    note: str | None = None


@app.get("/health")
def health():
    with get_conn() as conn, conn.cursor() as cur:
        cur.execute("SELECT 1 AS ok")
        return cur.fetchone()


# ---------- 帳號 ----------
@app.post("/auth/login")
def auth_login(body: LoginIn, request: Request):
    token = login(body.email, body.password, request.client.host if request.client else "0.0.0.0")
    if token is None:
        # 不區分帳號不存在或密碼錯誤
        raise HTTPException(401, "帳號或密碼錯誤")
    return {"access_token": token, "token_type": "bearer"}


@app.get("/me")
def me(user: dict = Depends(current_user)):
    with get_conn() as conn, conn.cursor() as cur:
        cur.execute("SELECT * FROM v_account_activity WHERE user_id = %s", (user["user_id"],))
        return cur.fetchone()


# ---------- 公開查詢 ----------
@app.get("/reviewers/ranking")
def reviewer_ranking(limit: int = Query(10, ge=1, le=100)):
    """評論準確度排行：依被保固紀錄證實的比例，再比貢獻分。"""
    sql = """
        SELECT rv.reviewer_id, rv.nickname, rv.member_type,
               COUNT(v.review_id)                                       AS predictions,
               COALESCE(SUM(v.status = 'confirmed'), 0)                 AS confirmed,
               ROUND(100 * SUM(v.status = 'confirmed') / NULLIF(SUM(v.status <> 'pending'), 0), 1) AS accuracy_pct,
               COALESCE(SUM(v.points), 0)                               AS points
        FROM reviewers rv
        LEFT JOIN v_review_validation v ON v.reviewer_id = rv.reviewer_id
        GROUP BY rv.reviewer_id, rv.nickname, rv.member_type
        ORDER BY accuracy_pct IS NULL, accuracy_pct DESC, points DESC
        LIMIT %s"""
    with get_conn() as conn, conn.cursor() as cur:
        cur.execute(sql, (limit,))
        return cur.fetchall()


@app.get("/reviews/search")
def search_reviews(q: str = Query(..., min_length=1, max_length=50), limit: int = Query(20, le=100)):
    like = f"%{q}%"
    with get_conn() as conn, conn.cursor() as cur:
        cur.execute(
            "SELECT r.review_id, p.product_name, p.brand, rv.nickname, r.track, r.rating, r.review_date, r.content "
            "FROM reviews r JOIN products p ON p.product_id = r.product_id "
            "JOIN reviewers rv ON rv.reviewer_id = r.reviewer_id "
            "WHERE r.content LIKE %s OR p.product_name LIKE %s OR p.brand LIKE %s "
            "ORDER BY r.review_date DESC LIMIT %s",
            (like, like, like, limit),
        )
        return cur.fetchall()


@app.get("/products/new")
def new_products(months: int = Query(2, ge=1, le=12), limit: int = Query(10, le=50)):
    """近 N 個月上架的新產品，依 2025 年 11 月瀏覽次數排序。"""
    with get_conn() as conn, conn.cursor() as cur:
        cur.execute(
            "SELECT p.product_id, p.product_name, p.brand, p.category, p.launch_date, COUNT(v.view_id) AS views "
            "FROM products p LEFT JOIN product_views v ON v.product_id = p.product_id "
            "AND v.viewed_at >= '2025-11-01' AND v.viewed_at < '2025-12-01' "
            "WHERE p.launch_date >= DATE_SUB('2025-12-01', INTERVAL %s MONTH) "
            "GROUP BY p.product_id, p.product_name, p.brand, p.category, p.launch_date "
            "ORDER BY views DESC LIMIT %s",
            (months, limit),
        )
        return cur.fetchall()


# ---------- 核實流程（管理員） ----------
@app.get("/verifications")
def list_verifications(status: str | None = None, _: dict = Depends(require_admin)):
    with get_conn() as conn, conn.cursor() as cur:
        if status:
            cur.execute("SELECT * FROM v_review_verification_detail WHERE verify_status = %s ORDER BY posted_at DESC", (status,))
        else:
            cur.execute("SELECT * FROM v_review_verification_detail ORDER BY posted_at DESC")
        return cur.fetchall()


@app.get("/verifications/{review_id}")
def get_verification(review_id: int, _: dict = Depends(require_admin)):
    with get_conn() as conn, conn.cursor() as cur:
        cur.execute("SELECT * FROM v_review_verification_detail WHERE review_id = %s", (review_id,))
        detail = cur.fetchone()
        if not detail:
            raise HTTPException(404, "找不到這則待核實評論")
        cur.execute(
            "SELECT e.acted_at, a.admin_name, e.action, e.result, e.note FROM verification_events e "
            "JOIN admins a ON a.user_id = e.admin_id WHERE e.review_id = %s ORDER BY e.acted_at, e.event_id",
            (review_id,),
        )
        detail["events"] = cur.fetchall()
        return detail


def _state(cur, review_id: int) -> dict:
    cur.execute("SELECT 1 FROM v_review_verification_detail WHERE review_id = %s", (review_id,))
    if not cur.fetchone():
        raise HTTPException(404, "找不到這則待核實評論")
    cur.execute("INSERT IGNORE INTO review_verifications (review_id) VALUES (%s)", (review_id,))
    cur.execute("SELECT * FROM review_verifications WHERE review_id = %s FOR UPDATE", (review_id,))
    return cur.fetchone()


def _event(cur, review_id, admin_id, action, result=None, note=None):
    cur.execute(
        "INSERT INTO verification_events (review_id, admin_id, action, result, acted_at, note) "
        "VALUES (%s, %s, %s, %s, NOW(), %s)",
        (review_id, admin_id, action, result, note),
    )


@app.post("/verifications/{review_id}/assign")
def assign(review_id: int, body: AssignIn, user: dict = Depends(require_supervisor)):
    with get_conn() as conn, conn.cursor() as cur:
        st = _state(cur, review_id)
        if st["status"] in ("completed", "confirmed"):
            raise HTTPException(409, "已審核完成，不能再分派")
        cur.execute("SELECT admin_name FROM admins WHERE user_id = %s", (body.assignee_id,))
        target = cur.fetchone()
        if not target:
            raise HTTPException(422, "被分派者不是管理員")
        cur.execute(
            "UPDATE review_verifications SET assigned_by = %s, assignee = %s, assigned_at = NOW(), "
            "status = IF(status = 'unassigned', 'assigned', status) WHERE review_id = %s",
            (user["user_id"], body.assignee_id, review_id),
        )
        _event(cur, review_id, user["user_id"], "assign", note=f"分派給{target['admin_name']}")
    return get_verification(review_id, user)


@app.post("/verifications/{review_id}/open")
def open_review(review_id: int, user: dict = Depends(require_admin)):
    with get_conn() as conn, conn.cursor() as cur:
        st = _state(cur, review_id)
        if st["opened_at"] is None:
            cur.execute(
                "UPDATE review_verifications SET opened_by = %s, opened_at = NOW(), "
                "status = IF(status IN ('unassigned','assigned'), 'in_progress', status) WHERE review_id = %s",
                (user["user_id"], review_id),
            )
        _event(cur, review_id, user["user_id"], "open")
    return get_verification(review_id, user)


@app.post("/verifications/{review_id}/checks")
def check(review_id: int, body: CheckIn, user: dict = Depends(require_admin)):
    with get_conn() as conn, conn.cursor() as cur:
        st = _state(cur, review_id)
        if st["status"] in ("completed", "confirmed"):
            raise HTTPException(409, "已審核完成")
        _event(cur, review_id, user["user_id"], body.check, body.result, body.note)
    return get_verification(review_id, user)


@app.post("/verifications/{review_id}/complete")
def complete(review_id: int, user: dict = Depends(require_admin)):
    with get_conn() as conn, conn.cursor() as cur:
        st = _state(cur, review_id)
        if st["status"] in ("completed", "confirmed"):
            raise HTTPException(409, "已審核完成")
        if st["opened_at"] is None:
            raise HTTPException(409, "尚未點開核實，不能直接完成")
        cur.execute(
            "UPDATE review_verifications SET completed_by = %s, completed_at = NOW(), status = 'completed' "
            "WHERE review_id = %s",
            (user["user_id"], review_id),
        )
        _event(cur, review_id, user["user_id"], "complete")
    return get_verification(review_id, user)


@app.post("/verifications/{review_id}/confirm")
def confirm(review_id: int, user: dict = Depends(require_supervisor)):
    with get_conn() as conn, conn.cursor() as cur:
        st = _state(cur, review_id)
        if st["status"] != "completed":
            raise HTTPException(409, "需先審核完成才能由主管確認")
        cur.execute(
            "UPDATE review_verifications SET confirmed_by = %s, confirmed_at = NOW(), status = 'confirmed' "
            "WHERE review_id = %s",
            (user["user_id"], review_id),
        )
        _event(cur, review_id, user["user_id"], "confirm")
    return get_verification(review_id, user)
