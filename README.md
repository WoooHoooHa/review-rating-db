# 第三方產品評鑑資料庫（MySQL）

以保固維修紀錄「事後驗證」評論準確度的評鑑資料庫。評論者在評論中指出產品可能出現的問題；之後企業匯入的保固紀錄若出現同類故障，該則評論判定為「事後被證實」，評論者依預測準確度取得貢獻分。

- **技術**：MySQL 8.0 / 8.4、SQL（DDL、DML、檢視表、預存程序、交易、視窗函式、CTE）、Python FastAPI REST API（JWT + bcrypt）、pytest、Docker Compose、GitHub Actions
- **規模**：24 張資料表、4 個檢視表、2 個預存程序、17 段示範查詢、13 個 API 端點，附範例資料可直接執行
- **線上 Demo**：`demo.html`，右上角切換 Admin、Company、KOL、unpaid User、User 五種帳號類型，非 Admin 介面頂端有輪播 Banner，各自看到不同的畫面（評論核實信號燈、KOL 排行、洽談行事曆、企業參訪排行、銷售獎金預測、家電熱度與評論搜尋等）。頁面只呈現查詢結果，不需安裝 MySQL（以 GitHub Pages 發布，網址見右側 About）
- **其他頁面**：系統藍圖 `index.html`、作品說明 `portfolio.html`

## REST API（v5）

`api/` 以 Python FastAPI 串接資料庫，提供登入、查詢與評論核實流程的 REST 端點，詳見 [api/README.md](api/README.md)。

- 登入：bcrypt 驗證密碼後發 JWT，連續失敗 5 次鎖定；登入失敗不區分帳號不存在或密碼錯誤
- 權限：公開、登入、管理員、主管四層，以 FastAPI 依賴注入檢查，回 401 或 403
- 核實流程：分派、點開、核實信號燈、審核完成、主管確認；每個動作在同一交易內更新現況並寫入事件紀錄，狀態不符回 409
- 測試：11 個 pytest 測試，`.github/workflows/test.yml` 在每次 push 與 PR 時於 MySQL 8.0 上自動執行
- 一鍵啟動：`docker compose up --build`，API 文件在 `http://localhost:8000/docs`

## 解決的問題

一般評論網站的分數容易被灌水，也無法分辨評論者的判斷是否可靠。本資料庫以三條規則處理：

1. **用事後資料驗證預測**：只採計評論發表「之後」的保固紀錄，評論者無法看到故障資料再補寫評論。
2. **理性評論與推廣內容分開**：推廣內容（`track = 'promo'`）不計入官方評分與準確度。
3. **付費不影響分數**：付費會員只多看資料，`member_type` 不出現在任何計分公式中。

## ER 圖

```mermaid
erDiagram
    products        ||--o{ reviews          : "被評論"
    products        ||--o{ warranty_records : "產生保固紀錄"
    issue_types     ||--o{ reviews          : "預測故障類型"
    issue_types     ||--o{ warranty_records : "實際故障類型"
    reviewers       ||--o{ reviews          : "撰寫"
    reviewers       ||--o{ reviewer_scores  : "每次計算一筆"
    reviewers       ||--o| users            : "登入帳號"
    users           ||--o{ login_attempts   : "登入紀錄"
    companies       ||--o{ company_profile_views : "點擊"
    reviewers       ||--o{ company_profile_views : "被參訪"

    products {
        INT product_id PK
        VARCHAR product_name UK
        VARCHAR brand
        DATE launch_date
    }
    issue_types {
        VARCHAR issue_code PK
        VARCHAR issue_name
    }
    reviewers {
        INT reviewer_id PK
        VARCHAR nickname
        ENUM member_type "free / paid"
    }
    reviews {
        INT review_id PK
        INT product_id FK
        INT reviewer_id FK
        ENUM track "rational / promo"
        TINYINT rating "1-5"
        VARCHAR predicted_issue FK
        BOOLEAN has_purchase_proof
        DATE review_date
    }
    warranty_records {
        INT record_id PK
        INT product_id FK
        VARCHAR issue_code FK
        DATE record_date
    }
    reviewer_scores {
        DATE calc_date PK
        INT reviewer_id PK
        DECIMAL accuracy_pct
        DECIMAL contribution_points
    }
    users {
        INT user_id PK
        VARCHAR email UK
        CHAR password_hash "bcrypt 60 字元"
        ENUM role "reviewer / member / company / admin"
        INT reviewer_id FK
        ENUM status "active / locked / disabled"
    }
    login_attempts {
        BIGINT attempt_id PK
        INT user_id FK
        BOOLEAN success
        DATETIME attempted_at
    }
    companies {
        INT company_id PK
        VARCHAR company_name UK
        VARCHAR industry
        ENUM plan "basic / pro"
    }
    company_profile_views {
        BIGINT view_id PK
        INT company_id FK
        INT reviewer_id FK
        DATETIME viewed_at
        ENUM source "search / product_page / report / ranking"
    }
```

上圖為評鑑核心與帳號、企業參訪模組。全部 24 張資料表與外鍵（依模組分色）：

![完整 ER 圖](docs/er_full.png)

## 資料表

| 資料表 | 用途 |
|---|---|
| `products` | 產品，含上市日期（判斷是否為早期發現） |
| `issue_types` | 故障類型代碼表，評論與保固紀錄共用，確保兩邊可比對 |
| `reviewers` | 評論者，`member_type` 為 free 或 paid |
| `reviews` | 評論，`track` 區分理性評論與推廣內容，`predicted_issue` 為預測的故障 |
| `warranty_records` | 保固維修紀錄，已去識別化，不存顧客姓名 |
| `reviewer_scores` | 評論者分數，主鍵為（計算日期, 評論者），每次計算另存一筆 |
| `users` | 會員帳號，密碼只存 bcrypt 雜湊值 |
| `login_attempts` | 登入紀錄，成功與失敗都記錄，供稽核與帳號鎖定 |
| `companies` | 企業客戶 |
| `company_profile_views` | 企業點進評論者頁面的紀錄，一次點擊一筆 |

## 驗證與計分規則

1. 只驗證理性評論中有提出預測問題的評論。
2. 評論發表**之後** 365 天內，同產品、同故障類型的保固紀錄達 3 筆以上，判定為 `confirmed`。
3. 觀察期未結束且未達門檻為 `pending`；觀察期結束仍未達門檻為 `not_confirmed`。
4. 每則被證實的評論 10 分；沒有購買證明 ×0.5；產品上市 90 天內發表 ×2。

## 會員帳號與密碼

- `password_hash` 固定 `CHAR(60)`，存放 bcrypt 輸出（例如 `$2b$12$...`）。salt 已包含在雜湊值內，不另開欄位。
- 雜湊在應用程式端產生，資料庫只儲存與比對 email。`CHECK` 約束拒絕非 bcrypt 格式的值，防止誤存明碼。
- 連續登入失敗 5 次，`status` 改為 `locked`；每次登入都寫入 `login_attempts`。
- 登入失敗時不區分「帳號不存在」與「密碼錯誤」，避免洩漏哪些 email 已註冊。
- 註冊與登入流程範例：[examples/auth_demo.py](examples/auth_demo.py)（參數化查詢，防 SQL injection）。

範例帳號 `azhe@example.com`、`xiaomei@example.com`、`admin@example.com`，密碼皆為 `Demo1234!`。三筆雜湊值互不相同，因為 bcrypt 每次使用隨機 salt。

## 企業參訪排行 TOP5

企業客戶每次點進評論者（KOL）頁面記錄一筆。第三方公司有曝光或行銷資源時，依排行決定投放對象，並找出「判斷準但沒人看」的評論者優先扶持。流量只用於資源分配，不進入計分公式。

`07_company_views.sql` 的 Q9（2025 年 11 月，共 60 筆點擊）：

| 排名 | 評論者 | 會員 | 企業參訪 | 來訪企業數 | 準確度 |
|---|---|---|---|---|---|
| 1 | Ken | paid | 18 | 4 | —（只發推廣） |
| 2 | Sam | paid | 14 | 5 | 50.0% |
| 3 | 小美 | paid | 12 | 5 | 33.3% |
| 4 | 老王 | free | 8 | 4 | 0.0% |
| 5 | Ivy | free | 5 | 3 | 100.0% |

Q10 優先扶持名單（準確度 ≥ 50%、參訪低於平均 10.0 次）：阿哲（3 次，100%）、Ivy（5 次，100%）。流量第一的 Ken 沒有任何預測，準確度最高的阿哲流量最低，流量與判斷品質並不一致，這正是需要主動分配資源的原因。

使用技術：CTE（`WITH`）、視窗函式 `RANK()`、`COUNT(DISTINCT)`、條件聚合、`LIMIT`。

## 平台營運模組（v4）

`sql/08_platform.sql` 新增 14 張資料表與 2 個檢視表：

| 模組 | 資料表 | 說明 |
|---|---|---|
| 帳號與權限 | `account_profiles`、`admins`、`permissions`、`role_permissions`、`user_sessions` | 實名或匿名、電話、地址、喜愛品牌、品牌資源；管理員分專員與主管；角色權限對照。登入次數、最新登入、平均停留時間由 `v_account_activity` 從紀錄計算，不另存 |
| 企業 | `companies` 新增欄位、`company_accounts` | 一般折扣、A/B/C 級折扣、剩餘優惠點數 |
| 評論核實 | `review_verifications`、`verification_events` | 三個信號燈（購買憑證、客訴照片、同型號客訴 ≥ 3 件）；分派、點開、核實、審核完成、主管確認各記時間與人員 |
| 站內信與面談 | `messages`、`meeting_requests` | 面談申請須勾選免責聲明（`CHECK`） |
| 家電熱度 | `product_views` | 本月熱度 TOP10 |
| 銷售獎金預測 | `sales_contests`、`contest_entries`、`referral_orders` | 規則見 [docs/SALES_CONTEST.md](docs/SALES_CONTEST.md)；獎金以產生欄位計算，退貨自動歸零 |

**核實紀錄為什麼拆成兩張表**：`review_verifications` 每則評論一列，存目前狀態與各關鍵時間，列表頁直接讀取；`verification_events` 只新增不修改，保留每一次點開、核實、分派的完整軌跡，供稽核與爭議查詢。檢視表 `v_review_verification_detail` 把兩者與產品型號、客訴者、管理員姓名合併，即「評論核實細節」。

## 執行結果

以下為 `CALL sp_calc_reviewer_scores(CURDATE());` 在範例資料上的輸出（MySQL 8.0 實測，完整輸出見 [docs/sample_output.txt](docs/sample_output.txt)）：

| 評論者 | 會員 | 預測 | 證實 | 準確度 | 貢獻分 | 推廣內容 |
|---|---|---|---|---|---|---|
| 阿哲 | free | 2 | 2 | 100.0% | 40 | 0 |
| Ivy | free | 2 | 2 | 100.0% | 30 | 0 |
| 小美 | paid | 3 | 1 | 33.3% | 20 | 0 |
| Sam | paid | 2 | 1 | 50.0% | 10 | 1 |
| 老王 | free | 4 | 0 | 0.0% | 0 | 0 |
| Ken | paid | 0 | 0 | — | 0 | 3 |

- Ken 只發推廣內容，準確度為空值，推廣內容另計 3 則。
- 付費會員平均準確度 41.7%，低於免費會員 66.7%，付費身分沒有帶來分數優勢。
- 產品 HomeVac S7 官方平均 2.33 分；若混入推廣內容會變成 3.00 分（`v_product_summary`）。

## 使用的 SQL 技術

| 技術 | 位置 |
|---|---|
| 正規化、主鍵、外鍵、UNIQUE、CHECK 約束 | `01_schema.sql`、`06_users.sql` |
| 複合索引 | `idx_warranty_product_issue (product_id, issue_code, record_date)`，對應驗證時的比對條件 |
| INNER JOIN、LEFT JOIN | `v_review_validation`：LEFT JOIN 保固紀錄，沒有對應紀錄的評論仍會出現，計數為 0 |
| GROUP BY、條件聚合 | `SUM(status = 'confirmed')`、`AVG(CASE WHEN ...)` |
| 檢視表 | 驗證規則集中在 `v_review_validation`，其他查詢共用 |
| 預存程序、交易、錯誤處理 | `sp_calc_reviewer_scores`：`START TRANSACTION` 包住刪除與寫入，發生錯誤即 `ROLLBACK` |
| 子查詢、視窗函式、CTE | `05_demo_queries.sql` 的 Q6（`ROW_NUMBER`）、Q7；`07_company_views.sql` 的 Q9（`RANK`）、Q10（`WITH`） |

## 設計決策

**只算評論之後的保固紀錄**：條件 `w.record_date > r.review_date` 保證是預測而不是事後描述。

**LEFT JOIN 而不是 JOIN**：預測錯誤的評論沒有對應的保固紀錄，INNER JOIN 會讓它們消失，準確度被高估。

**交易**：重算分數包含「刪除當天舊紀錄」與「寫入新紀錄」兩步，交易保證兩步一起成功或一起還原。

**分數另存一筆**：保留每次計算的歷史，發生爭議時可查出當時的分數與依據。

**資料量增加時**：複合索引依比對條件順序建立；再擴大時可將 `v_review_validation` 改為定期寫入實體表。

## 專案結構

```
├── sql/
│   ├── 01_schema.sql         建立資料庫 rating_db 與 6 張評鑑資料表
│   ├── 02_seed.sql           範例資料：4 款產品、6 位評論者、20 則評論、22 筆保固紀錄
│   ├── 03_views.sql          檢視表 v_review_validation、v_product_summary
│   ├── 04_procedures.sql     預存程序 sp_calc_reviewer_scores、sp_reviewer_report
│   ├── 05_demo_queries.sql   7 段示範查詢
│   ├── 06_users.sql          會員帳號與登入紀錄（bcrypt）
│   ├── 07_company_views.sql  企業參訪紀錄、TOP5 排行、優先扶持名單
│   ├── 08_platform.sql       帳號資料與權限、企業折扣、評論核實、站內信與面談、家電熱度、銷售獎金預測
│   ├── all_in_one.sql        以上 8 個檔案合併，給 MySQL Workbench 一次執行
│   └── run_all.sql           給命令列 source 使用
├── api/                      FastAPI REST API、pytest 測試、Dockerfile
├── docker-compose.yml        MySQL + API 一鍵啟動
├── .github/workflows/        GitHub Actions 自動測試
├── examples/auth_demo.py     註冊與登入示範（Python + bcrypt）
├── docs/
│   ├── INSTALL_WINDOWS.md    Windows 安裝與執行步驟
│   ├── er_diagram.png        評鑑核心 ER 圖
│   ├── er_full.png           全部資料表 ER 圖
│   └── SALES_CONTEST.md      銷售獎金預測活動規則
│   └── sample_output.txt     全部腳本的實際執行輸出
├── CHANGELOG.md              版本紀錄
├── demo.html                 線上 Demo，五種帳號類型（資料取自 MySQL 實際執行結果）
├── index.html                系統藍圖（GitHub Pages 首頁）
└── portfolio.html            作品說明頁
```

## 如何執行

需要 MySQL 8.0 以上。

**MySQL Workbench**：File → Open SQL Script 開啟 `sql/all_in_one.sql`，按黃色閃電執行全部。

**命令列**：

```bash
cd sql
mysql -u root -p --default-character-set=utf8mb4
mysql> source run_all.sql
```

執行後驗證：

```sql
USE rating_db;
CALL sp_calc_reviewer_scores(CURDATE());   -- 計算所有評論者分數
CALL sp_reviewer_report(2);                -- 小美的預測明細
SELECT * FROM v_product_summary;           -- 產品摘要
```

`all_in_one.sql` 開頭會刪除並重建 `rating_db`，可重複執行。從零安裝 MySQL 的完整步驟見 [docs/INSTALL_WINDOWS.md](docs/INSTALL_WINDOWS.md)。

**會員登入示範（選用）**：

```bash
pip install bcrypt pymysql
python examples/auth_demo.py   # 先修改檔案內的資料庫密碼
```
