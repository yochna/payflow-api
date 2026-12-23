CREATE TABLE merchants (
    id SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    email VARCHAR(100) UNIQUE NOT NULL,
    password VARCHAR(255) NOT NULL,
    api_key VARCHAR(64) UNIQUE NOT NULL,
    api_secret VARCHAR(64) NOT NULL,
    is_active BOOLEAN DEFAULT true,
    settlement_account VARCHAR(50),
    webhook_url VARCHAR(255),
    created_at TIMESTAMP DEFAULT NOW()
);


-- customers

CREATE TABLE customers (
    id SERIAL PRIMARY KEY,
    merchant_id INTEGER REFERENCES merchants(id) ON DELETE CASCADE,
    name VARCHAR(100),
    email VARCHAR(100),
    phone VARCHAR(15),
    created_at TIMESTAMP DEFAULT NOW()
);


-- payments

CREATE TABLE payments (
    id SERIAL PRIMARY KEY,

    merchant_id INTEGER REFERENCES merchants(id),
    customer_id INTEGER REFERENCES customers(id),

    idempotency_key VARCHAR(100),

    amount DECIMAL(12,2) NOT NULL,

    currency VARCHAR(3) DEFAULT 'INR',

    status VARCHAR(20)
        CHECK(status IN (
            'created',
            'processing',
            'captured',
            'failed',
            'refunded',
            'partially_refunded'
        )),

    failure_reason VARCHAR(255),

    payment_method VARCHAR(20)
        CHECK(payment_method IN (
            'upi',
            'card',
            'netbanking',
            'wallet'
        )),

    gateway_transaction_id VARCHAR(100),

    created_at TIMESTAMP DEFAULT NOW(),

    captured_at TIMESTAMP,

    CONSTRAINT payments_merchant_idempotency_key_unique
        UNIQUE (merchant_id, idempotency_key)
);


-- settlements

CREATE TABLE settlements (
    id SERIAL PRIMARY KEY,

    payment_id INTEGER REFERENCES payments(id),
    merchant_id INTEGER REFERENCES merchants(id),

    gross_amount DECIMAL(12,2),
    platform_fee DECIMAL(12,2),
    tax_amount DECIMAL(12,2),
    net_amount DECIMAL(12,2),

    status VARCHAR(20)
        CHECK (status IN (
            'pending',
            'processing',
            'settled',
            'failed'
        )),

    settled_at TIMESTAMP,

    created_at TIMESTAMP DEFAULT NOW()
);


-- refunds

CREATE TABLE refunds (
    id SERIAL PRIMARY KEY,

    payment_id INTEGER REFERENCES payments(id),

    amount DECIMAL(12,2) NOT NULL,

    reason VARCHAR(255),

    status VARCHAR(20)
        CHECK (status IN (
            'pending',
            'processing',
            'refunded',
            'failure'
        )),

    initiated_by VARCHAR(20)
        CHECK (initiated_by IN (
            'merchant',
            'customer',
            'admin'
        )),

    created_at TIMESTAMP DEFAULT NOW(),

    processed_at TIMESTAMP
);


-- disputes

CREATE TABLE disputes (
    id SERIAL PRIMARY KEY,

    payment_id INTEGER REFERENCES payments(id),

    raised_by INTEGER REFERENCES customers(id),

    reason VARCHAR(255),

    status VARCHAR(20)
        CHECK (status IN (
            'open',
            'under_review',
            'resolved',
            'rejected'
        )),

    resolution TEXT,

    created_at TIMESTAMP DEFAULT NOW(),

    resolved_at TIMESTAMP
);


-- webhook events

CREATE TABLE webhook_events (
    id SERIAL PRIMARY KEY,

    merchant_id INTEGER REFERENCES merchants(id),

    event_type VARCHAR(50),

    payload JSONB,

    status VARCHAR(20)
        CHECK (status IN (
            'pending',
            'delivered',
            'failed'
        )),

    attempts INTEGER DEFAULT 0,

    next_retry_at TIMESTAMP,

    delivered_at TIMESTAMP,

    created_at TIMESTAMP DEFAULT NOW()
);


-- audit logs

CREATE TABLE audit_logs (
    id SERIAL PRIMARY KEY,

    entity_type VARCHAR(50),

    entity_id INTEGER,

    action VARCHAR(50),

    old_value JSONB,

    new_value JSONB,

    performed_by INTEGER,

    created_at TIMESTAMP DEFAULT NOW()
);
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

-- indexes (every list/analytics query filters by merchant and sorts by time)
CREATE INDEX IF NOT EXISTS idx_payments_merchant_created ON payments (merchant_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_payments_merchant_status ON payments (merchant_id, status);
CREATE INDEX IF NOT EXISTS idx_settlements_merchant_status ON settlements (merchant_id, status);
CREATE UNIQUE INDEX IF NOT EXISTS idx_settlements_payment_unique ON settlements (payment_id);
CREATE INDEX IF NOT EXISTS idx_refunds_payment ON refunds (payment_id);
CREATE INDEX IF NOT EXISTS idx_disputes_payment ON disputes (payment_id);
CREATE INDEX IF NOT EXISTS idx_webhooks_retry ON webhook_events (status, next_retry_at);
CREATE INDEX IF NOT EXISTS idx_webhooks_merchant ON webhook_events (merchant_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_audit_entity ON audit_logs (entity_type, entity_id);
CREATE INDEX IF NOT EXISTS idx_audit_performed_by ON audit_logs (performed_by, created_at DESC);

