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
