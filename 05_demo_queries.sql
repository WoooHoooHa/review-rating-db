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
