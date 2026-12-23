-- Accounts: the buckets money moves between.
-- merchant_id is NULL for platform-wide accounts (fee revenue, GST, customer clearing).
CREATE TABLE IF NOT EXISTS accounts (
    id SERIAL PRIMARY KEY,
    merchant_id INTEGER REFERENCES merchants(id),
    code VARCHAR(50) NOT NULL,
    name VARCHAR(100) NOT NULL,
    type VARCHAR(20) NOT NULL
        CHECK (type IN ('asset', 'liability', 'revenue', 'expense')),
    currency VARCHAR(3) NOT NULL DEFAULT 'INR',
    created_at TIMESTAMP DEFAULT NOW()
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_accounts_merchant_code
    ON accounts (merchant_id, code) WHERE merchant_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_accounts_platform_code
    ON accounts (code) WHERE merchant_id IS NULL;

-- Journal entries: one row per money event (a capture or a refund).
-- reference is unique, e.g. 'capture:12', so the same event can never be posted twice.
CREATE TABLE IF NOT EXISTS journal_entries (
    id SERIAL PRIMARY KEY,
    payment_id INTEGER NOT NULL REFERENCES payments(id),
    entry_type VARCHAR(20) NOT NULL
        CHECK (entry_type IN ('capture', 'refund')),
    reference VARCHAR(100) NOT NULL UNIQUE,
    description VARCHAR(255),
    created_at TIMESTAMP DEFAULT NOW()
);

-- Ledger lines: the actual debits and credits, in paise.
CREATE TABLE IF NOT EXISTS ledger_lines (
    id SERIAL PRIMARY KEY,
    entry_id INTEGER NOT NULL REFERENCES journal_entries(id),
    account_id INTEGER NOT NULL REFERENCES accounts(id),
    direction VARCHAR(6) NOT NULL
        CHECK (direction IN ('debit', 'credit')),
    amount_paise BIGINT NOT NULL CHECK (amount_paise > 0)
);

CREATE INDEX IF NOT EXISTS idx_ledger_lines_entry ON ledger_lines (entry_id);
CREATE INDEX IF NOT EXISTS idx_ledger_lines_account ON ledger_lines (account_id);