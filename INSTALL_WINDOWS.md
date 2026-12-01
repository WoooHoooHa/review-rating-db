# 安裝與執行指南（Windows）

[回到專案說明](../README.md)

全程分成 5 個階段。每一步後面都有「檢查」與「應該看到」，畫面相符才進下一步；不相符就看最後的「常見問題」。

本指南使用 **MySQL 8.4 LTS**（長期支援版）與 **MySQL Workbench**（圖形介面）。

## 階段 1：安裝 MySQL Server

### 步驟 1-1 下載安裝檔

1. 開啟 https://dev.mysql.com/downloads/mysql/
2. 「Select Version」選 **8.4.x LTS**，「Select Operating System」選 **Microsoft Windows**。
3. 找到 **Windows (x86, 64-bit), MSI Installer**，按 **Download**。
4. 下一頁出現登入畫面，按最下方 **No thanks, just start my download.**，不需要註冊。

**檢查**：開啟「下載」資料夾。
**應該看到**：檔名類似 `mysql-8.4.x-winx64.msi`，大小約 100 到 150 MB。

### 步驟 1-2 執行安裝

1. 雙擊 `.msi` 檔。若出現「是否允許此 App 變更你的裝置」，按「是」。
2. 按 **Next**，勾選同意授權，按 **Next**。
3. Setup Type 選 **Typical**。
4. 按 **Install**，等待進度條跑完。
5. 最後一頁保持勾選 **Run MySQL Configurator**，按 **Finish**。

**應該看到**：自動開啟一個標題為 **MySQL Configurator** 的視窗。沒有出現時，從開始功能表搜尋「MySQL Configurator」開啟。

### 步驟 1-3 設定伺服器（MySQL Configurator）

每一頁的處理方式：

| 頁面 | 做法 |
|---|---|
| Welcome / Data Directory | 不改，按 Next |
| Type and Networking | Config Type 保持 **Development Computer**，Port 保持 **3306**，按 Next |
| Accounts and Roles | 在 **MySQL Root Password** 與 **Repeat Password** 輸入同一組密碼，按 Next |
| Windows Service | 保持勾選「Configure MySQL Server as a Windows Service」與「Start the MySQL Server at System Startup」。記下 **Windows Service Name**（通常是 `MySQL84`），按 Next |
| Server File Permissions | 不改，按 Next |
| Sample Databases | 不勾，按 Next |
| Apply Configuration | 按 **Execute** |

root 密碼請寫在紙上或密碼管理器。之後每次登入都要用，忘記需要重設。

**應該看到**：Apply Configuration 頁面每一項前面都變成綠色勾勾，最後一行顯示 `The configuration for MySQL Server 8.4.x was successful.`。按 **Next**、**Finish**。

### 步驟 1-4 確認服務正在執行

1. 按 `Win` 鍵，輸入 `cmd`，開啟「命令提示字元」。
2. 輸入以下指令後按 Enter（服務名稱不是 MySQL84 時，換成步驟 1-3 記下的名稱）：

```
sc query MySQL84
```

**應該看到**其中一行：

```
        STATE              : 4  RUNNING
```

### 步驟 1-5 確認 mysql 程式可用

在同一個命令提示字元輸入（含雙引號）：

```
"C:\Program Files\MySQL\MySQL Server 8.4\bin\mysql.exe" --version
```

**應該看到**類似：

```
C:\Program Files\MySQL\MySQL Server 8.4\bin\mysql.exe  Ver 8.4.x for Win64 on x86_64 (MySQL Community Server - GPL)
```

### 步驟 1-6 用 root 登入一次

```
"C:\Program Files\MySQL\MySQL Server 8.4\bin\mysql.exe" -u root -p
```

出現 `Enter password:` 時輸入 root 密碼。輸入時畫面不會顯示任何字元，這是正常的，輸入完按 Enter。

**應該看到**提示符號變成：

```
mysql>
```

接著輸入：

```
SELECT VERSION();
```

**應該看到**：

```
+-----------+
| VERSION() |
+-----------+
| 8.4.x     |
+-----------+
1 row in set
```

輸入 `exit` 離開。畫面顯示 `Bye`。

階段 1 完成：MySQL 已安裝並在背景執行。

## 階段 2：安裝 MySQL Workbench

### 步驟 2-1 下載與安裝

1. 開啟 https://dev.mysql.com/downloads/workbench/
2. 作業系統選 **Microsoft Windows**，下載 **Windows (x86, 64-bit), MSI Installer**，同樣按 **No thanks, just start my download.**
3. 雙擊安裝檔，一路按 Next，Setup Type 選 **Complete**，按 Install，完成後按 Finish。

若安裝時提示缺少 **Visual C++ Redistributable**，依提示的連結下載 `vc_redist.x64.exe` 安裝後，再重新執行 Workbench 安裝檔。

**檢查**：從開始功能表開啟 **MySQL Workbench**。
**應該看到**：首頁標題「Welcome to MySQL Workbench」，下方 MySQL Connections 區有一個方塊，名稱類似 `Local instance MySQL84`，內容含 `root` 與 `localhost:3306`。

### 步驟 2-2 連線

1. 點 `Local instance MySQL84` 方塊。沒有這個方塊時，按 MySQL Connections 旁的 **+**，Connection Name 填 `local`，其他不改，按 OK，再點新方塊。
2. 輸入 root 密碼，可勾選「Save password in vault」，按 OK。

**應該看到**：開啟一個新分頁，左側 Navigator 有 SCHEMAS 區，中間是空白的查詢編輯區。

## 階段 3：放置專案檔案

### 步驟 3-1 建立資料夾

在 GitHub 專案頁按綠色 **Code → Download ZIP**，解壓縮後把整個資料夾改名為 `rating-mysql`，放到桌面（`C:\Users\你的帳號\Desktop\rating-mysql\`）。

**檢查**：開啟該資料夾。
**應該看到** `sql`、`docs`、`examples` 三個資料夾與 `README.md`。`sql` 資料夾內有 `01_schema.sql` 到 `08_platform.sql`、`all_in_one.sql`、`run_all.sql`。

## 階段 4：執行 SQL（Workbench）

### 步驟 4-1 開啟腳本

Workbench 選單 **File → Open SQL Script...**，選 `rating-mysql\sql\all_in_one.sql`。

**應該看到**：編輯區出現 SQL 內容，第一行是 `-- ===== 01_schema.sql =====`。

### 步驟 4-2 執行全部

按編輯區上方第一個**黃色閃電**圖示（Execute，快捷鍵 `Ctrl + Shift + Enter`）。游標不要選取任何文字，否則只會執行選取的部分。

**應該看到**：

- 下方 **Output** 面板逐行出現綠色勾勾，最後一行沒有紅色叉叉。
- 結果區出現多個分頁（Result 1、Result 2…）。

### 步驟 4-3 重新整理左側清單

在左側 SCHEMAS 區按右上角的重新整理圖示（兩個箭頭）。

**應該看到**：出現 `rating_db`。展開後：

- **Tables**：`issue_types`、`login_attempts`、`products`、`reviewer_scores`、`reviewers`、`reviews`、`users`、`warranty_records`、`companies`、`company_profile_views` 等共 24 張
- **Views**：`v_product_summary`、`v_review_validation`（2 個）
- **Stored Procedures**：`sp_calc_reviewer_scores`、`sp_reviewer_report`（2 個）

### 步驟 4-4 驗證資料筆數

開一個新查詢分頁（`Ctrl + T`），貼上並執行：

```sql
USE rating_db;
SELECT
  (SELECT COUNT(*) FROM products)         AS products,
  (SELECT COUNT(*) FROM reviewers)        AS reviewers,
  (SELECT COUNT(*) FROM reviews)          AS reviews,
  (SELECT COUNT(*) FROM warranty_records) AS warranty_records,
  (SELECT COUNT(*) FROM issue_types)      AS issue_types;
```

**應該看到**：

| products | reviewers | reviews | warranty_records | issue_types |
|---|---|---|---|---|
| 4 | 6 | 20 | 22 | 5 |

### 步驟 4-5 執行核心預存程序

```sql
CALL sp_calc_reviewer_scores(CURDATE());
```

**應該看到**：6 列結果，第一列為 `阿哲 / free / 2 / 2 / 100.0 / 40.0 / 0`，與上方「執行結果」表格相同。

這個程序可以重複執行，同一天重算時會先刪除當天舊紀錄再寫入，不會重複。

### 步驟 4-6 查看單一評論者明細

```sql
CALL sp_reviewer_report(2);
```

**應該看到**：小美的 3 則預測，HomeVac S7 為 `confirmed`、20 分，另外兩則為 `not_confirmed`、0 分。

階段 4 完成：作品可以展示。

## 階段 5（選做）：用 Workbench 自動產生 ER 圖

1. 選單 **Database → Reverse Engineer...**
2. 連線選剛才的本機連線，按 Next，輸入密碼。
3. 勾選 `rating_db`，一路按 Next，最後按 Execute、Finish。

**應該看到**：一張 24 個方塊的圖，方塊之間以線連接，與 README 中的 ER 圖關係相同。可用 **File → Export → Export as PNG** 輸出。

## 另一種執行方式：命令列

在命令提示字元依序輸入：

```
chcp 65001
cd /d %USERPROFILE%\Desktop\rating-mysql\sql
"C:\Program Files\MySQL\MySQL Server 8.4\bin\mysql.exe" -u root -p --default-character-set=utf8mb4
```

輸入密碼，出現 `mysql>` 後輸入：

```
source run_all.sql
```

**應該看到**：畫面印出多個以 `+----` 框起來的表格，其中「準確度高於全體平均的評論者」為阿哲與 Ivy，接著是會員帳號清單，之後是企業參訪排行 TOP5（第一名 Ken，18 次）與優先扶持名單（阿哲、Ivy），最後一個表格是帳號活躍度（13 個帳號）。

`chcp 65001` 讓命令提示字元正確顯示中文，畫面會先印出 `Active code page: 65001`。

## 常見問題

| 狀況 | 原因與處理 |
|---|---|
| `sc query` 顯示 `STATE : 1 STOPPED` | 服務沒有啟動。以系統管理員身分開啟命令提示字元，輸入 `net start MySQL84`，應顯示「MySQL84 服務已經啟動成功」 |
| `sc query` 顯示「指定的服務並未以已安裝的服務存在」 | 服務名稱不同。輸入 `sc query type= service state= all \| findstr /i mysql` 查出實際名稱 |
| 「系統找不到指定的路徑」 | 安裝路徑不同。開啟 `C:\Program Files\MySQL\`，確認資料夾名稱（例如 `MySQL Server 8.0`），把指令中的路徑換掉 |
| `ERROR 1045 (28000): Access denied for user 'root'@'localhost'` | 密碼錯誤。確認大小寫與輸入法是否為英文 |
| `ERROR 2003 (HY000): Can't connect to MySQL server on 'localhost:3306'` | 服務沒有執行，處理方式同第一列 |
| 中文顯示為問號或亂碼 | Workbench 不會發生；命令列請先執行 `chcp 65001`，並在登入指令加上 `--default-character-set=utf8mb4` |
| Workbench 執行到一半出現紅色叉叉 | 點該行看錯誤訊息。最常見是只選取了部分文字執行；按 `Ctrl + A` 取消後改為不選取，重新按閃電圖示。`all_in_one.sql` 開頭會刪除重建資料庫，可放心重跑 |
| `ERROR 1175` safe update mode | 本專案已將 `calc_date` 放在主鍵第一欄，不會觸發；若自行修改程式出現此錯誤，在 Workbench 選單 Edit → Preferences → SQL Editor 取消勾選「Safe Updates」後重新連線 |

---

