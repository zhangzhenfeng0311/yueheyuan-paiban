-- 用户逐模块授权：六模块独立开关（patrol/internal/special/vehicle/branch/specialops）
-- 老用户无该列时按 perm_patrol/perm_internal 回退，升级不丢权限
ALTER TABLE public.app_users
  ADD COLUMN IF NOT EXISTS perms jsonb NOT NULL DEFAULT '{}'::jsonb;

COMMENT ON COLUMN public.app_users.perms IS '逐模块使用权限 {moduleCode: bool}';
