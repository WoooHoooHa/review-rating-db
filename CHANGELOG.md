# 版本紀錄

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

