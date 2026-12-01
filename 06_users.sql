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
