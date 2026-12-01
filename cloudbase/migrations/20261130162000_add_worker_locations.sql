-- 员工工作轨迹：一人一条最新位置（主键 = 用户 id）。
-- 只有超级管理员能通过 getLocations 读取（云端强校验 callerId）。
CREATE TABLE IF NOT EXISTS worker_locations (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  user_name TEXT,
  lat DOUBLE PRECISION,
  lng DOUBLE PRECISION,
  accuracy DOUBLE PRECISION DEFAULT 0,
  reported_at TEXT,
  deleted BOOLEAN DEFAULT FALSE,
  updated_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_worker_locations_deleted ON worker_locations (deleted);
