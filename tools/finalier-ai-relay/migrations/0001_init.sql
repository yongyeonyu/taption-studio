-- finalier-ai-relay (RELAY1130). Numbers and keys only: no subtitle text, no transaction, no token.
CREATE TABLE IF NOT EXISTS challenges (
  value TEXT PRIMARY KEY,
  expires_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS devices (
  key_id TEXT PRIMARY KEY,
  public_key TEXT NOT NULL,
  counter INTEGER NOT NULL DEFAULT 0,
  entitled_until INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS spend (
  month TEXT PRIMARY KEY,
  micros INTEGER NOT NULL DEFAULT 0,
  unknown_calls INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS daily_counts (
  key_id TEXT NOT NULL,
  feature TEXT NOT NULL,
  day TEXT NOT NULL,
  count INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (key_id, feature, day)
);

CREATE TABLE IF NOT EXISTS minute_counts (
  key_id TEXT NOT NULL,
  feature TEXT NOT NULL,
  minute INTEGER NOT NULL,
  count INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (key_id, feature, minute)
);

CREATE TABLE IF NOT EXISTS locks (
  key_id TEXT NOT NULL,
  feature TEXT NOT NULL,
  expires_at INTEGER NOT NULL,
  PRIMARY KEY (key_id, feature)
);
