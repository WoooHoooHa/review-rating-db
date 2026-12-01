# 版本紀錄

## v5.0：Python REST API 與畫面調整

- 新增 `api/`：FastAPI 13 個端點，JWT + bcrypt 登入、失敗 5 次鎖定、四層權限（公開、登入、管理員、主管）
- 評論核實流程 API：分派、點開、核實、審核完成、主管確認，同一交易更新現況與事件紀錄，狀態不符回 409
- pytest 11 個測試；GitHub Actions 每次 push 與 PR 自動在 MySQL 8.0 上執行
- Docker Compose 一鍵啟動 MySQL 與 API
- 核實人員改為涂涂、珍奶加雞排、不要熬夜了傷身體、晨貓子、灑貓糧；主管改為百米七秒雪狐、地球上最後一隻小汐、阿土柏謙牽手
- 新增 10 款 2 個月內上架的新產品與 Q17 查詢
- 銷售獎金預測：Admin 保留原樣；其他身分改為馬賽克折線圖加四色 A/B/C/D 區間，滑過放大並出現「下好離手」；B 區改為精準預測 ±1%、獎勵 3 倍；左側新增 2 個月內上架新產品 TOP10

## v4.0：平台營運模組

- 新增 `sql/08_platform.sql`：14 張資料表、2 個檢視表，全部 24 張表
- 帳號：基本資料（實名或匿名、電話、地址、喜愛品牌、品牌資源、備註）、管理員層級、角色權限、登入工作階段；登入次數、最新登入、平均停留時間由檢視表計算
- 企業：一般折扣、A/B/C 級折扣、剩餘優惠點數
- 評論核實：三個信號燈、分派、核實、審核完成、主管確認，現況表與事件紀錄表分開
- 站內信、面談申請（須同意免責聲明）
- 家電熱度、銷售獎金預測活動（規則見 docs/SALES_CONTEST.md）
- Demo：Admin 最新評論改為日期時間並加入信號燈操作與核實紀錄；Company 可對 KOL 發站內信、申請面談；KOL 新增關注企業 TOP3、站內信、洽談月曆、近期待辦；unpaid User 新增家電熱度 TOP10 與關鍵字搜尋；全身分新增銷售獎金預測
- 新 ER 圖 `docs/er_full.png`，依模組分色

## v3.0：帳號類型切換

- Demo 右上角切換 Admin、Company、KOL、unpaid User、User，各身分看到不同區塊
- 主視覺「KOL幫你寫客訴!!」；unpaid User 的 KOL 明細加上馬賽克與升級文案
- 頁面移除 SQL 程式碼與計分公式，只呈現結果；欄位改為中文
- 區塊改名：最新評論、評論準確度 TOP10、我的預測明細、依會員類型比較平均準確度
- 一般會員只看得到自己的帳號資料
- ER 圖嵌入頁面，單獨開啟也能顯示

## v2.0：企業參訪排行 TOP5

- 新增 `companies`、`company_profile_views`（`sql/07_company_views.sql`）
- Q9 企業參訪排行 TOP5（CTE、`RANK()`）；Q10 優先扶持名單：準確度高但流量低於平均的評論者
- Demo 新增企業參訪排行區塊，可切換單一企業

## v1.0：評鑑資料庫與線上 Demo

- 6 張評鑑核心資料表：產品、故障類型、評論者、評論、保固紀錄、評論者分數
- 檢視表 `v_review_validation`、`v_product_summary`；預存程序 `sp_calc_reviewer_scores`、`sp_reviewer_report`
- 會員帳號 `users`、登入紀錄 `login_attempts`，密碼以 bcrypt 雜湊儲存；`examples/auth_demo.py` 註冊與登入示範
- `demo.html`：評論者分數、產品評分、SQL 查詢與執行結果、資料表內容、ER 圖

