-- =========================================================
-- 08_platform.sql  平台營運模組
--   A. 帳號基本資料、管理員、權限、登入與停留時間
--   B. 企業折扣與優惠點數、企業帳號
--   C. 評論核實流程（信號燈、分派、核實、審核完成）
--   D. 站內信與面談申請
--   E. 家電熱度
--   F. 銷售獎金預測活動
-- 範例帳號密碼皆為 Demo1234!
-- =========================================================
USE rating_db;

-- ---------- A. 帳號 ----------
ALTER TABLE users MODIFY role ENUM('reviewer','member','company','admin') NOT NULL DEFAULT 'member';

-- 基本資料：與 users 一對一，個資與登入資料分開存放，查詢帳號時不會連帶讀出個資
CREATE TABLE account_profiles (
  user_id          INT          NOT NULL,
  real_name        VARCHAR(30)  NULL,
  display_name     VARCHAR(30)  NOT NULL,
  is_anonymous     BOOLEAN      NOT NULL DEFAULT FALSE,
  phone            VARCHAR(20)  NULL,
  address          VARCHAR(120) NULL,
  favorite_brands  VARCHAR(100) NULL,
  brand_resources  VARCHAR(200) NULL COMMENT '可提供的品牌資源，企業與 KOL 使用',
  membership       ENUM('free','paid') NOT NULL DEFAULT 'free' COMMENT 'member 角色：paid=User，free=unpaid User',
  notes            VARCHAR(200) NULL,
  PRIMARY KEY (user_id),
  CONSTRAINT fk_profiles_user FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE
) ENGINE=InnoDB COMMENT='帳號基本資料';

-- 管理員：分專員與主管，主管可分派核實工作
CREATE TABLE admins (
  user_id     INT          NOT NULL,
  admin_name  VARCHAR(30)  NOT NULL,
  level       ENUM('staff','supervisor') NOT NULL,
  PRIMARY KEY (user_id),
  CONSTRAINT fk_admins_user FOREIGN KEY (user_id) REFERENCES users(user_id)
) ENGINE=InnoDB COMMENT='管理員';

CREATE TABLE permissions (
  perm_code    VARCHAR(30)  NOT NULL,
  description  VARCHAR(60)  NOT NULL,
  PRIMARY KEY (perm_code)
) ENGINE=InnoDB COMMENT='權限代碼';

CREATE TABLE role_permissions (
  role_key   ENUM('admin_supervisor','admin_staff','company','kol','user','unpaid') NOT NULL,
  perm_code  VARCHAR(30) NOT NULL,
  PRIMARY KEY (role_key, perm_code),
  CONSTRAINT fk_roleperm_perm FOREIGN KEY (perm_code) REFERENCES permissions(perm_code)
) ENGINE=InnoDB COMMENT='角色與權限對照';

-- 每次登入到登出記一筆，用來計算平均停留時間
CREATE TABLE user_sessions (
  session_id  BIGINT   NOT NULL AUTO_INCREMENT,
  user_id     INT      NOT NULL,
  started_at  DATETIME NOT NULL,
  ended_at    DATETIME NULL,
  PRIMARY KEY (session_id),
  CONSTRAINT fk_sessions_user FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE,
  KEY idx_sessions_user_time (user_id, started_at)
) ENGINE=InnoDB COMMENT='登入工作階段';

-- ---------- B. 企業 ----------
ALTER TABLE companies
  ADD COLUMN general_discount_pct DECIMAL(4,1) NOT NULL DEFAULT 0  COMMENT '一般折扣 %',
  ADD COLUMN discount_a_pct       DECIMAL(4,1) NOT NULL DEFAULT 0  COMMENT 'A 級折扣 %',
  ADD COLUMN discount_b_pct       DECIMAL(4,1) NOT NULL DEFAULT 0  COMMENT 'B 級折扣 %',
  ADD COLUMN discount_c_pct       DECIMAL(4,1) NOT NULL DEFAULT 0  COMMENT 'C 級折扣 %',
  ADD COLUMN bonus_points         INT          NOT NULL DEFAULT 0  COMMENT '剩餘優惠點數',
  ADD CONSTRAINT ck_companies_points CHECK (bonus_points >= 0);

CREATE TABLE company_accounts (
  user_id     INT NOT NULL,
  company_id  INT NOT NULL,
  PRIMARY KEY (user_id),
  CONSTRAINT fk_compacc_user    FOREIGN KEY (user_id)    REFERENCES users(user_id),
  CONSTRAINT fk_compacc_company FOREIGN KEY (company_id) REFERENCES companies(company_id)
) ENGINE=InnoDB COMMENT='企業帳號隸屬哪家企業';

-- ---------- C. 評論核實 ----------
-- 評論發表時間改記到秒；客訴輔助照片為第二個信號燈
ALTER TABLE reviews
  ADD COLUMN posted_at       DATETIME NULL AFTER review_date,
  ADD COLUMN complaint_photo BOOLEAN  NOT NULL DEFAULT FALSE AFTER has_purchase_proof;

-- 核實現況：每則評論一列，列表頁直接讀取，不必每次彙總事件
CREATE TABLE review_verifications (
  review_id      INT      NOT NULL,
  status         ENUM('unassigned','assigned','in_progress','completed','confirmed') NOT NULL DEFAULT 'unassigned',
  assigned_by    INT      NULL COMMENT '分派者（主管）',
  assignee       INT      NULL COMMENT '被分派的核實者',
  assigned_at    DATETIME NULL,
  opened_by      INT      NULL COMMENT '第一次點開的管理員',
  opened_at      DATETIME NULL,
  completed_by   INT      NULL COMMENT '按下審核完成者',
  completed_at   DATETIME NULL,
  confirmed_by   INT      NULL COMMENT '主管確認者',
  confirmed_at   DATETIME NULL,
  PRIMARY KEY (review_id),
  CONSTRAINT fk_rv_review    FOREIGN KEY (review_id)    REFERENCES reviews(review_id),
  CONSTRAINT fk_rv_assigner  FOREIGN KEY (assigned_by)  REFERENCES admins(user_id),
  CONSTRAINT fk_rv_assignee  FOREIGN KEY (assignee)     REFERENCES admins(user_id),
  CONSTRAINT fk_rv_opener    FOREIGN KEY (opened_by)    REFERENCES admins(user_id),
  CONSTRAINT fk_rv_completer FOREIGN KEY (completed_by) REFERENCES admins(user_id),
  CONSTRAINT fk_rv_confirmer FOREIGN KEY (confirmed_by) REFERENCES admins(user_id),
  CONSTRAINT ck_rv_order CHECK (completed_at IS NULL OR opened_at IS NULL OR completed_at >= opened_at),
  KEY idx_rv_status (status, assignee)
) ENGINE=InnoDB COMMENT='評論核實現況';

-- 核實事件：只新增不修改，保留每一次點開、勾選、分派、完成的時間與人員
CREATE TABLE verification_events (
  event_id   BIGINT   NOT NULL AUTO_INCREMENT,
  review_id  INT      NOT NULL,
  admin_id   INT      NOT NULL,
  action     ENUM('assign','open','check_purchase','check_photo','check_complaints','complete','confirm') NOT NULL,
  result     ENUM('pass','fail') NULL COMMENT '三個信號燈的核實結果',
  acted_at   DATETIME NOT NULL,
  note       VARCHAR(200) NULL,
  PRIMARY KEY (event_id),
  CONSTRAINT fk_ve_review FOREIGN KEY (review_id) REFERENCES reviews(review_id),
  CONSTRAINT fk_ve_admin  FOREIGN KEY (admin_id)  REFERENCES admins(user_id),
  KEY idx_ve_review_time (review_id, acted_at)
) ENGINE=InnoDB COMMENT='核實事件紀錄（稽核軌跡）';

-- ---------- D. 站內信與面談 ----------
CREATE TABLE messages (
  message_id        BIGINT       NOT NULL AUTO_INCREMENT,
  sender_user_id    INT          NOT NULL,
  receiver_user_id  INT          NOT NULL,
  subject           VARCHAR(80)  NOT NULL,
  body              VARCHAR(1000) NOT NULL,
  sent_at           DATETIME     NOT NULL,
  read_at           DATETIME     NULL,
  PRIMARY KEY (message_id),
  CONSTRAINT fk_msg_sender   FOREIGN KEY (sender_user_id)   REFERENCES users(user_id),
  CONSTRAINT fk_msg_receiver FOREIGN KEY (receiver_user_id) REFERENCES users(user_id),
  KEY idx_msg_receiver_time (receiver_user_id, sent_at)
) ENGINE=InnoDB COMMENT='站內信';

-- 第一次面談申請：平台只負責登記，disclaimer_accepted 必須為真才能送出
CREATE TABLE meeting_requests (
  request_id           BIGINT      NOT NULL AUTO_INCREMENT,
  company_id           INT         NOT NULL,
  reviewer_id          INT         NOT NULL,
  requested_by         INT         NOT NULL,
  meeting_at           DATETIME    NOT NULL,
  mode                 ENUM('online','onsite') NOT NULL,
  topic                VARCHAR(100) NOT NULL,
  status               ENUM('requested','accepted','declined','completed') NOT NULL DEFAULT 'requested',
  disclaimer_accepted  BOOLEAN     NOT NULL,
  created_at           DATETIME    NOT NULL,
  PRIMARY KEY (request_id),
  CONSTRAINT fk_meet_company  FOREIGN KEY (company_id)   REFERENCES companies(company_id),
  CONSTRAINT fk_meet_reviewer FOREIGN KEY (reviewer_id)  REFERENCES reviewers(reviewer_id),
  CONSTRAINT fk_meet_user     FOREIGN KEY (requested_by) REFERENCES users(user_id),
  CONSTRAINT ck_meet_disclaimer CHECK (disclaimer_accepted = TRUE),
  KEY idx_meet_reviewer_time (reviewer_id, meeting_at)
) ENGINE=InnoDB COMMENT='企業與 KOL 面談申請';

-- ---------- E. 家電熱度 ----------
CREATE TABLE product_views (
  view_id     BIGINT   NOT NULL AUTO_INCREMENT,
  product_id  INT      NOT NULL,
  user_id     INT      NULL COMMENT '未登入訪客為 NULL',
  viewed_at   DATETIME NOT NULL,
  PRIMARY KEY (view_id),
  CONSTRAINT fk_pv_product FOREIGN KEY (product_id) REFERENCES products(product_id),
  CONSTRAINT fk_pv_user    FOREIGN KEY (user_id)    REFERENCES users(user_id),
  KEY idx_pv_product_time (product_id, viewed_at)
) ENGINE=InnoDB COMMENT='產品頁瀏覽紀錄';

-- ---------- F. 銷售獎金預測 ----------
-- 區間（以目標營收 T 為準）：A < 0.6T；C 0.95T 至 1.3T；D ≥ 1.3T。
-- B 為精準預測：在 0.6T 至 1.3T 內填一個數字，實際營收在 ±1% 內獲勝，獎勵為 3 倍。
-- 免費參加，一個帳號每檔活動限一筆。
CREATE TABLE sales_contests (
  contest_id      INT           NOT NULL AUTO_INCREMENT,
  product_id      INT           NOT NULL,
  starts_on       DATE          NOT NULL,
  ends_on         DATE          NOT NULL,
  target_revenue  DECIMAL(12,0) NOT NULL,
  actual_revenue  DECIMAL(12,0) NULL COMMENT '活動結束後填入',
  status          ENUM('open','closed','settled') NOT NULL DEFAULT 'open',
  PRIMARY KEY (contest_id),
  CONSTRAINT fk_contest_product FOREIGN KEY (product_id) REFERENCES products(product_id),
  CONSTRAINT ck_contest_period  CHECK (ends_on > starts_on)
) ENGINE=InnoDB COMMENT='新產品銷售預測活動';

CREATE TABLE contest_entries (
  entry_id      INT           NOT NULL AUTO_INCREMENT,
  contest_id    INT           NOT NULL,
  user_id       INT           NOT NULL,
  zone          ENUM('A','B','C','D') NOT NULL,
  b_guess       DECIMAL(12,0) NULL COMMENT 'B 區間必填的精準數字',
  share_code    CHAR(8)       NOT NULL COMMENT '專屬分享連結代碼',
  created_at    DATETIME      NOT NULL,
  PRIMARY KEY (entry_id),
  UNIQUE KEY uk_entry_user (contest_id, user_id),
  UNIQUE KEY uk_entry_code (share_code),
  CONSTRAINT fk_entry_contest FOREIGN KEY (contest_id) REFERENCES sales_contests(contest_id),
  CONSTRAINT fk_entry_user    FOREIGN KEY (user_id)    REFERENCES users(user_id),
  CONSTRAINT ck_entry_bguess  CHECK ((zone = 'B') = (b_guess IS NOT NULL))
) ENGINE=InnoDB COMMENT='預測報名，下好離手後不可修改';

-- 透過分享連結成交的訂單；獎金以產生欄位計算，退貨自動歸零
CREATE TABLE referral_orders (
  order_id       BIGINT        NOT NULL AUTO_INCREMENT,
  entry_id       INT           NOT NULL,
  buyer_user_id  INT           NULL,
  amount         DECIMAL(10,0) NOT NULL,
  paid_at        DATETIME      NOT NULL,
  status         ENUM('paid','refunded') NOT NULL DEFAULT 'paid',
  sharer_bonus   DECIMAL(10,2) AS (IF(status = 'paid', amount * 0.01, 0)) STORED,
  buyer_credit   DECIMAL(10,2) AS (IF(status = 'paid', amount * 0.01, 0)) STORED,
  PRIMARY KEY (order_id),
  CONSTRAINT fk_order_entry FOREIGN KEY (entry_id)      REFERENCES contest_entries(entry_id),
  CONSTRAINT fk_order_buyer FOREIGN KEY (buyer_user_id) REFERENCES users(user_id)
) ENGINE=InnoDB COMMENT='分享連結訂單';

-- ================= 範例資料 =================
INSERT INTO users (user_id, email, password_hash, role, reviewer_id) VALUES
  (4,  'lin.staff@example.com',  '$2b$12$ZyfqGwPxpPMa4UdbnfsIeeKLaYnKRbN1Ght3ooMGb1G6cLqhG7LXS', 'admin',    NULL),
  (5,  'chen.staff@example.com', '$2b$12$ZyfqGwPxpPMa4UdbnfsIeeKLaYnKRbN1Ght3ooMGb1G6cLqhG7LXS', 'admin',    NULL),
  (6,  'pr@jingchuan.example',   '$2b$12$ZyfqGwPxpPMa4UdbnfsIeeKLaYnKRbN1Ght3ooMGb1G6cLqhG7LXS', 'company',  NULL),
  (7,  'pr@homeclean.example',   '$2b$12$ZyfqGwPxpPMa4UdbnfsIeeKLaYnKRbN1Ght3ooMGb1G6cLqhG7LXS', 'company',  NULL),
  (8,  'member.paid@example.com','$2b$12$ZyfqGwPxpPMa4UdbnfsIeeKLaYnKRbN1Ght3ooMGb1G6cLqhG7LXS', 'member',   NULL),
  (9,  'guest@example.com',      '$2b$12$ZyfqGwPxpPMa4UdbnfsIeeKLaYnKRbN1Ght3ooMGb1G6cLqhG7LXS', 'member',   NULL),
  (10, 'ken@example.com',        '$2b$12$ZyfqGwPxpPMa4UdbnfsIeeKLaYnKRbN1Ght3ooMGb1G6cLqhG7LXS', 'reviewer', 4),
  (11, 'ivy@example.com',        '$2b$12$ZyfqGwPxpPMa4UdbnfsIeeKLaYnKRbN1Ght3ooMGb1G6cLqhG7LXS', 'reviewer', 5),
  (12, 'sam@example.com',        '$2b$12$ZyfqGwPxpPMa4UdbnfsIeeKLaYnKRbN1Ght3ooMGb1G6cLqhG7LXS', 'reviewer', 6),
  (13, 'laowang@example.com',    '$2b$12$ZyfqGwPxpPMa4UdbnfsIeeKLaYnKRbN1Ght3ooMGb1G6cLqhG7LXS', 'reviewer', 3),
  (14, 'sup.xiao@example.com',   '$2b$12$ZyfqGwPxpPMa4UdbnfsIeeKLaYnKRbN1Ght3ooMGb1G6cLqhG7LXS', 'admin',    NULL),
  (15, 'sup.atu@example.com',    '$2b$12$ZyfqGwPxpPMa4UdbnfsIeeKLaYnKRbN1Ght3ooMGb1G6cLqhG7LXS', 'admin',    NULL),
  (16, 'staff.sleep@example.com','$2b$12$ZyfqGwPxpPMa4UdbnfsIeeKLaYnKRbN1Ght3ooMGb1G6cLqhG7LXS', 'admin',    NULL),
  (17, 'staff.cat@example.com',  '$2b$12$ZyfqGwPxpPMa4UdbnfsIeeKLaYnKRbN1Ght3ooMGb1G6cLqhG7LXS', 'admin',    NULL),
  (18, 'staff.feed@example.com', '$2b$12$ZyfqGwPxpPMa4UdbnfsIeeKLaYnKRbN1Ght3ooMGb1G6cLqhG7LXS', 'admin',    NULL);

INSERT INTO account_profiles (user_id, real_name, display_name, is_anonymous, phone, address, favorite_brands, brand_resources, membership, notes) VALUES
  (1,  '張哲宇', '阿哲',     FALSE, '0912-000-001', '台北市大安區', '淨川科技', NULL, 'free', NULL),
  (2,  '林美君', '小美',     FALSE, '0912-000-002', '新北市板橋區', '家淨電器', '可提供開箱影片', 'paid', NULL),
  (3,  '王志明', '百米七秒雪狐', TRUE, '02-2700-0003', NULL, NULL, NULL, 'free', '核實主管'),
  (4,  '林佳慧', '涂涂',     TRUE, '02-2700-0004', NULL, NULL, NULL, 'free', NULL),
  (5,  '陳俊廷', '珍奶加雞排', TRUE, '02-2700-0005', NULL, NULL, NULL, 'free', NULL),
  (6,  '李經理', '淨川科技公關', FALSE, '02-2300-0006', '台北市內湖區', NULL, '新品試用機 20 台', 'free', NULL),
  (7,  '吳經理', '家淨電器公關', FALSE, '02-2300-0007', '新竹市東區', NULL, '延保方案合作', 'free', NULL),
  (8,  '陳怡君', '怡君',     FALSE, '0912-000-008', '台中市西屯區', '淨川科技,家淨電器', NULL, 'paid', NULL),
  (9,  NULL,     '路人甲',   TRUE,  NULL, NULL, NULL, NULL, 'free', '匿名訪客'),
  (10, '高肯恩', 'Ken',      FALSE, '0912-000-010', '台北市信義區', '家淨電器', '粉絲團 5 萬人', 'paid', NULL),
  (11, '黃以薇', 'Ivy',      FALSE, '0912-000-011', '高雄市左營區', NULL, NULL, 'free', NULL),
  (12, '孫維德', 'Sam',      FALSE, '0912-000-012', '桃園市中壢區', NULL, NULL, 'paid', NULL),
  (13, '王大同', '老王',     TRUE,  '0912-000-013', NULL, NULL, NULL, 'free', NULL),
  (14, '周曉汐', '地球上最後一隻小汐', TRUE, '02-2700-0014', NULL, NULL, NULL, 'free', '核實主管'),
  (15, '杜柏謙', '阿土柏謙牽手', TRUE, '02-2700-0015', NULL, NULL, NULL, 'free', '核實主管'),
  (16, '許文彥', '不要熬夜了傷身體', TRUE, '02-2700-0016', NULL, NULL, NULL, 'free', NULL),
  (17, '蔡晨希', '晨貓子', TRUE, '02-2700-0017', NULL, NULL, NULL, 'free', NULL),
  (18, '郭予晴', '灑貓糧', TRUE, '02-2700-0018', NULL, NULL, NULL, 'free', NULL);

INSERT INTO admins (user_id, admin_name, level) VALUES
  (3,  '百米七秒雪狐',       'supervisor'),
  (14, '地球上最後一隻小汐', 'supervisor'),
  (15, '阿土柏謙牽手',       'supervisor'),
  (4,  '涂涂',               'staff'),
  (5,  '珍奶加雞排',         'staff'),
  (16, '不要熬夜了傷身體',   'staff'),
  (17, '晨貓子',             'staff'),
  (18, '灑貓糧',             'staff');

INSERT INTO permissions (perm_code, description) VALUES
  ('view_scores',       '查看 KOL 排行'),
  ('view_kol_detail',   '查看 KOL 預測明細'),
  ('view_latest',       '查看最新評論'),
  ('verify_review',     '核實評論'),
  ('assign_review',     '分派核實工作'),
  ('confirm_review',    '主管確認核實'),
  ('view_traffic',      '查看企業參訪排行'),
  ('send_message',      '發送站內信'),
  ('request_meeting',   '申請面談'),
  ('join_contest',      '參加銷售獎金預測'),
  ('manage_accounts',   '管理帳號');

INSERT INTO role_permissions (role_key, perm_code) VALUES
  ('admin_supervisor','view_scores'),('admin_supervisor','view_kol_detail'),('admin_supervisor','view_latest'),
  ('admin_supervisor','verify_review'),('admin_supervisor','assign_review'),('admin_supervisor','confirm_review'),
  ('admin_supervisor','view_traffic'),('admin_supervisor','manage_accounts'),
  ('admin_staff','view_scores'),('admin_staff','view_kol_detail'),('admin_staff','view_latest'),('admin_staff','verify_review'),
  ('company','view_scores'),('company','view_latest'),('company','view_traffic'),('company','send_message'),('company','request_meeting'),
  ('kol','view_scores'),('kol','view_kol_detail'),('kol','view_latest'),('kol','send_message'),('kol','join_contest'),
  ('user','view_scores'),('user','view_kol_detail'),('user','view_latest'),('user','join_contest'),
  ('unpaid','view_scores'),('unpaid','join_contest');

INSERT INTO login_attempts (user_id, email, success, ip_address, attempted_at) VALUES
  (3, 'admin@example.com', TRUE, '203.0.113.5', '2025-11-28 08:55:00'),
  (6, 'pr@jingchuan.example', TRUE, '198.51.100.6', '2025-11-28 10:00:00'),
  (8, 'member.paid@example.com', TRUE, '198.51.100.8', '2025-11-29 20:10:00');

INSERT INTO user_sessions (user_id, started_at, ended_at) VALUES
  (1,'2025-12-01 09:00:00','2025-12-01 09:25:00'),(2,'2025-12-01 09:06:00','2025-12-01 09:48:00'),
  (2,'2025-11-30 21:00:00','2025-11-30 21:30:00'),(3,'2025-11-28 08:55:00','2025-11-28 12:10:00'),
  (6,'2025-11-28 10:00:00','2025-11-28 10:40:00'),(8,'2025-11-29 20:10:00','2025-11-29 20:22:00');

UPDATE companies SET general_discount_pct = 5,  discount_a_pct = 15, discount_b_pct = 10, discount_c_pct = 5, bonus_points = 1200 WHERE company_id = 1;
UPDATE companies SET general_discount_pct = 5,  discount_a_pct = 12, discount_b_pct = 8,  discount_c_pct = 4, bonus_points = 800  WHERE company_id = 2;
UPDATE companies SET general_discount_pct = 3,  discount_a_pct = 10, discount_b_pct = 6,  discount_c_pct = 3, bonus_points = 300  WHERE company_id IN (3,4,5);

INSERT INTO company_accounts (user_id, company_id) VALUES (6, 1), (7, 2);

UPDATE reviews
SET posted_at = TIMESTAMP(review_date, SEC_TO_TIME(8*3600 + (review_id * 2797) % 50400)),
    complaint_photo = (review_id % 3 <> 0);

INSERT INTO review_verifications (review_id, status, assigned_by, assignee, assigned_at, opened_by, opened_at, completed_by, completed_at, confirmed_by, confirmed_at) VALUES
  (1,  'confirmed',   3, 4, '2025-02-21 09:00:00', 4, '2025-02-21 10:12:00', 4, '2025-02-21 11:30:00', 3, '2025-02-21 16:00:00'),
  (2,  'completed',   3, 5, '2025-04-11 09:00:00', 5, '2025-04-11 09:40:00', 5, '2025-04-11 10:05:00', NULL, NULL),
  (4,  'in_progress', 3, 4, '2025-07-02 09:00:00', 4, '2025-07-02 13:20:00', NULL, NULL, NULL, NULL),
  (15, 'assigned',    14, 16, '2025-08-21 09:00:00', NULL, NULL, NULL, NULL, NULL, NULL),
  (14, 'in_progress', 15, 17, '2025-06-16 09:00:00', 17, '2025-06-16 10:30:00', NULL, NULL, NULL, NULL),
  (18, 'unassigned',  NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);

INSERT INTO verification_events (review_id, admin_id, action, result, acted_at, note) VALUES
  (1, 3, 'assign',           NULL,   '2025-02-21 09:00:00', '分派給涂涂'),
  (1, 4, 'open',             NULL,   '2025-02-21 10:12:00', NULL),
  (1, 4, 'check_purchase',   'pass', '2025-02-21 10:20:00', '發票號碼相符'),
  (1, 4, 'check_photo',      'pass', '2025-02-21 10:45:00', '機身背面發燙照片'),
  (1, 4, 'check_complaints', 'pass', '2025-02-21 11:20:00', '同型號電池客訴 7 件'),
  (1, 4, 'complete',         NULL,   '2025-02-21 11:30:00', NULL),
  (1, 3, 'confirm',          NULL,   '2025-02-21 16:00:00', NULL),
  (2, 3, 'assign',           NULL,   '2025-04-11 09:00:00', '分派給珍奶加雞排'),
  (2, 5, 'open',             NULL,   '2025-04-11 09:40:00', NULL),
  (2, 5, 'check_purchase',   'pass', '2025-04-11 09:45:00', NULL),
  (2, 5, 'check_photo',      'pass', '2025-04-11 09:55:00', NULL),
  (2, 5, 'check_complaints', 'pass', '2025-04-11 10:00:00', NULL),
  (2, 5, 'complete',         NULL,   '2025-04-11 10:05:00', NULL),
  (4, 3, 'assign',           NULL,   '2025-07-02 09:00:00', '分派給涂涂'),
  (4, 4, 'open',             NULL,   '2025-07-02 13:20:00', NULL),
  (4, 4, 'check_purchase',   'pass', '2025-07-02 13:25:00', NULL),
  (15, 14, 'assign',         NULL,   '2025-08-21 09:00:00', '分派給不要熬夜了傷身體'),
  (14, 15, 'assign',         NULL,   '2025-06-16 09:00:00', '分派給晨貓子'),
  (14, 17, 'open',           NULL,   '2025-06-16 10:30:00', NULL);

INSERT INTO messages (sender_user_id, receiver_user_id, subject, body, sent_at, read_at) VALUES
  (6, 2, '新品試用邀請', '您好，淨川科技 CleanBot X3 預計 1 月上市，想邀請您參與試用並提供意見。', '2025-11-26 10:15:00', '2025-11-26 20:00:00'),
  (7, 2, '感測器問題回饋', '感謝您先前對 HomeVac S7 感測器的評論，研發團隊想進一步了解使用情境。', '2025-11-27 14:30:00', NULL),
  (6, 2, '面談時間確認', '12 月 9 日下午兩點線上會議是否方便？', '2025-11-29 09:05:00', NULL),
  (6, 1, '新品試用邀請', '想邀請您參與 CleanBot X3 試用。', '2025-11-26 10:20:00', NULL);

INSERT INTO meeting_requests (company_id, reviewer_id, requested_by, meeting_at, mode, topic, status, disclaimer_accepted, created_at) VALUES
  (1, 2, 6, '2025-12-03 10:00:00', 'online', 'CleanBot X3 試用說明',     'accepted',  TRUE, '2025-11-25 10:00:00'),
  (2, 2, 7, '2025-12-05 14:00:00', 'onsite', 'HomeVac S7 感測器訪談',     'accepted',  TRUE, '2025-11-27 15:00:00'),
  (1, 2, 6, '2025-12-09 14:00:00', 'online', '試用心得初步回饋',          'requested', TRUE, '2025-11-29 09:05:00'),
  (3, 2, 6, '2025-12-12 11:00:00', 'online', '通路聯名開箱企劃',          'requested', TRUE, '2025-11-30 11:00:00'),
  (4, 2, 6, '2025-12-16 15:30:00', 'online', '延保方案意見調查',          'accepted',  TRUE, '2025-11-30 16:00:00'),
  (2, 2, 7, '2025-12-19 10:30:00', 'onsite', 'S8 原型機體驗',             'requested', TRUE, '2025-12-01 09:00:00'),
  (5, 2, 6, '2025-12-23 16:00:00', 'online', '年度回顧直播',              'requested', TRUE, '2025-12-01 10:00:00'),
  (1, 1, 6, '2025-12-10 10:00:00', 'online', 'CleanBot X3 試用說明',     'requested', TRUE, '2025-11-26 10:30:00');

INSERT INTO products (product_id, product_name, brand, category, launch_date) VALUES
  (5,  'AirPure A3',    '淨川科技', '空氣清淨機', '2025-05-01'),
  (6,  'AirPure A5',    '淨川科技', '空氣清淨機', '2025-09-15'),
  (7,  'DryMax D20',    '家淨電器', '除濕機',     '2025-03-20'),
  (8,  'DryMax D30',    '家淨電器', '除濕機',     '2025-08-01'),
  (9,  'WashPro W9',    '好物家電', '洗碗機',     '2025-04-10'),
  (10, 'CoolBreeze F1', '好物家電', '循環扇',     '2025-06-01'),
  (11, 'SteamChef S2',  '家淨電器', '蒸烤爐',     '2025-07-15'),
  (12, 'CleanBot X3',   '淨川科技', '掃地機器人', '2025-11-20'),
  (13, 'AirPure A7',    '淨川科技', '空氣清淨機', '2025-10-05'),
  (14, 'DryMax D40',    '家淨電器', '除濕機',     '2025-10-12'),
  (15, 'WashPro W11',   '好物家電', '洗碗機',     '2025-10-20'),
  (16, 'HomeVac S9',    '家淨電器', '掃地機器人', '2025-10-28'),
  (17, 'CoolBreeze F3', '好物家電', '循環扇',     '2025-11-03'),
  (18, 'SteamChef S4',  '家淨電器', '蒸烤爐',     '2025-11-08'),
  (19, 'HeatWave H2',   '好物家電', '電暖器',     '2025-11-12'),
  (20, 'BrewMate C1',   '淨川科技', '咖啡機',     '2025-11-15'),
  (21, 'FryLite A6',    '家淨電器', '氣炸鍋',     '2025-11-25'),
  (22, 'IronSwift V2',  '好物家電', '掛燙機',     '2025-11-28');

INSERT INTO sales_contests (contest_id, product_id, starts_on, ends_on, target_revenue, status) VALUES
  (1, 12, '2025-11-20', '2026-02-19', 30000000, 'open');

INSERT INTO contest_entries (contest_id, user_id, zone, b_guess, share_code, created_at) VALUES
  (1, 1, 'C', NULL,     'X3AZ7K2Q', '2025-11-21 09:00:00'),
  (1, 2, 'B', 25000000, 'X3MEI9P4', '2025-11-21 12:30:00'),
  (1, 8, 'A', NULL,     'X3YJ5T8W', '2025-11-22 20:00:00'),
  (1, 10,'D', NULL,     'X3KEN2R6', '2025-11-23 18:45:00');

INSERT INTO referral_orders (entry_id, buyer_user_id, amount, paid_at, status) VALUES
  (2, 9,    19900, '2025-11-25 21:10:00', 'paid'),
  (2, NULL, 19900, '2025-11-27 13:00:00', 'refunded'),
  (4, NULL, 19900, '2025-11-28 10:20:00', 'paid'),
  (4, NULL, 19900, '2025-11-29 11:00:00', 'paid');

-- 2025 年 11 月產品頁瀏覽
INSERT INTO product_views (product_id, user_id, viewed_at) VALUES
  (1, NULL, '2025-11-01 08:13:00'),
  (1, NULL, '2025-11-01 09:29:00'),
  (5, 9, '2025-11-01 09:33:00'),
  (12, NULL, '2025-11-01 14:52:00'),
  (4, 1, '2025-11-01 17:38:00'),
  (12, 8, '2025-11-01 21:04:00'),
  (10, 2, '2025-11-02 09:00:00'),
  (10, 1, '2025-11-02 11:14:00'),
  (9, NULL, '2025-11-02 11:59:00'),
  (12, 1, '2025-11-02 12:36:00'),
  (4, 2, '2025-11-02 13:14:00'),
  (11, 1, '2025-11-02 13:36:00'),
  (7, 1, '2025-11-02 15:17:00'),
  (2, NULL, '2025-11-02 16:15:00'),
  (4, 1, '2025-11-02 16:36:00'),
  (12, 8, '2025-11-03 08:40:00'),
  (5, 1, '2025-11-03 09:28:00'),
  (10, 8, '2025-11-03 10:27:00'),
  (3, NULL, '2025-11-03 10:28:00'),
  (7, 2, '2025-11-03 16:24:00'),
  (3, NULL, '2025-11-03 16:26:00'),
  (10, NULL, '2025-11-03 17:13:00'),
  (12, 1, '2025-11-03 18:05:00'),
  (12, 2, '2025-11-03 22:13:00'),
  (7, 2, '2025-11-04 09:08:00'),
  (8, 1, '2025-11-04 15:16:00'),
  (7, 8, '2025-11-04 18:32:00'),
  (4, 2, '2025-11-04 23:49:00'),
  (6, 8, '2025-11-05 08:02:00'),
  (3, 1, '2025-11-05 10:23:00'),
  (9, 1, '2025-11-05 11:23:00'),
  (12, 2, '2025-11-05 11:47:00'),
  (12, 2, '2025-11-05 13:58:00'),
  (7, 2, '2025-11-05 14:25:00'),
  (6, NULL, '2025-11-05 15:00:00'),
  (7, NULL, '2025-11-05 15:08:00'),
  (10, 2, '2025-11-05 15:30:00'),
  (1, NULL, '2025-11-05 15:45:00'),
  (2, 2, '2025-11-05 17:58:00'),
  (6, 9, '2025-11-05 18:27:00'),
  (7, 9, '2025-11-05 18:56:00'),
  (2, 1, '2025-11-05 20:11:00'),
  (10, 9, '2025-11-05 21:29:00'),
  (2, 9, '2025-11-05 23:53:00'),
  (2, 1, '2025-11-06 10:08:00'),
  (7, NULL, '2025-11-06 11:13:00'),
  (1, 9, '2025-11-06 14:28:00'),
  (2, NULL, '2025-11-06 14:43:00'),
  (7, NULL, '2025-11-06 21:29:00'),
  (1, 9, '2025-11-07 08:17:00'),
  (4, 8, '2025-11-07 12:08:00'),
  (1, 1, '2025-11-07 12:26:00'),
  (12, NULL, '2025-11-07 13:22:00'),
  (4, 2, '2025-11-07 14:52:00'),
  (7, NULL, '2025-11-07 14:56:00'),
  (2, NULL, '2025-11-07 15:00:00'),
  (1, NULL, '2025-11-07 15:38:00'),
  (7, 1, '2025-11-07 18:51:00'),
  (5, 9, '2025-11-07 21:34:00'),
  (2, NULL, '2025-11-07 22:16:00'),
  (3, 9, '2025-11-08 09:02:00'),
  (12, NULL, '2025-11-08 13:40:00'),
  (10, NULL, '2025-11-08 19:42:00'),
  (11, 8, '2025-11-08 20:59:00'),
  (6, 8, '2025-11-08 23:06:00'),
  (12, 8, '2025-11-09 09:30:00'),
  (10, 1, '2025-11-09 10:48:00'),
  (7, 8, '2025-11-09 11:47:00'),
  (12, 8, '2025-11-09 11:56:00'),
  (4, NULL, '2025-11-09 13:07:00'),
  (4, 9, '2025-11-09 13:45:00'),
  (6, 9, '2025-11-09 15:30:00'),
  (8, NULL, '2025-11-09 16:17:00'),
  (1, 2, '2025-11-09 18:05:00'),
  (10, 8, '2025-11-09 21:01:00'),
  (10, 1, '2025-11-09 21:23:00'),
  (1, 2, '2025-11-09 21:35:00'),
  (1, 1, '2025-11-10 08:13:00'),
  (4, 8, '2025-11-10 08:41:00'),
  (1, 9, '2025-11-10 12:05:00'),
  (7, 2, '2025-11-10 18:13:00'),
  (6, 2, '2025-11-10 18:46:00'),
  (3, NULL, '2025-11-10 19:33:00'),
  (7, 8, '2025-11-10 23:06:00'),
  (8, 1, '2025-11-10 23:41:00'),
  (1, 8, '2025-11-11 08:26:00'),
  (5, 1, '2025-11-11 12:30:00'),
  (10, 1, '2025-11-11 17:35:00'),
  (7, NULL, '2025-11-11 18:57:00'),
  (10, 2, '2025-11-11 19:58:00'),
  (7, NULL, '2025-11-11 20:29:00'),
  (10, NULL, '2025-11-11 22:36:00'),
  (12, 2, '2025-11-12 08:51:00'),
  (4, 9, '2025-11-12 09:45:00'),
  (4, 1, '2025-11-12 09:57:00'),
  (4, 8, '2025-11-12 10:43:00'),
  (10, 2, '2025-11-12 11:29:00'),
  (10, NULL, '2025-11-12 12:41:00'),
  (10, 9, '2025-11-12 14:21:00'),
  (4, NULL, '2025-11-12 17:09:00'),
  (2, 1, '2025-11-12 19:39:00'),
  (11, 1, '2025-11-12 20:34:00'),
  (12, NULL, '2025-11-13 09:13:00'),
  (8, 9, '2025-11-13 09:48:00'),
  (8, 2, '2025-11-13 09:57:00'),
  (2, 8, '2025-11-13 10:04:00'),
  (2, NULL, '2025-11-13 11:02:00'),
  (1, 2, '2025-11-13 11:25:00'),
  (8, 2, '2025-11-13 13:34:00'),
  (5, 2, '2025-11-13 14:19:00'),
  (4, NULL, '2025-11-13 15:37:00'),
  (5, NULL, '2025-11-13 18:29:00'),
  (12, 9, '2025-11-13 19:21:00'),
  (4, 2, '2025-11-13 20:37:00'),
  (12, NULL, '2025-11-13 21:33:00'),
  (4, NULL, '2025-11-13 22:12:00'),
  (8, NULL, '2025-11-13 23:10:00'),
  (8, NULL, '2025-11-13 23:41:00'),
  (6, NULL, '2025-11-14 08:59:00'),
  (2, NULL, '2025-11-14 09:06:00'),
  (5, NULL, '2025-11-14 09:11:00'),
  (4, 2, '2025-11-14 14:56:00'),
  (12, NULL, '2025-11-14 14:58:00'),
  (12, 2, '2025-11-14 15:45:00'),
  (8, 9, '2025-11-14 17:33:00'),
  (7, NULL, '2025-11-14 21:34:00'),
  (12, NULL, '2025-11-14 21:58:00'),
  (9, 1, '2025-11-14 22:07:00'),
  (9, NULL, '2025-11-14 23:16:00'),
  (7, 2, '2025-11-15 10:48:00'),
  (4, NULL, '2025-11-15 11:40:00'),
  (1, 9, '2025-11-15 13:39:00'),
  (5, 9, '2025-11-15 14:40:00'),
  (12, 8, '2025-11-15 15:45:00'),
  (10, 2, '2025-11-15 17:52:00'),
  (5, NULL, '2025-11-15 17:53:00'),
  (6, 1, '2025-11-15 21:58:00'),
  (5, 8, '2025-11-16 08:13:00'),
  (4, NULL, '2025-11-16 08:14:00'),
  (12, 1, '2025-11-16 09:20:00'),
  (2, NULL, '2025-11-16 10:17:00'),
  (7, NULL, '2025-11-16 11:01:00'),
  (10, 8, '2025-11-16 12:53:00'),
  (1, 1, '2025-11-16 13:06:00'),
  (4, 9, '2025-11-16 15:20:00'),
  (12, 2, '2025-11-16 15:28:00'),
  (4, 9, '2025-11-16 16:59:00'),
  (10, 8, '2025-11-16 18:18:00'),
  (12, NULL, '2025-11-16 18:48:00'),
  (12, 8, '2025-11-16 20:58:00'),
  (5, NULL, '2025-11-17 08:38:00'),
  (10, 2, '2025-11-17 12:18:00'),
  (4, 2, '2025-11-17 13:25:00'),
  (10, NULL, '2025-11-17 14:56:00'),
  (1, NULL, '2025-11-17 17:01:00'),
  (10, NULL, '2025-11-17 17:50:00'),
  (6, 9, '2025-11-17 18:06:00'),
  (7, 9, '2025-11-17 19:27:00'),
  (5, NULL, '2025-11-17 22:56:00'),
  (4, 2, '2025-11-17 23:43:00'),
  (12, 9, '2025-11-18 08:33:00'),
  (8, 9, '2025-11-18 09:27:00'),
  (12, 9, '2025-11-18 10:45:00'),
  (5, 9, '2025-11-18 11:31:00'),
  (5, 2, '2025-11-18 13:33:00'),
  (5, NULL, '2025-11-18 16:36:00'),
  (8, 8, '2025-11-18 17:42:00'),
  (12, 1, '2025-11-18 17:50:00'),
  (5, 8, '2025-11-18 18:16:00'),
  (8, 8, '2025-11-18 21:33:00'),
  (12, NULL, '2025-11-18 21:33:00'),
  (5, 8, '2025-11-18 21:49:00'),
  (8, 9, '2025-11-19 08:07:00'),
  (4, 9, '2025-11-19 08:39:00'),
  (5, 9, '2025-11-19 10:48:00'),
  (1, NULL, '2025-11-19 11:25:00'),
  (1, 9, '2025-11-19 14:33:00'),
  (1, NULL, '2025-11-19 14:49:00'),
  (12, NULL, '2025-11-19 15:38:00'),
  (12, 2, '2025-11-19 17:01:00'),
  (7, NULL, '2025-11-19 19:58:00'),
  (10, 1, '2025-11-19 23:52:00'),
  (4, NULL, '2025-11-20 10:05:00'),
  (3, NULL, '2025-11-20 10:30:00'),
  (10, 2, '2025-11-20 10:44:00'),
  (9, NULL, '2025-11-20 11:03:00'),
  (7, NULL, '2025-11-20 13:06:00'),
  (12, 9, '2025-11-20 13:26:00'),
  (6, 1, '2025-11-20 13:34:00'),
  (4, 2, '2025-11-20 14:33:00'),
  (10, 8, '2025-11-20 14:40:00'),
  (12, 2, '2025-11-20 16:33:00'),
  (6, 1, '2025-11-20 16:45:00'),
  (8, 9, '2025-11-20 17:23:00'),
  (7, NULL, '2025-11-20 19:00:00'),
  (10, 1, '2025-11-20 19:17:00'),
  (4, NULL, '2025-11-21 11:16:00'),
  (8, NULL, '2025-11-21 13:26:00'),
  (5, 8, '2025-11-21 14:06:00'),
  (1, NULL, '2025-11-21 17:31:00'),
  (4, 1, '2025-11-21 19:04:00'),
  (10, NULL, '2025-11-21 19:30:00'),
  (7, 2, '2025-11-21 19:57:00'),
  (8, NULL, '2025-11-21 20:00:00'),
  (6, 9, '2025-11-21 21:52:00'),
  (7, 2, '2025-11-22 08:06:00'),
  (8, 1, '2025-11-22 09:24:00'),
  (1, NULL, '2025-11-22 10:29:00'),
  (12, 8, '2025-11-22 10:30:00'),
  (12, 8, '2025-11-22 12:31:00'),
  (12, 9, '2025-11-22 13:20:00'),
  (12, NULL, '2025-11-22 15:57:00'),
  (4, 9, '2025-11-22 16:12:00'),
  (11, 8, '2025-11-22 20:37:00'),
  (4, 1, '2025-11-22 23:16:00'),
  (12, 8, '2025-11-23 08:51:00'),
  (7, 2, '2025-11-23 09:54:00'),
  (8, NULL, '2025-11-23 11:48:00'),
  (5, NULL, '2025-11-23 13:04:00'),
  (1, NULL, '2025-11-23 16:20:00'),
  (3, 8, '2025-11-23 17:02:00'),
  (7, 1, '2025-11-23 19:49:00'),
  (2, 2, '2025-11-23 20:16:00'),
  (1, 9, '2025-11-23 20:26:00'),
  (6, NULL, '2025-11-23 21:01:00'),
  (12, 9, '2025-11-23 22:05:00'),
  (4, 8, '2025-11-23 22:20:00'),
  (4, 2, '2025-11-23 22:28:00'),
  (12, 8, '2025-11-24 11:19:00'),
  (6, 9, '2025-11-24 11:54:00'),
  (12, 8, '2025-11-24 11:57:00'),
  (3, 2, '2025-11-24 12:37:00'),
  (4, 2, '2025-11-24 12:50:00'),
  (7, NULL, '2025-11-24 13:04:00'),
  (10, 9, '2025-11-24 16:24:00'),
  (8, 2, '2025-11-24 17:01:00'),
  (3, NULL, '2025-11-24 17:20:00'),
  (9, 1, '2025-11-24 18:04:00'),
  (4, 9, '2025-11-24 18:24:00'),
  (7, 8, '2025-11-24 19:25:00'),
  (9, 8, '2025-11-24 20:03:00'),
  (7, 9, '2025-11-25 13:25:00'),
  (7, 2, '2025-11-25 13:52:00'),
  (10, 8, '2025-11-25 15:12:00'),
  (8, NULL, '2025-11-25 15:37:00'),
  (4, NULL, '2025-11-25 16:15:00'),
  (12, 1, '2025-11-25 16:50:00'),
  (12, NULL, '2025-11-25 18:09:00'),
  (4, NULL, '2025-11-25 18:42:00'),
  (2, NULL, '2025-11-25 18:53:00'),
  (4, 8, '2025-11-25 19:34:00'),
  (12, NULL, '2025-11-25 22:01:00'),
  (1, NULL, '2025-11-25 22:20:00'),
  (11, NULL, '2025-11-25 22:56:00'),
  (7, NULL, '2025-11-25 23:09:00'),
  (4, NULL, '2025-11-25 23:34:00'),
  (11, 8, '2025-11-26 08:14:00'),
  (7, 1, '2025-11-26 08:20:00'),
  (4, 9, '2025-11-26 08:55:00'),
  (1, 1, '2025-11-26 09:38:00'),
  (4, NULL, '2025-11-26 09:40:00'),
  (8, 9, '2025-11-26 10:35:00'),
  (10, NULL, '2025-11-26 11:28:00'),
  (11, 9, '2025-11-26 14:47:00'),
  (11, 1, '2025-11-26 17:29:00'),
  (12, NULL, '2025-11-26 20:33:00'),
  (7, NULL, '2025-11-26 20:36:00'),
  (4, NULL, '2025-11-27 09:17:00'),
  (1, NULL, '2025-11-27 10:03:00'),
  (4, 9, '2025-11-27 10:33:00'),
  (12, 9, '2025-11-27 10:56:00'),
  (12, NULL, '2025-11-27 12:05:00'),
  (11, NULL, '2025-11-27 13:11:00'),
  (7, NULL, '2025-11-27 13:18:00'),
  (10, 2, '2025-11-27 13:27:00'),
  (10, 1, '2025-11-27 14:28:00'),
  (7, 2, '2025-11-27 14:51:00'),
  (2, NULL, '2025-11-27 15:46:00'),
  (5, 1, '2025-11-27 16:19:00'),
  (11, 8, '2025-11-27 19:01:00'),
  (4, NULL, '2025-11-27 21:24:00'),
  (2, 9, '2025-11-27 23:18:00'),
  (12, 1, '2025-11-27 23:54:00'),
  (5, 2, '2025-11-28 08:22:00'),
  (9, NULL, '2025-11-28 09:22:00'),
  (5, 2, '2025-11-28 11:13:00'),
  (8, 1, '2025-11-28 11:40:00'),
  (7, NULL, '2025-11-28 12:14:00'),
  (1, 1, '2025-11-28 14:11:00'),
  (6, NULL, '2025-11-28 14:33:00'),
  (1, NULL, '2025-11-28 17:24:00'),
  (1, 9, '2025-11-28 22:28:00'),
  (12, NULL, '2025-11-28 23:57:00'),
  (4, 9, '2025-11-29 10:55:00'),
  (5, 2, '2025-11-29 15:05:00'),
  (11, 2, '2025-11-29 15:05:00'),
  (12, NULL, '2025-11-29 16:25:00'),
  (7, NULL, '2025-11-29 19:40:00'),
  (5, NULL, '2025-11-29 20:05:00'),
  (3, NULL, '2025-11-29 22:21:00'),
  (2, 9, '2025-11-29 23:38:00'),
  (3, NULL, '2025-11-30 08:30:00'),
  (12, 1, '2025-11-30 09:26:00'),
  (1, NULL, '2025-11-30 09:30:00'),
  (12, 8, '2025-11-30 12:40:00'),
  (10, NULL, '2025-11-30 13:35:00'),
  (3, NULL, '2025-11-30 14:47:00'),
  (11, 1, '2025-11-30 16:28:00'),
  (12, NULL, '2025-11-30 17:40:00'),
  (5, 9, '2025-11-30 20:08:00'),
  (9, 2, '2025-11-30 22:09:00');

-- 新上架產品的瀏覽
INSERT INTO product_views (product_id, user_id, viewed_at) VALUES
  (13, NULL, '2025-11-01 08:13:00'),
  (16, NULL, '2025-11-01 12:19:00'),
  (13, NULL, '2025-11-01 14:26:00'),
  (22, 9, '2025-11-01 18:43:00'),
  (16, 8, '2025-11-01 19:25:00'),
  (13, 8, '2025-11-01 19:54:00'),
  (13, 9, '2025-11-01 21:23:00'),
  (16, 9, '2025-11-01 23:34:00'),
  (17, NULL, '2025-11-02 11:42:00'),
  (18, 9, '2025-11-02 12:27:00'),
  (16, 8, '2025-11-02 12:52:00'),
  (21, NULL, '2025-11-02 12:52:00'),
  (19, NULL, '2025-11-02 13:12:00'),
  (20, NULL, '2025-11-02 14:50:00'),
  (21, NULL, '2025-11-02 15:30:00'),
  (20, 9, '2025-11-02 22:49:00'),
  (19, NULL, '2025-11-02 23:56:00'),
  (19, NULL, '2025-11-02 23:57:00'),
  (21, NULL, '2025-11-03 08:01:00'),
  (18, 8, '2025-11-03 09:05:00'),
  (13, 9, '2025-11-03 14:21:00'),
  (17, NULL, '2025-11-03 15:17:00'),
  (13, 8, '2025-11-03 17:22:00'),
  (18, 9, '2025-11-03 18:43:00'),
  (19, NULL, '2025-11-03 19:55:00'),
  (14, NULL, '2025-11-03 20:02:00'),
  (20, NULL, '2025-11-03 21:49:00'),
  (20, 8, '2025-11-03 22:10:00'),
  (20, 9, '2025-11-03 23:03:00'),
  (18, 8, '2025-11-04 08:34:00'),
  (20, 8, '2025-11-04 10:15:00'),
  (21, NULL, '2025-11-04 12:52:00'),
  (22, NULL, '2025-11-04 13:52:00'),
  (13, NULL, '2025-11-04 15:59:00'),
  (19, 8, '2025-11-04 16:52:00'),
  (16, 8, '2025-11-04 17:34:00'),
  (16, NULL, '2025-11-04 18:11:00'),
  (21, 9, '2025-11-04 18:20:00'),
  (13, NULL, '2025-11-04 19:30:00'),
  (14, NULL, '2025-11-04 20:52:00'),
  (21, 8, '2025-11-05 12:53:00'),
  (17, 8, '2025-11-05 13:30:00'),
  (17, 9, '2025-11-05 13:39:00'),
  (20, NULL, '2025-11-05 17:30:00'),
  (18, 8, '2025-11-05 17:58:00'),
  (13, NULL, '2025-11-05 22:08:00'),
  (16, 8, '2025-11-05 23:01:00'),
  (20, 9, '2025-11-06 09:02:00'),
  (15, NULL, '2025-11-06 09:57:00'),
  (14, 8, '2025-11-06 10:31:00'),
  (13, NULL, '2025-11-06 13:18:00'),
  (21, NULL, '2025-11-06 13:46:00'),
  (20, NULL, '2025-11-06 14:02:00'),
  (21, NULL, '2025-11-06 20:06:00'),
  (13, 8, '2025-11-06 20:10:00'),
  (21, 9, '2025-11-06 22:03:00'),
  (20, 8, '2025-11-06 22:23:00'),
  (16, 9, '2025-11-07 09:26:00'),
  (19, NULL, '2025-11-07 12:41:00'),
  (15, NULL, '2025-11-07 13:37:00'),
  (20, NULL, '2025-11-07 13:44:00'),
  (13, 8, '2025-11-07 14:11:00'),
  (20, 9, '2025-11-07 15:05:00'),
  (21, 8, '2025-11-07 18:22:00'),
  (21, NULL, '2025-11-08 21:08:00'),
  (16, NULL, '2025-11-08 23:17:00'),
  (16, 9, '2025-11-08 23:18:00'),
  (16, 8, '2025-11-08 23:50:00'),
  (20, NULL, '2025-11-09 09:31:00'),
  (13, NULL, '2025-11-09 10:21:00'),
  (18, NULL, '2025-11-09 10:35:00'),
  (21, 9, '2025-11-09 11:51:00'),
  (21, NULL, '2025-11-09 13:40:00'),
  (21, NULL, '2025-11-09 14:19:00'),
  (15, 9, '2025-11-09 17:21:00'),
  (18, NULL, '2025-11-09 17:33:00'),
  (16, NULL, '2025-11-09 22:43:00'),
  (21, NULL, '2025-11-10 13:08:00'),
  (14, 8, '2025-11-10 13:51:00'),
  (15, 9, '2025-11-10 16:46:00'),
  (19, 8, '2025-11-10 22:43:00'),
  (14, 8, '2025-11-10 23:25:00'),
  (20, 9, '2025-11-11 12:08:00'),
  (17, 9, '2025-11-11 12:27:00'),
  (14, 9, '2025-11-11 14:08:00'),
  (15, 8, '2025-11-11 16:29:00'),
  (16, NULL, '2025-11-11 17:31:00'),
  (16, NULL, '2025-11-11 20:27:00'),
  (17, NULL, '2025-11-11 21:04:00'),
  (19, 9, '2025-11-11 22:29:00'),
  (16, 8, '2025-11-12 12:02:00'),
  (15, 9, '2025-11-12 13:55:00'),
  (19, 9, '2025-11-12 15:18:00'),
  (15, 8, '2025-11-12 16:53:00'),
  (15, 9, '2025-11-12 18:33:00'),
  (19, NULL, '2025-11-12 19:20:00'),
  (13, 9, '2025-11-12 19:57:00'),
  (16, 9, '2025-11-12 20:42:00'),
  (13, NULL, '2025-11-12 21:10:00'),
  (20, 8, '2025-11-13 08:57:00'),
  (19, NULL, '2025-11-13 10:06:00'),
  (16, NULL, '2025-11-13 11:20:00'),
  (13, NULL, '2025-11-13 11:36:00'),
  (19, 9, '2025-11-13 12:46:00'),
  (21, 8, '2025-11-13 22:13:00'),
  (17, NULL, '2025-11-14 13:04:00'),
  (21, 8, '2025-11-14 16:39:00'),
  (14, NULL, '2025-11-14 19:09:00'),
  (16, NULL, '2025-11-14 21:52:00'),
  (22, 9, '2025-11-15 09:34:00'),
  (16, 8, '2025-11-15 10:19:00'),
  (16, 8, '2025-11-15 12:10:00'),
  (20, NULL, '2025-11-15 12:52:00'),
  (14, NULL, '2025-11-15 13:33:00'),
  (18, 8, '2025-11-15 20:11:00'),
  (14, 8, '2025-11-15 21:09:00'),
  (21, NULL, '2025-11-15 21:50:00'),
  (19, 9, '2025-11-16 12:07:00'),
  (13, 9, '2025-11-16 13:03:00'),
  (14, 8, '2025-11-16 13:46:00'),
  (20, NULL, '2025-11-16 15:44:00'),
  (16, 8, '2025-11-16 16:26:00'),
  (19, 9, '2025-11-16 17:56:00'),
  (13, 8, '2025-11-16 18:11:00'),
  (21, 8, '2025-11-16 18:18:00'),
  (14, 9, '2025-11-16 18:30:00'),
  (18, 9, '2025-11-16 19:41:00'),
  (21, NULL, '2025-11-16 20:02:00'),
  (20, 8, '2025-11-16 21:36:00'),
  (22, 8, '2025-11-16 23:55:00'),
  (20, 9, '2025-11-17 12:46:00'),
  (15, NULL, '2025-11-17 13:12:00'),
  (14, 8, '2025-11-17 19:04:00'),
  (18, NULL, '2025-11-17 22:15:00'),
  (22, 9, '2025-11-17 23:34:00'),
  (21, 9, '2025-11-18 12:20:00'),
  (16, 8, '2025-11-18 18:39:00'),
  (21, NULL, '2025-11-18 23:31:00'),
  (13, 9, '2025-11-19 08:28:00'),
  (15, NULL, '2025-11-19 08:30:00'),
  (18, NULL, '2025-11-19 11:47:00'),
  (16, NULL, '2025-11-19 14:15:00'),
  (19, NULL, '2025-11-19 14:47:00'),
  (16, 8, '2025-11-19 17:22:00'),
  (16, 9, '2025-11-19 23:12:00'),
  (20, NULL, '2025-11-20 08:28:00'),
  (16, NULL, '2025-11-20 10:22:00'),
  (20, NULL, '2025-11-20 10:54:00'),
  (15, 9, '2025-11-20 13:14:00'),
  (16, NULL, '2025-11-20 16:47:00'),
  (22, NULL, '2025-11-20 17:32:00'),
  (21, NULL, '2025-11-20 23:25:00'),
  (16, 9, '2025-11-20 23:33:00'),
  (15, NULL, '2025-11-21 09:30:00'),
  (20, NULL, '2025-11-21 09:31:00'),
  (20, 8, '2025-11-21 09:56:00'),
  (13, NULL, '2025-11-21 09:57:00'),
  (20, 8, '2025-11-21 12:36:00'),
  (14, NULL, '2025-11-21 12:46:00'),
  (19, 8, '2025-11-21 17:51:00'),
  (15, 8, '2025-11-21 19:47:00'),
  (14, NULL, '2025-11-21 21:06:00'),
  (14, NULL, '2025-11-21 23:55:00'),
  (16, 8, '2025-11-21 23:58:00'),
  (21, 9, '2025-11-22 09:13:00'),
  (20, NULL, '2025-11-22 10:39:00'),
  (16, 9, '2025-11-22 14:57:00'),
  (19, 9, '2025-11-22 19:00:00'),
  (16, NULL, '2025-11-22 22:15:00'),
  (19, NULL, '2025-11-23 08:36:00'),
  (18, NULL, '2025-11-23 08:41:00'),
  (19, NULL, '2025-11-23 08:43:00'),
  (14, 8, '2025-11-23 09:48:00'),
  (17, NULL, '2025-11-23 12:18:00'),
  (13, NULL, '2025-11-23 13:39:00'),
  (16, NULL, '2025-11-23 19:02:00'),
  (16, 9, '2025-11-23 20:24:00'),
  (16, NULL, '2025-11-23 21:37:00'),
  (17, 9, '2025-11-23 23:03:00'),
  (16, 8, '2025-11-24 08:29:00'),
  (21, NULL, '2025-11-24 09:44:00'),
  (18, 9, '2025-11-24 10:17:00'),
  (18, NULL, '2025-11-24 11:05:00'),
  (19, NULL, '2025-11-24 13:02:00'),
  (20, 9, '2025-11-24 16:00:00'),
  (16, NULL, '2025-11-24 17:18:00'),
  (13, 8, '2025-11-24 19:50:00'),
  (14, NULL, '2025-11-24 19:52:00'),
  (15, NULL, '2025-11-24 21:10:00'),
  (21, 8, '2025-11-25 15:23:00'),
  (20, NULL, '2025-11-25 16:52:00'),
  (19, NULL, '2025-11-25 17:43:00'),
  (16, 9, '2025-11-25 21:38:00'),
  (13, 8, '2025-11-25 22:06:00'),
  (20, 9, '2025-11-26 09:03:00'),
  (17, NULL, '2025-11-26 10:42:00'),
  (20, 8, '2025-11-26 11:05:00'),
  (22, NULL, '2025-11-26 14:24:00'),
  (21, 8, '2025-11-26 15:52:00'),
  (18, NULL, '2025-11-26 15:55:00'),
  (22, NULL, '2025-11-26 21:23:00'),
  (20, NULL, '2025-11-26 21:36:00'),
  (13, 8, '2025-11-27 08:38:00'),
  (17, NULL, '2025-11-27 11:14:00'),
  (18, 9, '2025-11-27 14:08:00'),
  (15, 8, '2025-11-27 19:22:00'),
  (20, 8, '2025-11-27 21:28:00'),
  (13, NULL, '2025-11-27 22:49:00'),
  (13, 8, '2025-11-28 17:02:00'),
  (19, 9, '2025-11-28 19:33:00'),
  (16, 9, '2025-11-28 20:30:00'),
  (14, NULL, '2025-11-28 21:18:00'),
  (16, 8, '2025-11-28 21:55:00'),
  (19, 9, '2025-11-28 23:09:00'),
  (18, 9, '2025-11-29 12:00:00'),
  (16, NULL, '2025-11-29 14:00:00'),
  (21, 8, '2025-11-29 14:50:00'),
  (20, 9, '2025-11-29 15:35:00'),
  (20, 8, '2025-11-29 19:56:00'),
  (13, NULL, '2025-11-29 20:19:00'),
  (18, 9, '2025-11-29 22:30:00'),
  (18, 8, '2025-11-30 09:08:00'),
  (14, NULL, '2025-11-30 09:51:00'),
  (14, 8, '2025-11-30 10:19:00'),
  (14, 8, '2025-11-30 12:21:00'),
  (21, 9, '2025-11-30 15:29:00'),
  (20, NULL, '2025-11-30 17:44:00'),
  (20, 9, '2025-11-30 19:43:00'),
  (19, 8, '2025-11-30 19:50:00'),
  (15, 8, '2025-11-30 23:18:00');

-- ================= 檢視表 =================
-- 評論核實細節：產品型號、客訴者、分派者、核實者、各時間點、三個信號燈
DROP VIEW IF EXISTS v_review_verification_detail;
CREATE VIEW v_review_verification_detail AS
SELECT r.review_id,
       p.product_name                                   AS product_model,
       rv.nickname                                      AS complainant,
       r.posted_at,
       r.has_purchase_proof                             AS light_purchase,
       r.complaint_photo                                AS light_photo,
       (SELECT COUNT(*) FROM warranty_records w
         WHERE w.product_id = r.product_id
           AND w.issue_code = r.predicted_issue)        AS model_complaints,
       (SELECT COUNT(*) FROM warranty_records w
         WHERE w.product_id = r.product_id
           AND w.issue_code = r.predicted_issue) >= 3   AS light_complaints,
       COALESCE(v.status, 'unassigned')                 AS verify_status,
       a1.admin_name AS assigned_by,  v.assigned_at,
       a2.admin_name AS assignee,
       a3.admin_name AS opened_by,    v.opened_at,
       a4.admin_name AS completed_by, v.completed_at,
       a5.admin_name AS confirmed_by, v.confirmed_at
FROM reviews r
JOIN products  p  ON p.product_id   = r.product_id
JOIN reviewers rv ON rv.reviewer_id = r.reviewer_id
LEFT JOIN review_verifications v ON v.review_id = r.review_id
LEFT JOIN admins a1 ON a1.user_id = v.assigned_by
LEFT JOIN admins a2 ON a2.user_id = v.assignee
LEFT JOIN admins a3 ON a3.user_id = v.opened_by
LEFT JOIN admins a4 ON a4.user_id = v.completed_by
LEFT JOIN admins a5 ON a5.user_id = v.confirmed_by
WHERE r.track = 'rational' AND r.predicted_issue IS NOT NULL;

-- 帳號活躍度：登入次數、最新登入、平均停留分鐘，由紀錄表計算，不另存
DROP VIEW IF EXISTS v_account_activity;
CREATE VIEW v_account_activity AS
SELECT u.user_id, u.email, u.role, ap.display_name, ap.membership,
       (SELECT COUNT(*) FROM login_attempts la WHERE la.user_id = u.user_id AND la.success) AS login_count,
       (SELECT MAX(la.attempted_at) FROM login_attempts la WHERE la.user_id = u.user_id AND la.success) AS last_login_at,
       (SELECT ROUND(AVG(TIMESTAMPDIFF(MINUTE, s.started_at, s.ended_at)), 1)
          FROM user_sessions s WHERE s.user_id = u.user_id AND s.ended_at IS NOT NULL) AS avg_stay_minutes
FROM users u
LEFT JOIN account_profiles ap ON ap.user_id = u.user_id;

-- ================= 示範查詢 =================
-- Q11 評論核實細節
SELECT review_id, product_model, complainant, posted_at, light_purchase, light_photo,
       model_complaints, verify_status, assigned_by, assignee, completed_by, completed_at, confirmed_by
FROM v_review_verification_detail ORDER BY posted_at DESC;

-- Q12 單則評論的核實軌跡
SELECT e.acted_at, a.admin_name, e.action, e.result, e.note
FROM verification_events e JOIN admins a ON a.user_id = e.admin_id
WHERE e.review_id = 1 ORDER BY e.acted_at;

-- Q13 本月家電熱度 TOP10
SELECT RANK() OVER (ORDER BY COUNT(*) DESC) AS heat_rank,
       p.product_name, p.brand, p.category, COUNT(*) AS views
FROM product_views v JOIN products p ON p.product_id = v.product_id
WHERE v.viewed_at >= '2025-11-01' AND v.viewed_at < '2025-12-01'
GROUP BY p.product_id, p.product_name, p.brand, p.category
ORDER BY views DESC LIMIT 10;

-- Q17 2 個月內上架的新產品 TOP10（依 11 月瀏覽次數）
SELECT p.product_name, p.brand, p.category, p.launch_date, COUNT(v.view_id) AS views
FROM products p
LEFT JOIN product_views v ON v.product_id = p.product_id
      AND v.viewed_at >= '2025-11-01' AND v.viewed_at < '2025-12-01'
WHERE p.launch_date >= DATE_SUB('2025-12-01', INTERVAL 2 MONTH)
GROUP BY p.product_id, p.product_name, p.brand, p.category, p.launch_date
ORDER BY views DESC LIMIT 10;

-- Q14 最關注小美的企業 TOP3
SELECT c.company_name, COUNT(*) AS views
FROM company_profile_views v JOIN companies c ON c.company_id = v.company_id
WHERE v.reviewer_id = 2
GROUP BY c.company_id, c.company_name
ORDER BY views DESC, c.company_id LIMIT 3;

-- Q15 銷售獎金預測：各參賽者分享成效（退貨不計）
SELECT ap.display_name, e.zone, e.b_guess, e.share_code,
       COUNT(o.order_id)                AS orders,
       SUM(o.status = 'refunded')       AS refunded,
       COALESCE(SUM(o.sharer_bonus), 0) AS sharer_bonus,
       COALESCE(SUM(o.buyer_credit), 0) AS buyer_credit
FROM contest_entries e
JOIN account_profiles ap ON ap.user_id = e.user_id
LEFT JOIN referral_orders o ON o.entry_id = e.entry_id
WHERE e.contest_id = 1
GROUP BY e.entry_id, ap.display_name, e.zone, e.b_guess, e.share_code
ORDER BY sharer_bonus DESC;

-- Q16 帳號活躍度
SELECT * FROM v_account_activity ORDER BY user_id;
