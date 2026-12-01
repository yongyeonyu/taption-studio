// D1 storage for finalier-ai-relay (RELAY1130). Schema: migrations/0001_init.sql.
// Every rule that must not race (one-time challenge, counter, per-minute count, in-flight lock) is a single
// SQL statement with RETURNING, so two concurrent requests cannot both pass. No subtitle text, transaction
// or token is stored here: only key IDs, public keys, counters, counts and spend totals.
// Adapted idea from BOKKI trip-relay `api-usage.js` / `ai-core.js`: numbers only, spend in integer micro-dollars.

export class D1Store {
  constructor(db) { this.db = db; }

  first(sql, ...args) { return this.db.prepare(sql).bind(...args).first(); }
  run(sql, ...args) { return this.db.prepare(sql).bind(...args).run(); }

  // MARK: App Attest

  /**
   * Records a signed challenge as used. True exactly once per value; the row is kept until the challenge
   * would have expired anyway, so the table holds at most the challenges used in the last TTL window.
   */
  async spendChallenge(value, expiresAt, now) {
    await this.run("DELETE FROM challenges WHERE expires_at <= ?", now);
    return (await this.first(
      "INSERT INTO challenges(value, expires_at) VALUES(?, ?) ON CONFLICT(value) DO NOTHING RETURNING value", value, expiresAt,
    )) != null;
  }

  async getDevice(keyId) {
    const row = await this.first("SELECT public_key, counter, entitled_until FROM devices WHERE key_id = ?", keyId);
    return row ? { publicKey: row.public_key, counter: Number(row.counter), entitledUntil: Number(row.entitled_until) } : null;
  }

  /** Registers a key once. False when the key ID already exists (a registered key is never replaced). */
  async putDevice(keyId, publicKey, now) {
    return (await this.first(
      "INSERT INTO devices(key_id, public_key, counter, entitled_until, created_at) VALUES(?, ?, 0, 0, ?) ON CONFLICT(key_id) DO NOTHING RETURNING key_id",
      keyId, publicKey, now,
    )) != null;
  }

  /** True only when `counter` is greater than the stored one; stores it in the same statement. */
  async advanceCounter(keyId, counter) {
    return (await this.first("UPDATE devices SET counter = ? WHERE key_id = ? AND counter < ? RETURNING counter", counter, keyId, counter)) != null;
  }

  async setEntitlement(keyId, until) {
    await this.run("UPDATE devices SET entitled_until = ? WHERE key_id = ?", until, keyId);
  }

  // MARK: gate

  async monthSpend(month) {
    const row = await this.first("SELECT micros, unknown_calls FROM spend WHERE month = ?", month);
    return { micros: Number(row?.micros ?? 0), unknown: Number(row?.unknown_calls ?? 0) };
  }

  async addSpend(month, micros, unknown = 0) {
    await this.run(
      "INSERT INTO spend(month, micros, unknown_calls) VALUES(?, ?, ?) ON CONFLICT(month) DO UPDATE SET micros = micros + excluded.micros, unknown_calls = unknown_calls + excluded.unknown_calls",
      month, micros, unknown,
    );
  }

  async dailyCount(keyId, feature, day) {
    const row = await this.first("SELECT count FROM daily_counts WHERE key_id = ? AND feature = ? AND day = ?", keyId, feature, day);
    return Number(row?.count ?? 0);
  }

  async chargeDaily(keyId, feature, day) {
    await this.run("DELETE FROM daily_counts WHERE key_id = ? AND day < ?", keyId, day);
    const row = await this.first(
      "INSERT INTO daily_counts(key_id, feature, day, count) VALUES(?, ?, ?, 1) ON CONFLICT(key_id, feature, day) DO UPDATE SET count = count + 1 RETURNING count",
      keyId, feature, day,
    );
    return Number(row.count);
  }

  /** Counts one request in this minute unless the limit is already reached. */
  async countMinute(keyId, feature, minute, limit) {
    if (!(limit >= 1)) return false;
    await this.run("DELETE FROM minute_counts WHERE key_id = ? AND minute < ?", keyId, minute);
    return (await this.first(
      "INSERT INTO minute_counts(key_id, feature, minute, count) VALUES(?, ?, ?, 1) ON CONFLICT(key_id, feature, minute) DO UPDATE SET count = count + 1 WHERE count < ? RETURNING count",
      keyId, feature, minute, limit,
    )) != null;
  }

  /**
   * Takes the device's in-flight lock unless a live one exists. Returns the lock's `expires_at` as its
   * owner token, or null when it is taken.
   */
  async claimLock(keyId, feature, now, ttlMs) {
    const row = await this.first(
      "INSERT INTO locks(key_id, feature, expires_at) VALUES(?, ?, ?) ON CONFLICT(key_id, feature) DO UPDATE SET expires_at = excluded.expires_at WHERE locks.expires_at <= ? RETURNING expires_at",
      keyId, feature, now + ttlMs, now,
    );
    return row == null ? null : Number(row.expires_at);
  }

  /** Releases the lock only while it is still the one `token` claimed; a later owner's lock stays. */
  async releaseLock(keyId, feature, token) {
    await this.run("DELETE FROM locks WHERE key_id = ? AND feature = ? AND expires_at = ?", keyId, feature, token);
  }
}
