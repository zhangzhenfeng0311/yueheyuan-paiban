-- 分公司 6 项目授权：每个用户可访问的项目 key 列表（kBranchProjects）
-- 空数组 = 未配置 = 全部 6 项目可见（升级兼容老数据）；管理员全通
-- 客户端 paibanApi 将 branchProjects 映射到 branch_projects(jsonb)
ALTER TABLE public.app_users
  ADD COLUMN IF NOT EXISTS branch_projects jsonb NOT NULL DEFAULT '[]'::jsonb;

COMMENT ON COLUMN public.app_users.branch_projects IS '分公司项目授权（可见的 6 项目 key 列表）：["yueheyuan","huijingyuan",...]；空数组=全部可见';
