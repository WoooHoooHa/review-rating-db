-- ===== 01_schema.sql =====
-- =========================================================
-- 01_schema.sql  建立資料庫與資料表
-- 第三方產品評鑑系統：以保固維修紀錄事後驗證評論
-- 適用 MySQL 8.0 / 8.4
-- =========================================================

SET NAMES utf8mb4;

DROP DATABASE IF EXISTS rating_db;
CREATE DATABASE rating_db
  DEFAULT CHARACTER SET utf8mb4
  DEFAULT COLLATE utf8mb4_unicode_ci;
USE rating_db;

-- 1. 產品
CREATE TABLE products (
  product_id    INT          NOT NULL AUTO_INCREMENT,
  product_name  VARCHAR(50)  NOT NULL,
  brand         VARCHAR(50)  NOT NULL,
  category      VARCHAR(30)  NOT NULL,
  launch_date   DATE         NOT NULL,
  PRIMARY KEY (product_id),
  UNIQUE KEY uk_products_name (product_name)
) ENGINE=InnoDB COMMENT='被評鑑的產品';

-- 2. 故障類型（代碼表）
CREATE TABLE issue_types (
  issue_code  VARCHAR(20)  NOT NULL,
  issue_name  VARCHAR(30)  NOT NULL,
  PRIMARY KEY (issue_code)
) ENGINE=InnoDB COMMENT='評論預測與保固紀錄共用的故障分類';

-- 3. 評論者
--    member_type：free 一般會員 / paid 付費會員
--    付費只影響「看得到哪些資料」，不出現在任何計分公式中
CREATE TABLE reviewers (
  reviewer_id  INT          NOT NULL AUTO_INCREMENT,
  nickname     VARCHAR(30)  NOT NULL,
  member_type  ENUM('free','paid') NOT NULL DEFAULT 'free',
  joined_at    DATE         NOT NULL,
  PRIMARY KEY (reviewer_id)
) ENGINE=InnoDB COMMENT='評論者';

-- 4. 評論
--    track：rational 理性評論（計入評等與準確度）
--           promo    推廣／推薦內容（另計推廣點數，不計入評等）
--    predicted_issue：評論中指出的潛在問題，NULL 表示沒有提出預測
CREATE TABLE reviews (
  review_id           INT          NOT NULL AUTO_INCREMENT,
  product_id          INT          NOT NULL,
  reviewer_id         INT          NOT NULL,
  track               ENUM('rational','promo') NOT NULL,
  rating              TINYINT      NOT NULL,
  predicted_issue     VARCHAR(20)  NULL,
  has_purchase_proof  BOOLEAN      NOT NULL DEFAULT FALSE,
  review_date         DATE         NOT NULL,
  content             VARCHAR(200) NOT NULL,
  PRIMARY KEY (review_id),
  CONSTRAINT fk_reviews_product  FOREIGN KEY (product_id)      REFERENCES products(product_id),
  CONSTRAINT fk_reviews_reviewer FOREIGN KEY (reviewer_id)     REFERENCES reviewers(reviewer_id),
  CONSTRAINT fk_reviews_issue    FOREIGN KEY (predicted_issue) REFERENCES issue_types(issue_code),
  CONSTRAINT ck_reviews_rating   CHECK (rating BETWEEN 1 AND 5),
  KEY idx_reviews_product_issue (product_id, predicted_issue, review_date)
) ENGINE=InnoDB COMMENT='評論';

-- 5. 保固維修紀錄（企業匯入，已去識別化，不存顧客姓名）
CREATE TABLE warranty_records (
  record_id            INT          NOT NULL AUTO_INCREMENT,
  product_id           INT          NOT NULL,
  issue_code           VARCHAR(20)  NOT NULL,
  record_date          DATE         NOT NULL,
  days_after_purchase  INT          NOT NULL,
  PRIMARY KEY (record_id),
  CONSTRAINT fk_warranty_product FOREIGN KEY (product_id) REFERENCES products(product_id),
  CONSTRAINT fk_warranty_issue   FOREIGN KEY (issue_code) REFERENCES issue_types(issue_code),
  KEY idx_warranty_product_issue (product_id, issue_code, record_date)
) ENGINE=InnoDB COMMENT='保固維修紀錄';

-- 6. 評論者分數（由預存程序 sp_calc_reviewer_scores 計算後寫入）
--    rational_* 欄位：理性評論的預測準確度與貢獻分
--    promo_*    欄位：推廣內容另計，與準確度分開
CREATE TABLE reviewer_scores (
  reviewer_id          INT           NOT NULL,
  calc_date            DATE          NOT NULL,
  predictions          INT           NOT NULL,
  confirmed            INT           NOT NULL,
  accuracy_pct         DECIMAL(5,1)  NULL,
  contribution_points  DECIMAL(8,1)  NOT NULL,
  promo_reviews        INT           NOT NULL,
  PRIMARY KEY (calc_date, reviewer_id),
  CONSTRAINT fk_scores_reviewer FOREIGN KEY (reviewer_id) REFERENCES reviewers(reviewer_id)
) ENGINE=InnoDB COMMENT='評論者分數，每次計算另存一筆，不覆蓋舊紀錄';

-- ===== 02_seed.sql =====
-- =========================================================
-- 02_seed.sql  範例資料
-- 情境：掃地機器人品類，4 款產品、6 位評論者、20 則評論、
--       2025 年的保固維修紀錄
-- =========================================================
USE rating_db;

INSERT INTO issue_types (issue_code, issue_name) VALUES
  ('BATTERY', '電池膨脹或續航衰退'),
  ('BRUSH',   '主刷馬達故障'),
  ('WHEEL',   '驅動輪異音或卡死'),
  ('SENSOR',  '感測器或避障失靈'),
  ('DOCK',    '充電座接觸不良');

INSERT INTO products (product_id, product_name, brand, category, launch_date) VALUES
  (1, 'CleanBot X1', '淨川科技', '掃地機器人', '2025-01-10'),
  (2, 'CleanBot X2', '淨川科技', '掃地機器人', '2025-03-01'),
  (3, 'HomeVac S5',  '家淨電器', '掃地機器人', '2025-02-15'),
  (4, 'HomeVac S7',  '家淨電器', '掃地機器人', '2025-06-01');

INSERT INTO reviewers (reviewer_id, nickname, member_type, joined_at) VALUES
  (1, '阿哲', 'free', '2024-11-01'),
  (2, '小美', 'paid', '2024-12-15'),
  (3, '老王', 'free', '2025-01-05'),
  (4, 'Ken',  'paid', '2025-01-20'),
  (5, 'Ivy',  'free', '2025-02-01'),
  (6, 'Sam',  'paid', '2025-03-01');

INSERT INTO reviews
  (review_id, product_id, reviewer_id, track, rating, predicted_issue, has_purchase_proof, review_date, content)
VALUES
  -- 阿哲：理性評論者，兩次都在上市初期指出問題
  ( 1, 1, 1, 'rational', 3, 'BATTERY', TRUE,  '2025-02-20', '充滿電後機身背面明顯發燙，續航一個月內從 120 分鐘掉到 95 分鐘'),
  ( 2, 2, 1, 'rational', 3, 'BRUSH',   TRUE,  '2025-04-10', '主刷運轉時有間歇性頓挫，纏髮後馬達聲音變尖'),
  ( 3, 3, 1, 'rational', 5, NULL,      TRUE,  '2025-03-20', '使用兩個月沒有異常，邊角清潔表現穩定'),
  -- 小美：付費會員，一次命中、兩次未命中
  ( 4, 4, 2, 'rational', 2, 'SENSOR',  TRUE,  '2025-07-01', '深色地毯邊緣常被誤判為懸崖，會在原地打轉'),
  ( 5, 1, 2, 'rational', 4, 'WHEEL',   TRUE,  '2025-03-01', '左輪轉動時偶有喀喀聲'),
  ( 6, 3, 2, 'rational', 4, 'BATTERY', TRUE,  '2025-04-15', '擔心電池容量偏小，長期可能衰退'),
  -- 老王：預測多次，皆未被保固資料證實
  ( 7, 1, 3, 'rational', 2, 'DOCK',    TRUE,  '2025-02-10', '回充時常對不準充電座'),
  ( 8, 2, 3, 'rational', 2, 'WHEEL',   FALSE, '2025-04-20', '輪子看起來不耐用'),
  ( 9, 4, 3, 'rational', 3, 'BATTERY', TRUE,  '2025-06-20', '電池應該撐不過一年'),
  (10, 3, 3, 'rational', 3, 'SENSOR',  TRUE,  '2025-03-05', '避障偶爾撞到椅腳'),
  -- Ken：熱情粉絲，只發推廣內容（不計入評等與準確度）
  (11, 1, 4, 'promo',    5, NULL,      TRUE,  '2025-01-25', '開箱推薦！外型漂亮，App 很好上手'),
  (12, 2, 4, 'promo',    5, NULL,      TRUE,  '2025-03-05', '新款上市第一時間入手，推爆'),
  (13, 4, 4, 'promo',    5, NULL,      TRUE,  '2025-06-05', '家淨新機，安靜又聰明'),
  -- Ivy：理性評論者，一次在上市初期發現問題
  (14, 1, 5, 'rational', 3, 'BATTERY', TRUE,  '2025-06-15', '用了四個月，電池續航只剩原本的七成'),
  (15, 4, 5, 'rational', 2, 'SENSOR',  TRUE,  '2025-08-20', '雷射頭沾灰後避障明顯變差'),
  (16, 2, 5, 'rational', 4, NULL,      TRUE,  '2025-05-01', '吸力足夠，噪音可接受'),
  -- Sam：付費會員，理性評論與推廣內容都有
  (17, 1, 6, 'rational', 3, 'BATTERY', FALSE, '2025-03-15', '朋友借用時注意到電池鼓起'),
  (18, 2, 6, 'rational', 3, 'BRUSH',   TRUE,  '2025-09-01', '主刷馬達聲音變大'),
  (19, 3, 6, 'promo',    5, NULL,      TRUE,  '2025-04-01', '合作推薦：S5 性價比很高'),
  (20, 3, 5, 'rational', 4, NULL,      TRUE,  '2025-05-10', '適合小坪數，集塵盒偏小');

INSERT INTO warranty_records (product_id, issue_code, record_date, days_after_purchase) VALUES
  -- CleanBot X1：電池問題大量出現
  (1, 'BATTERY', '2025-04-05',  72),
  (1, 'BATTERY', '2025-04-28',  95),
  (1, 'BATTERY', '2025-05-20', 110),
  (1, 'BATTERY', '2025-06-30', 160),
  (1, 'BATTERY', '2025-07-18', 175),
  (1, 'BATTERY', '2025-08-09', 201),
  (1, 'BATTERY', '2025-09-02', 220),
  (1, 'WHEEL',   '2025-05-11', 118),
  -- CleanBot X2：主刷馬達問題
  (2, 'BRUSH',   '2025-05-15',  60),
  (2, 'BRUSH',   '2025-06-10',  85),
  (2, 'BRUSH',   '2025-07-01', 102),
  (2, 'BRUSH',   '2025-07-25', 130),
  (2, 'BRUSH',   '2025-09-20', 190),
  (2, 'WHEEL',   '2025-08-01', 140),
  -- HomeVac S5：零星個案
  (3, 'WHEEL',   '2025-06-01', 100),
  (3, 'SENSOR',  '2025-07-10', 130),
  -- HomeVac S7：感測器問題
  (4, 'SENSOR',  '2025-08-01',  50),
  (4, 'SENSOR',  '2025-08-25',  70),
  (4, 'SENSOR',  '2025-09-15',  95),
  (4, 'SENSOR',  '2025-10-08', 110),
  (4, 'SENSOR',  '2025-11-20', 150),
  (4, 'BATTERY', '2025-10-01', 105);

-- ===== 03_views.sql =====
-- =========================================================
-- 03_views.sql  檢視表
-- 驗證規則（方法論第 1 版）：
--   1. 只驗證「理性評論」且有提出預測問題（predicted_issue 不為 NULL）的評論
--   2. 評論發表「之後」365 天內，同產品、同故障類型的保固紀錄達 3 筆以上，
--      即判定為「事後被證實」（confirmed）
--   3. 365 天觀察期尚未結束且未達門檻：pending（觀察中）
--   4. 觀察期結束仍未達門檻：not_confirmed（未證實）
-- 計分規則：
--   被證實一則 = 10 分
--   有購買證明 ×1，沒有 ×0.5
--   產品上市 90 天內發表（早期發現）×2
--   付費會員身分不出現在公式中
-- =========================================================
USE rating_db;

DROP VIEW IF EXISTS v_review_validation;
CREATE VIEW v_review_validation AS
SELECT
  t.review_id,
  t.reviewer_id,
  t.nickname,
  t.product_name,
  t.predicted_issue,
  t.issue_name,
  t.review_date,
  t.days_since_launch,
  t.has_purchase_proof,
  t.matched_records,
  CASE
    WHEN t.matched_records >= 3 THEN 'confirmed'
    WHEN DATE_ADD(t.review_date, INTERVAL 365 DAY) > CURDATE() THEN 'pending'
    ELSE 'not_confirmed'
  END AS status,
  CASE
    WHEN t.matched_records >= 3
      THEN 10
         * IF(t.has_purchase_proof, 1.0, 0.5)
         * IF(t.days_since_launch <= 90, 2, 1)
    ELSE 0
  END AS points
FROM (
  SELECT
    r.review_id,
    r.reviewer_id,
    rv.nickname,
    p.product_name,
    r.predicted_issue,
    it.issue_name,
    r.review_date,
    DATEDIFF(r.review_date, p.launch_date) AS days_since_launch,
    r.has_purchase_proof,
    COUNT(w.record_id) AS matched_records
  FROM reviews r
  JOIN reviewers   rv ON rv.reviewer_id = r.reviewer_id
  JOIN products    p  ON p.product_id   = r.product_id
  JOIN issue_types it ON it.issue_code  = r.predicted_issue
  LEFT JOIN warranty_records w
         ON w.product_id  = r.product_id
        AND w.issue_code  = r.predicted_issue
        AND w.record_date >  r.review_date
        AND w.record_date <= DATE_ADD(r.review_date, INTERVAL 365 DAY)
  WHERE r.track = 'rational'
  GROUP BY r.review_id, r.reviewer_id, rv.nickname, p.product_name,
           r.predicted_issue, it.issue_name, r.review_date,
           p.launch_date, r.has_purchase_proof
) AS t;

-- 產品摘要：官方分數只取理性評論；推廣內容只計數量，另列「含推廣」平均作對照
DROP VIEW IF EXISTS v_product_summary;
CREATE VIEW v_product_summary AS
SELECT
  p.product_id,
  p.product_name,
  p.brand,
  ROUND(AVG(CASE WHEN r.track = 'rational' THEN r.rating END), 2) AS official_avg_rating,
  SUM(r.track = 'rational')                                       AS rational_reviews,
  SUM(r.track = 'promo')                                          AS promo_reviews,
  ROUND(AVG(r.rating), 2)                                         AS avg_if_promo_counted,
  (SELECT COUNT(*) FROM warranty_records w
    WHERE w.product_id = p.product_id)                            AS warranty_records
FROM products p
LEFT JOIN reviews r ON r.product_id = p.product_id
GROUP BY p.product_id, p.product_name, p.brand;

-- ===== 04_procedures.sql =====
-- =========================================================
-- 04_procedures.sql  預存程序
-- =========================================================
USE rating_db;

DROP PROCEDURE IF EXISTS sp_calc_reviewer_scores;
DROP PROCEDURE IF EXISTS sp_reviewer_report;

DELIMITER //

-- 計算所有評論者的分數，寫入 reviewer_scores
-- 同一天重算時先刪除當天舊紀錄再寫入，以交易包住，失敗則整批還原
CREATE PROCEDURE sp_calc_reviewer_scores(IN p_calc_date DATE)
BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  DELETE FROM reviewer_scores WHERE calc_date = p_calc_date;

  INSERT INTO reviewer_scores
    (reviewer_id, calc_date, predictions, confirmed,
     accuracy_pct, contribution_points, promo_reviews)
  SELECT
    rv.reviewer_id,
    p_calc_date,
    COALESCE(v.predictions, 0),
    COALESCE(v.confirmed, 0),
    ROUND(100 * v.confirmed / NULLIF(v.decided, 0), 1),
    COALESCE(v.points, 0),
    COALESCE(pr.promo_reviews, 0)
  FROM reviewers rv
  LEFT JOIN (
    SELECT reviewer_id,
           COUNT(*)                        AS predictions,
           SUM(status = 'confirmed')       AS confirmed,
           SUM(status <> 'pending')        AS decided,
           SUM(points)                     AS points
    FROM v_review_validation
    GROUP BY reviewer_id
  ) v ON v.reviewer_id = rv.reviewer_id
  LEFT JOIN (
    SELECT reviewer_id, COUNT(*) AS promo_reviews
    FROM reviews
    WHERE track = 'promo'
    GROUP BY reviewer_id
  ) pr ON pr.reviewer_id = rv.reviewer_id;

  COMMIT;

  SELECT s.reviewer_id, rv.nickname, rv.member_type,
         s.predictions, s.confirmed, s.accuracy_pct,
         s.contribution_points, s.promo_reviews
  FROM reviewer_scores s
  JOIN reviewers rv ON rv.reviewer_id = s.reviewer_id
  WHERE s.calc_date = p_calc_date
  ORDER BY s.contribution_points DESC, s.accuracy_pct DESC;
END //

-- 查詢單一評論者每則預測的驗證結果
CREATE PROCEDURE sp_reviewer_report(IN p_reviewer_id INT)
BEGIN
  SELECT review_id, product_name, issue_name, review_date,
         days_since_launch, has_purchase_proof,
         matched_records, status, points
  FROM v_review_validation
  WHERE reviewer_id = p_reviewer_id
  ORDER BY review_date;
END //

DELIMITER ;

-- ===== 05_demo_queries.sql =====
-- =========================================================
-- 05_demo_queries.sql  示範查詢（面試展示用）
-- =========================================================
USE rating_db;

-- Q1 每則預測的驗證結果（JOIN + LEFT JOIN + GROUP BY，見 v_review_validation）
SELECT review_id, nickname, product_name, issue_name, review_date,
       matched_records, status, points
FROM v_review_validation
ORDER BY review_id;

-- Q2 計算並寫入評論者分數（預存程序 + 交易）
CALL sp_calc_reviewer_scores(CURDATE());

-- Q3 單一評論者的明細
CALL sp_reviewer_report(1);

-- Q4 產品摘要：官方分數排除推廣內容
SELECT * FROM v_product_summary ORDER BY product_id;

-- Q5 付費與否不影響分數：依會員類型比較平均準確度
SELECT rv.member_type,
       COUNT(*)                         AS reviewers,
       ROUND(AVG(s.accuracy_pct), 1)    AS avg_accuracy_pct,
       SUM(s.contribution_points)       AS total_points
FROM reviewer_scores s
JOIN reviewers rv ON rv.reviewer_id = s.reviewer_id
WHERE s.calc_date = CURDATE()
GROUP BY rv.member_type;

-- Q6 各產品最常見的故障類型（視窗函式 ROW_NUMBER）
SELECT product_name, issue_name, cnt
FROM (
  SELECT p.product_name, it.issue_name, COUNT(*) AS cnt,
         ROW_NUMBER() OVER (PARTITION BY p.product_id ORDER BY COUNT(*) DESC, it.issue_name) AS rn
  FROM warranty_records w
  JOIN products p     ON p.product_id  = w.product_id
  JOIN issue_types it ON it.issue_code = w.issue_code
  GROUP BY p.product_id, p.product_name, it.issue_name
) x
WHERE rn = 1;

-- Q7 子查詢：準確度高於全體平均的評論者
SELECT rv.nickname, s.accuracy_pct
FROM reviewer_scores s
JOIN reviewers rv ON rv.reviewer_id = s.reviewer_id
WHERE s.calc_date = CURDATE()
  AND s.accuracy_pct > (SELECT AVG(accuracy_pct) FROM reviewer_scores
                        WHERE calc_date = CURDATE());

-- ===== 06_users.sql =====
-- =========================================================
-- 06_users.sql  會員帳號（登入用）
-- 密碼只存 bcrypt 雜湊值，不存明碼。雜湊在應用程式端產生，
-- 資料庫只負責儲存與查詢，見 examples/auth_demo.py
-- =========================================================
USE rating_db;

DROP TABLE IF EXISTS login_attempts;
DROP TABLE IF EXISTS users;

-- 1. 會員帳號
--    password_hash：bcrypt 輸出固定 60 字元，格式 $2b$12$<22 字元 salt><31 字元雜湊>
--                   salt 已包含在雜湊值內，不需要另開欄位
--    reviewer_id：評論者帳號對應 reviewers；企業與管理員帳號為 NULL
CREATE TABLE users (
  user_id             INT          NOT NULL AUTO_INCREMENT,
  email               VARCHAR(255) NOT NULL,
  password_hash       CHAR(60)     NOT NULL,
  role                ENUM('reviewer','company','admin') NOT NULL DEFAULT 'reviewer',
  reviewer_id         INT          NULL,
  status              ENUM('active','locked','disabled') NOT NULL DEFAULT 'active',
  failed_login_count  TINYINT UNSIGNED NOT NULL DEFAULT 0,
  last_login_at       DATETIME     NULL,
  created_at          DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at          DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (user_id),
  UNIQUE KEY uk_users_email (email),
  UNIQUE KEY uk_users_reviewer (reviewer_id),
  CONSTRAINT fk_users_reviewer FOREIGN KEY (reviewer_id) REFERENCES reviewers(reviewer_id),
  CONSTRAINT ck_users_hash     CHECK (password_hash LIKE '$2_$%'),
  CONSTRAINT ck_users_role     CHECK ((role = 'reviewer') = (reviewer_id IS NOT NULL))
) ENGINE=InnoDB COMMENT='會員帳號，密碼以 bcrypt 雜湊儲存';

-- 2. 登入紀錄（成功與失敗都記錄，供稽核與鎖定判斷）
CREATE TABLE login_attempts (
  attempt_id    BIGINT       NOT NULL AUTO_INCREMENT,
  user_id       INT          NULL,
  email         VARCHAR(255) NOT NULL,
  success       BOOLEAN      NOT NULL,
  ip_address    VARCHAR(45)  NOT NULL,
  attempted_at  DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (attempt_id),
  CONSTRAINT fk_attempts_user FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE SET NULL,
  KEY idx_attempts_email_time (email, attempted_at)
) ENGINE=InnoDB COMMENT='登入紀錄';

-- 範例帳號：三個帳號的密碼都是 Demo1234!
-- 同一組密碼產生的雜湊值都不同，因為 bcrypt 每次使用隨機 salt
INSERT INTO users (user_id, email, password_hash, role, reviewer_id) VALUES
  (1, 'azhe@example.com',    '$2b$12$ZyfqGwPxpPMa4UdbnfsIeeKLaYnKRbN1Ght3ooMGb1G6cLqhG7LXS', 'reviewer', 1),
  (2, 'xiaomei@example.com', '$2b$12$fd/PXAyPg6IFnKRRfNaaWOqGi99ffcSdmgaYvYU7eqWlI/caOlo0O', 'reviewer', 2),
  (3, 'admin@example.com',   '$2b$12$jQsydiHOs8sSDIOjsl4bu.PAqMO1qLrWxz6iEPpwypgp6PzwGphAW', 'admin',    NULL);

INSERT INTO login_attempts (user_id, email, success, ip_address, attempted_at) VALUES
  (1, 'azhe@example.com',    TRUE,  '203.0.113.10', '2025-12-01 09:00:00'),
  (2, 'xiaomei@example.com', FALSE, '203.0.113.22', '2025-12-01 09:05:00'),
  (2, 'xiaomei@example.com', TRUE,  '203.0.113.22', '2025-12-01 09:06:00');

-- 查詢：帳號與評論者資料（不選出 password_hash）
SELECT u.user_id, u.email, u.role, rv.nickname, rv.member_type, u.status
FROM users u
LEFT JOIN reviewers rv ON rv.reviewer_id = u.reviewer_id
ORDER BY u.user_id;

-- ===== 07_company_views.sql =====
-- =========================================================
-- 07_company_views.sql  企業參訪紀錄與流量排行
-- 企業客戶每次點進評論者（KOL）頁面記錄一筆。
-- 用途：第三方公司依流量分配曝光與行銷資源，並找出
--       準確度高但流量低的評論者優先扶持。
-- 流量只用於資源分配，不出現在任何計分公式中。
-- =========================================================
USE rating_db;

DROP TABLE IF EXISTS company_profile_views;
DROP TABLE IF EXISTS companies;

-- 1. 企業客戶
CREATE TABLE companies (
  company_id    INT          NOT NULL AUTO_INCREMENT,
  company_name  VARCHAR(50)  NOT NULL,
  industry      VARCHAR(30)  NOT NULL,
  plan          ENUM('basic','pro') NOT NULL DEFAULT 'basic',
  PRIMARY KEY (company_id),
  UNIQUE KEY uk_companies_name (company_name)
) ENGINE=InnoDB COMMENT='企業客戶';

-- 2. 企業參訪紀錄：企業點進評論者頁面一次記一筆
--    source：從哪裡點進來（搜尋、產品頁、報告引用、排行榜）
CREATE TABLE company_profile_views (
  view_id      BIGINT   NOT NULL AUTO_INCREMENT,
  company_id   INT      NOT NULL,
  reviewer_id  INT      NOT NULL,
  viewed_at    DATETIME NOT NULL,
  source       ENUM('search','product_page','report','ranking') NOT NULL,
  PRIMARY KEY (view_id),
  CONSTRAINT fk_views_company  FOREIGN KEY (company_id)  REFERENCES companies(company_id),
  CONSTRAINT fk_views_reviewer FOREIGN KEY (reviewer_id) REFERENCES reviewers(reviewer_id),
  KEY idx_views_reviewer_time (reviewer_id, viewed_at),
  KEY idx_views_company_time  (company_id, viewed_at)
) ENGINE=InnoDB COMMENT='企業參訪評論者頁面的點擊紀錄';

INSERT INTO companies (company_id, company_name, industry, plan) VALUES
  (1, '淨川科技', '家電製造', 'pro'),
  (2, '家淨電器', '家電製造', 'pro'),
  (3, '好物通路', '電商零售', 'basic'),
  (4, '安心延保', '保險服務', 'basic'),
  (5, '星點行銷', '數位行銷', 'basic');

-- 2025 年 11 月共 60 筆點擊
INSERT INTO company_profile_views (company_id, reviewer_id, viewed_at, source) VALUES
  (5, 3, '2025-11-01 12:33:00', 'report'),
  (3, 6, '2025-11-01 16:22:00', 'product_page'),
  (1, 2, '2025-11-01 18:09:00', 'search'),
  (5, 4, '2025-11-02 17:13:00', 'search'),
  (5, 4, '2025-11-02 18:13:00', 'ranking'),
  (4, 6, '2025-11-03 11:28:00', 'ranking'),
  (2, 4, '2025-11-03 18:19:00', 'ranking'),
  (2, 5, '2025-11-04 12:30:00', 'product_page'),
  (2, 2, '2025-11-04 14:38:00', 'search'),
  (5, 6, '2025-11-04 16:03:00', 'product_page'),
  (3, 4, '2025-11-04 17:45:00', 'search'),
  (2, 6, '2025-11-05 10:11:00', 'product_page'),
  (3, 6, '2025-11-05 12:25:00', 'ranking'),
  (3, 4, '2025-11-05 15:41:00', 'search'),
  (5, 6, '2025-11-06 13:18:00', 'search'),
  (1, 2, '2025-11-07 10:13:00', 'ranking'),
  (3, 5, '2025-11-07 16:39:00', 'search'),
  (1, 4, '2025-11-08 09:35:00', 'product_page'),
  (5, 6, '2025-11-09 11:52:00', 'ranking'),
  (4, 5, '2025-11-09 12:44:00', 'report'),
  (5, 6, '2025-11-09 15:22:00', 'ranking'),
  (4, 2, '2025-11-10 10:09:00', 'search'),
  (5, 3, '2025-11-10 10:44:00', 'report'),
  (3, 4, '2025-11-10 12:50:00', 'product_page'),
  (5, 4, '2025-11-10 17:52:00', 'product_page'),
  (5, 3, '2025-11-12 11:22:00', 'product_page'),
  (4, 2, '2025-11-13 10:30:00', 'ranking'),
  (5, 2, '2025-11-13 11:40:00', 'report'),
  (3, 4, '2025-11-14 11:34:00', 'search'),
  (5, 4, '2025-11-14 14:29:00', 'ranking'),
  (1, 4, '2025-11-14 15:04:00', 'product_page'),
  (2, 2, '2025-11-14 17:23:00', 'report'),
  (3, 6, '2025-11-16 10:03:00', 'report'),
  (1, 4, '2025-11-17 15:10:00', 'report'),
  (1, 4, '2025-11-18 15:03:00', 'search'),
  (5, 3, '2025-11-18 17:21:00', 'product_page'),
  (1, 4, '2025-11-19 18:40:00', 'product_page'),
  (3, 2, '2025-11-20 09:04:00', 'product_page'),
  (3, 2, '2025-11-20 14:30:00', 'search'),
  (2, 4, '2025-11-21 18:03:00', 'ranking'),
  (2, 6, '2025-11-22 12:00:00', 'ranking'),
  (5, 6, '2025-11-22 16:18:00', 'ranking'),
  (3, 6, '2025-11-23 14:38:00', 'ranking'),
  (2, 2, '2025-11-23 17:39:00', 'search'),
  (2, 3, '2025-11-23 17:58:00', 'search'),
  (3, 5, '2025-11-24 09:01:00', 'report'),
  (4, 3, '2025-11-24 12:12:00', 'ranking'),
  (3, 3, '2025-11-24 13:30:00', 'product_page'),
  (3, 4, '2025-11-24 16:18:00', 'search'),
  (1, 6, '2025-11-25 17:36:00', 'report'),
  (5, 3, '2025-11-26 12:51:00', 'product_page'),
  (4, 5, '2025-11-26 14:23:00', 'search'),
  (5, 6, '2025-11-26 16:04:00', 'search'),
  (1, 4, '2025-11-27 17:06:00', 'report'),
  (1, 2, '2025-11-28 16:29:00', 'ranking'),
  (4, 1, '2025-11-29 11:27:00', 'report'),
  (4, 2, '2025-11-29 17:25:00', 'ranking'),
  (4, 1, '2025-11-30 14:51:00', 'search'),
  (1, 1, '2025-11-30 15:50:00', 'product_page'),
  (2, 4, '2025-11-30 16:26:00', 'search');

-- Q9 企業參訪排行 TOP5（2025 年 11 月）
--    同時列出準確度，對照「流量高」與「判斷準」是否一致
WITH acc AS (
  SELECT reviewer_id,
         ROUND(100 * SUM(status = 'confirmed') / NULLIF(SUM(status <> 'pending'), 0), 1) AS accuracy_pct
  FROM v_review_validation
  GROUP BY reviewer_id
)
SELECT RANK() OVER (ORDER BY COUNT(v.view_id) DESC)  AS view_rank,
       rv.nickname,
       rv.member_type,
       COUNT(v.view_id)                              AS company_views,
       COUNT(DISTINCT v.company_id)                  AS companies,
       SUM(v.source = 'report')                      AS from_reports,
       acc.accuracy_pct
FROM reviewers rv
LEFT JOIN company_profile_views v
       ON v.reviewer_id = rv.reviewer_id
      AND v.viewed_at >= '2025-11-01' AND v.viewed_at < '2025-12-01'
LEFT JOIN acc ON acc.reviewer_id = rv.reviewer_id
GROUP BY rv.reviewer_id, rv.nickname, rv.member_type, acc.accuracy_pct
ORDER BY company_views DESC, rv.reviewer_id
LIMIT 5;

-- Q10 優先扶持名單：準確度 ≥ 50% 但流量低於平均的評論者
--     第三方公司有曝光資源時，優先分配給這些人
WITH traffic AS (
  SELECT rv.reviewer_id, rv.nickname, COUNT(v.view_id) AS company_views
  FROM reviewers rv
  LEFT JOIN company_profile_views v
         ON v.reviewer_id = rv.reviewer_id
        AND v.viewed_at >= '2025-11-01' AND v.viewed_at < '2025-12-01'
  GROUP BY rv.reviewer_id, rv.nickname
),
acc AS (
  SELECT reviewer_id,
         ROUND(100 * SUM(status = 'confirmed') / NULLIF(SUM(status <> 'pending'), 0), 1) AS accuracy_pct,
         SUM(points) AS points
  FROM v_review_validation
  GROUP BY reviewer_id
)
SELECT t.nickname,
       t.company_views,
       ROUND((SELECT AVG(company_views) FROM traffic), 1) AS avg_views,
       a.accuracy_pct,
       a.points
FROM traffic t
JOIN acc a ON a.reviewer_id = t.reviewer_id
WHERE a.accuracy_pct >= 50
  AND t.company_views < (SELECT AVG(company_views) FROM traffic)
ORDER BY a.accuracy_pct DESC, t.company_views;

