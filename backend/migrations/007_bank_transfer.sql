PRAGMA foreign_keys = ON;

ALTER TABLE orders ADD COLUMN transfer_name TEXT NOT NULL DEFAULT '';
ALTER TABLE orders ADD COLUMN bank_reference TEXT NOT NULL DEFAULT '';

CREATE TABLE IF NOT EXISTS bank_transfer_settings (
  id INTEGER PRIMARY KEY CHECK (id = 1),
  bank_name TEXT NOT NULL DEFAULT '',
  account_holder TEXT NOT NULL DEFAULT '',
  iban TEXT NOT NULL DEFAULT '',
  updated_at TEXT NOT NULL
);

INSERT OR IGNORE INTO bank_transfer_settings (id, bank_name, account_holder, iban, updated_at)
VALUES (1, '', '', '', datetime('now'));
