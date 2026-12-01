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
