from datetime import datetime, timedelta, timezone

import bcrypt
import jwt
from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from .config import JWT_EXPIRE_MINUTES, JWT_SECRET, MAX_FAILED_LOGIN
from .db import get_conn

bearer = HTTPBearer(auto_error=False)


def login(email: str, password: str, ip: str) -> str | None:
    with get_conn() as conn, conn.cursor() as cur:
        cur.execute(
            "SELECT u.user_id, u.password_hash, u.role, u.status, a.level AS admin_level "
            "FROM users u LEFT JOIN admins a ON a.user_id = u.user_id WHERE u.email = %s",
            (email,),
        )
        u = cur.fetchone()
        ok = bool(u and u["status"] == "active"
                  and bcrypt.checkpw(password.encode(), u["password_hash"].encode()))
        cur.execute(
            "INSERT INTO login_attempts (user_id, email, success, ip_address) VALUES (%s, %s, %s, %s)",
            (u["user_id"] if u else None, email, ok, ip),
        )
        if u and ok:
            cur.execute("UPDATE users SET failed_login_count = 0, last_login_at = NOW() WHERE user_id = %s",
                        (u["user_id"],))
        elif u and u["status"] == "active":
            cur.execute(
                "UPDATE users SET failed_login_count = failed_login_count + 1, "
                "status = IF(failed_login_count + 1 >= %s, 'locked', status) WHERE user_id = %s",
                (MAX_FAILED_LOGIN, u["user_id"]),
            )
    if not ok:
        return None
    payload = {
        "sub": str(u["user_id"]),
        "role": u["role"],
        "admin_level": u["admin_level"],
        "exp": datetime.now(timezone.utc) + timedelta(minutes=JWT_EXPIRE_MINUTES),
    }
    return jwt.encode(payload, JWT_SECRET, algorithm="HS256")


def current_user(cred: HTTPAuthorizationCredentials | None = Depends(bearer)) -> dict:
    if cred is None:
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "需要登入")
    try:
        data = jwt.decode(cred.credentials, JWT_SECRET, algorithms=["HS256"])
    except jwt.PyJWTError:
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Token 無效或已過期")
    data["user_id"] = int(data["sub"])
    return data


def require_admin(user: dict = Depends(current_user)) -> dict:
    if user["role"] != "admin":
        raise HTTPException(status.HTTP_403_FORBIDDEN, "僅限管理員")
    return user


def require_supervisor(user: dict = Depends(require_admin)) -> dict:
    if user["admin_level"] != "supervisor":
        raise HTTPException(status.HTTP_403_FORBIDDEN, "僅限主管")
    return user
