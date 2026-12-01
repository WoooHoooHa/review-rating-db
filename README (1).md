# REST API（Python FastAPI）

串接 `rating_db` 的後端 API：JWT 登入、評論與排行查詢、評論核實流程。互動式文件在 `http://localhost:8000/docs`。

## 啟動

```bash
# 方法一：Docker（含 MySQL 與範例資料）
docker compose up --build

# 方法二：本機已有 MySQL 並跑過 sql/all_in_one.sql
cd api
pip install -r requirements.txt
DB_USER=root DB_PASSWORD=你的密碼 uvicorn app.main:app --reload
```

## 端點

| 方法 | 路徑 | 權限 | 說明 |
|---|---|---|---|
| GET | `/health` | 公開 | 資料庫連線檢查 |
| POST | `/auth/login` | 公開 | bcrypt 驗證密碼，回傳 JWT；連續失敗 5 次鎖定 |
| GET | `/me` | 登入 | 自己的帳號活躍度 |
| GET | `/reviewers/ranking` | 公開 | 評論準確度排行 |
| GET | `/reviews/search?q=` | 公開 | 關鍵字搜尋評論（參數化查詢） |
| GET | `/products/new?months=2` | 公開 | 近 N 個月上架新產品 TOP10 |
| GET | `/verifications` | 管理員 | 核實清單（三個信號燈、進度） |
| GET | `/verifications/{id}` | 管理員 | 核實細節與完整事件紀錄 |
| POST | `/verifications/{id}/assign` | 主管 | 分派核實者 |
| POST | `/verifications/{id}/open` | 管理員 | 點開核實，記錄時間與人員 |
| POST | `/verifications/{id}/checks` | 管理員 | 核實單一信號燈 |
| POST | `/verifications/{id}/complete` | 管理員 | 審核完成（須先點開） |
| POST | `/verifications/{id}/confirm` | 主管 | 主管確認（須先審核完成） |

每個寫入端點在同一個交易內更新 `review_verifications` 並新增一筆 `verification_events`，失敗即 rollback；狀態不符時回 409。

## 測試

```bash
cd api
DB_USER=root DB_PASSWORD=你的密碼 pytest -v
```

11 個測試涵蓋登入失敗與鎖定、權限（401/403）、完整核實流程與事件順序。推上 GitHub 後由 `.github/workflows/test.yml` 自動在 MySQL 8.0 上執行。

範例帳號密碼皆為 `Demo1234!`：主管 `admin@example.com`、專員 `lin.staff@example.com`、付費會員 `member.paid@example.com`。
