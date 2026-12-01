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
