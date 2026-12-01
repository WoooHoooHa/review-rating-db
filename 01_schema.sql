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
