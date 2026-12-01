-- 特种作业审批：逐项必备资料照片（资料 key → 照片引用列表）
ALTER TABLE special_ops ADD COLUMN IF NOT EXISTS doc_photos JSONB;
