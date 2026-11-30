PRAGMA foreign_keys = ON;
CREATE TABLE IF NOT EXISTS product_artifacts (
  id TEXT PRIMARY KEY,
  product_id TEXT NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  original_name TEXT NOT NULL,
  storage_path TEXT NOT NULL,
  media_type TEXT NOT NULL DEFAULT 'application/octet-stream',
  size_bytes INTEGER NOT NULL CHECK (size_bytes > 0),
  sha256 TEXT NOT NULL,
  bundle_id TEXT NOT NULL DEFAULT '',
  version TEXT NOT NULL DEFAULT '',
  signing_status TEXT NOT NULL DEFAULT 'unsigned' CHECK (signing_status IN ('unsigned','ready_for_windows_signing','signed','installed','needs_refresh','expired')),
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);
CREATE UNIQUE INDEX IF NOT EXISTS idx_product_artifact_product ON product_artifacts(product_id);
CREATE INDEX IF NOT EXISTS idx_product_artifact_status ON product_artifacts(signing_status);
