-- 悦和园社区物业日常巡查派单系统 —— 云同步业务表
-- 环境：yueheyuan-app-d5ghab1v885d5f838（独立新环境，与画布/接诉即办环境彻底隔离）
-- 同步机制：整表 upsert（按 id 覆盖）+ deleted 墓碑标记，last-write-wins
-- 客户端不直连 PG，全部经云函数 paibanApi 访问，故不向 anon/authenticated 授权

-- 1. 用户表（含注册审核 / 双模块权限）
CREATE TABLE IF NOT EXISTS public.app_users (
  id            text PRIMARY KEY,
  name          text NOT NULL DEFAULT '',
  password      text NOT NULL DEFAULT '',
  phone         text NOT NULL DEFAULT '',
  dept          text NOT NULL DEFAULT '',
  org           text NOT NULL DEFAULT '',
  role          text NOT NULL DEFAULT 'executor',
  perm_patrol   boolean NOT NULL DEFAULT true,
  perm_internal boolean NOT NULL DEFAULT true,
  approved      boolean NOT NULL DEFAULT true,
  deleted       boolean NOT NULL DEFAULT false,
  updated_at    timestamptz NOT NULL DEFAULT now()
);

-- 2. 巡视派单工单表（社区物业日常巡查派单系统）
CREATE TABLE IF NOT EXISTS public.patrol_tasks (
  id           text PRIMARY KEY,
  title        text NOT NULL DEFAULT '',
  found_date   text NOT NULL DEFAULT '',
  found_time   text NOT NULL DEFAULT '',
  building     text NOT NULL DEFAULT '',
  unit         text NOT NULL DEFAULT '',
  detail       text NOT NULL DEFAULT '',
  dept         text NOT NULL DEFAULT '',
  assignee_id  text NOT NULL DEFAULT '',
  deadline     text NOT NULL DEFAULT '',
  review_date  text NOT NULL DEFAULT '',
  remark       text NOT NULL DEFAULT '',
  status       text NOT NULL DEFAULT 'acting',
  creator_id   text NOT NULL DEFAULT '',
  created      text NOT NULL DEFAULT '',
  photo_count  integer NOT NULL DEFAULT 0,
  photo_paths  jsonb NOT NULL DEFAULT '[]'::jsonb,
  feedback     jsonb,
  review       jsonb,
  deleted      boolean NOT NULL DEFAULT false,
  updated_at   timestamptz NOT NULL DEFAULT now()
);

-- 3. 内部派工单表（客服开单 → 接单 → 到场 → 完工 → 验收）
CREATE TABLE IF NOT EXISTS public.work_orders (
  id           text PRIMARY KEY,
  serial       text NOT NULL DEFAULT '',
  room         text NOT NULL DEFAULT '',
  content      text NOT NULL DEFAULT '',
  creator_id   text NOT NULL DEFAULT '',
  assignee_id  text NOT NULL DEFAULT '',
  report_time  text NOT NULL DEFAULT '',
  accept_time  text NOT NULL DEFAULT '',
  arrive_time  text NOT NULL DEFAULT '',
  finish_time  text NOT NULL DEFAULT '',
  result       text NOT NULL DEFAULT '',
  fee          text NOT NULL DEFAULT '',
  fee_upper    text NOT NULL DEFAULT '',
  satisfaction text NOT NULL DEFAULT '',
  owner_sign   text NOT NULL DEFAULT '',
  status       text NOT NULL DEFAULT 'wo_pending',
  photo_count  integer NOT NULL DEFAULT 0,
  photo_paths  jsonb NOT NULL DEFAULT '[]'::jsonb,
  verify_time  text NOT NULL DEFAULT '',
  verify_note  text NOT NULL DEFAULT '',
  deleted      boolean NOT NULL DEFAULT false,
  updated_at   timestamptz NOT NULL DEFAULT now()
);
