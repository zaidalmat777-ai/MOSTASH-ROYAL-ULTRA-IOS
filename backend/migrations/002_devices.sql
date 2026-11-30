PRAGMA foreign_keys = ON;
CREATE TABLE IF NOT EXISTS customer_devices (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  display_name TEXT NOT NULL,
  platform TEXT NOT NULL DEFAULT 'iOS',
  profile_identifier TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'awaiting_verification' CHECK (status IN ('awaiting_verification','self_reported','verified','unlinked')),
  consented_at TEXT NOT NULL,
  self_reported_at TEXT,
  verified_at TEXT,
  unlinked_at TEXT,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_customer_devices_user ON customer_devices(user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_customer_devices_status ON customer_devices(status);
