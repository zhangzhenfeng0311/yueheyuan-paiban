-- 综合治理台账（App 直读云数据库）
-- 数据源：画布 yueheyuanshuju / 工单台账 zzfzzf180 的 gov_tickets（小程序 cloud1 镜像）
-- 由 paibanApi.govImport 单向搬入本环境；主键 = 源文档 _id（保证幂等去重）。
-- 照片：源记录里的 cloud:// 文件 ID 解析为临时 URL 后存 raw 内 photosUrl，
--       App 读取时直接展示，不再依赖小程序存储。
CREATE TABLE IF NOT EXISTS gov_tickets (
  id TEXT PRIMARY KEY,              -- 源文档 _id
  source TEXT,                      -- 'yueheyuanshuju' | 'zzfzzf180'
  biz TEXT,                         -- dongwu/fz/qunzufang/weiting/weijian/renovation/riwp/legacy
  status TEXT,
  ticket_no TEXT,
  title TEXT,
  building TEXT,
  unit TEXT,
  owner TEXT,
  detail TEXT,
  deadline TEXT,
  assignee_name TEXT,
  raw JSONB,                        -- 源记录全量快照（含照片 URL 解析结果）
  imported_at TIMESTAMPTZ DEFAULT now(),
  deleted BOOLEAN DEFAULT FALSE
);
CREATE INDEX IF NOT EXISTS idx_gov_tickets_deleted ON gov_tickets (deleted);
CREATE INDEX IF NOT EXISTS idx_gov_tickets_biz ON gov_tickets (biz);
CREATE INDEX IF NOT EXISTS idx_gov_tickets_source ON gov_tickets (source);
