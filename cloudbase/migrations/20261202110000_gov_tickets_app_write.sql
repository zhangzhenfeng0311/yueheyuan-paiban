-- v15.2：App 成为数据源，超管可在 App 端录入/编辑治理工单
-- 给 gov_tickets 增加 App 本地录入扩展字段（幂等）
ALTER TABLE gov_tickets ADD COLUMN IF NOT EXISTS origin TEXT;
ALTER TABLE gov_tickets ADD COLUMN IF NOT EXISTS biz_fields JSONB;
ALTER TABLE gov_tickets ADD COLUMN IF NOT EXISTS created_by TEXT;
ALTER TABLE gov_tickets ADD COLUMN IF NOT EXISTS created_at TEXT;
ALTER TABLE gov_tickets ADD COLUMN IF NOT EXISTS updated_at TEXT;
CREATE INDEX IF NOT EXISTS idx_gov_tickets_origin ON gov_tickets (origin);
