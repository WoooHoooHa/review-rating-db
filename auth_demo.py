"""
會員註冊與登入示範（Python + MySQL + bcrypt）

安裝套件：pip install bcrypt pymysql
執行前先跑完 sql/all_in_one.sql，並修改下方 DB 的密碼。
執行：python auth_demo.py
"""
import bcrypt
import pymysql

DB = dict(host="localhost", user="root", password="你的root密碼",
          database="rating_db", charset="utf8mb4")
MAX_FAILED = 5  # 連續失敗 5 次鎖定帳號


def register(conn, email, password, role="company", reviewer_id=None):
    # bcrypt 自動產生隨機 salt，cost 12 約需 0.2 秒，增加暴力破解成本
    hashed = bcrypt.hashpw(password.encode("utf-8"), bcrypt.gensalt(rounds=12))
    with conn.cursor() as cur:
        # 一律使用參數化查詢，避免 SQL injection
        cur.execute(
            "INSERT INTO users (email, password_hash, role, reviewer_id) "
            "VALUES (%s, %s, %s, %s)",
            (email, hashed.decode("ascii"), role, reviewer_id),
        )
    conn.commit()


def login(conn, email, password, ip="127.0.0.1"):
    with conn.cursor() as cur:
        cur.execute(
            "SELECT user_id, password_hash, status, failed_login_count "
            "FROM users WHERE email = %s",
            (email,),
        )
        row = cur.fetchone()

        ok = False
        if row and row[2] == "active":
            ok = bcrypt.checkpw(password.encode("utf-8"), row[1].encode("ascii"))

        user_id = row[0] if row else None
        cur.execute(
            "INSERT INTO login_attempts (user_id, email, success, ip_address) "
            "VALUES (%s, %s, %s, %s)",
            (user_id, email, ok, ip),
        )
        if row and ok:
            cur.execute(
                "UPDATE users SET failed_login_count = 0, last_login_at = NOW() "
                "WHERE user_id = %s",
                (user_id,),
            )
        elif row and row[2] == "active":
            cur.execute(
                "UPDATE users SET failed_login_count = failed_login_count + 1, "
                "status = IF(failed_login_count + 1 >= %s, 'locked', status) "
                "WHERE user_id = %s",
                (MAX_FAILED, user_id),
            )
    conn.commit()
    # 不區分「帳號不存在」與「密碼錯誤」，避免洩漏哪些 email 已註冊
    return ok


if __name__ == "__main__":
    conn = pymysql.connect(**DB)
    with conn.cursor() as cur:
        cur.execute("DELETE FROM users WHERE email = 'shop@example.com'")
    conn.commit()

    register(conn, "shop@example.com", "Shop#2025")
    print("新帳號登入（正確密碼）:", login(conn, "shop@example.com", "Shop#2025"))
    print("新帳號登入（錯誤密碼）:", login(conn, "shop@example.com", "wrong"))
    print("範例帳號 azhe 登入:", login(conn, "azhe@example.com", "Demo1234!"))

    with conn.cursor() as cur:
        cur.execute("SELECT email, LEFT(password_hash, 29) AS hash_prefix, status, "
                    "failed_login_count FROM users ORDER BY user_id")
        for r in cur.fetchall():
            print(r)
    conn.close()
