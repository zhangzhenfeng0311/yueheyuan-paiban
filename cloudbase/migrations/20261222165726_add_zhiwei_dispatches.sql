-- 秩维标准作业派单（物业二级服务标准 · 公共秩序维护）
-- 闭环：超管派单(pending) → 负责人水印拍照提交(submitted) → 超管验收通过(passed)/打回(returned)
-- App 通过 paibanApi 的 kind=zhiweiDispatches 增量 upsert 同步；删除走软删除墓碑。
CREATE TABLE IF NOT EXISTS zhiwei_dispatches (
  id TEXT PRIMARY KEY,
  project TEXT,
  item_key TEXT,
  item_name TEXT,
  assignee_id TEXT,
  assignee_name TEXT,
  creator_id TEXT,
  creator_name TEXT,
  cycle TEXT DEFAULT 'once',
  deadline TEXT,
  created_at TEXT,
  status TEXT DEFAULT 'pending',
  photos JSONB,
  note TEXT,
  has_issue BOOLEAN DEFAULT FALSE,
  issue_desc TEXT,
  hazard_id TEXT,
  submitted_at TEXT,
  review_at TEXT,
  review_by TEXT,
  review_note TEXT,
  round INTEGER DEFAULT 1,
  deleted BOOLEAN DEFAULT FALSE,
  updated_at TIMESTAMPTZ DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_zhiwei_dispatches_deleted ON zhiwei_dispatches (deleted);
CREATE INDEX IF NOT EXISTS idx_zhiwei_dispatches_project ON zhiwei_dispatches (project);
CREATE INDEX IF NOT EXISTS idx_zhiwei_dispatches_status ON zhiwei_dispatches (status);
CREATE INDEX IF NOT EXISTS idx_zhiwei_dispatches_assignee ON zhiwei_dispatches (assignee_id);
