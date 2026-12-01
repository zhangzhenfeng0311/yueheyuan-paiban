-- 装修台账·在册房号（对齐小程序 busService.renovationLedgerList / renovationImportChunk 落库字段）
-- 主键 id = 规范化房号（room_norm），二次导入按房号覆盖更新，年度累计只增不减由前端统计
CREATE TABLE IF NOT EXISTS public.reno_ledger (
  id          text PRIMARY KEY,
  room        text NOT NULL DEFAULT '',
  room_norm   text NOT NULL DEFAULT '',
  owner_name  text NOT NULL DEFAULT '',
  period_raw  text NOT NULL DEFAULT '',
  work_start  text NOT NULL DEFAULT '',
  work_end    text NOT NULL DEFAULT '',
  work_year   integer NOT NULL DEFAULT 0,
  imported_at text NOT NULL DEFAULT '',
  deleted     boolean NOT NULL DEFAULT false,
  updated_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_reno_ledger_norm ON public.reno_ledger(room_norm);
