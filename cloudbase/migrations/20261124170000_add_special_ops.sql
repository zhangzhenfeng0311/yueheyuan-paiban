-- 特种作业审批台账表（App 新增模块）
-- 对齐画布 specialops-api 的 6 类作业审批流；App 端独立闭环，不跨环境读写。
-- 主键 id（App 生成的 so_xxx）；deleted 软删墓碑；updated_at 同步时间。
CREATE TABLE IF NOT EXISTS special_ops (
  id TEXT PRIMARY KEY,
  permit_no TEXT,            -- 许可证编号 JHY-DBE-XKZ-GC[YYYY]字第NNN号
  project TEXT,              -- 项目 key（悦和园/汇景苑…）
  op_type TEXT,              -- spiderman/waterproof/hotwork/confined/high_altitude/other
  op_label TEXT,             -- 作业类型中文名
  location TEXT,             -- 作业地点
  op_desc TEXT,              -- 作业内容说明（desc 为 PG 保留字，故用 op_desc）
  contractor_name TEXT,      -- 施工单位/承包商名称
  contact_person TEXT,       -- 联系人
  contact_phone TEXT,        -- 联系电话
  safety_officer TEXT,       -- 现场安全员
  start_date TEXT,           -- 计划开始 YYYY-MM-DD
  end_date TEXT,             -- 计划结束 YYYY-MM-DD
  submitted_by TEXT,         -- 申报人
  submitted_at TEXT,         -- 申报时间 ISO
  status TEXT,               -- pending/approved/in_progress/completed/rejected
  photos JSONB,              -- 申报现场照 cimg:// 数组
  approved_by TEXT,          -- 审批人
  approved_at TEXT,          -- 审批时间
  reject_reason TEXT,        -- 驳回原因
  started_by TEXT,           -- 施工负责人
  started_at TEXT,           -- 开始施工时间
  completed_by TEXT,         -- 验收人
  completed_at TEXT,         -- 完工时间
  completion_note TEXT,      -- 验收说明
  completion_photos JSONB,   -- 完工现场照片 cimg:// 数组
  history JSONB,             -- 流转留痕 [{at,by,action,note}]
  deleted BOOLEAN DEFAULT FALSE,
  updated_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ DEFAULT now()
);
