-- gov_tickets 增加 photo_urls 列（照片 cloud:// ID 解析后的临时 URL 映射）
ALTER TABLE gov_tickets ADD COLUMN IF NOT EXISTS photo_urls JSONB;
