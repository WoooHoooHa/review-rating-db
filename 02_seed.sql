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
