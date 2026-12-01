-- 密码重置申请：用户忘记密码提交申请，管理员审批后新密码生效
CREATE TABLE IF NOT EXISTS password_resets (
  id TEXT PRIMARY KEY,
  user_id TEXT,
  user_name TEXT,
  phone TEXT,
  new_password TEXT,
  reason TEXT,
  status TEXT DEFAULT 'pending',
  applied_at TEXT,
  reviewed_by TEXT,
  reviewed_at TEXT,
  review_note TEXT,
  deleted BOOLEAN DEFAULT FALSE,
  updated_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ DEFAULT now()
);
