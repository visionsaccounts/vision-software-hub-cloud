-- ============================================================================
-- Vision Software House | Slogan: The Software Hub
-- Developer, CEO & Sales Head: Syed Tasswar Abbas Kazmi
-- Multi-Tenant Cloud Accounting & Inventory PostgreSQL Schema
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

CREATE TABLE subscription_plans (
    plan_code VARCHAR(32) PRIMARY KEY,
    plan_name VARCHAR(64) NOT NULL,
    monthly_price_pkr NUMERIC(12, 2) NOT NULL,
    yearly_price_pkr NUMERIC(12, 2) NOT NULL,
    max_admins INT NOT NULL DEFAULT 1,
    max_users INT NOT NULL DEFAULT 2,
    unlimited_invoices BOOLEAN NOT NULL DEFAULT TRUE,
    demo_days INT NOT NULL DEFAULT 14
);

INSERT INTO subscription_plans (plan_code, plan_name, monthly_price_pkr, yearly_price_pkr, max_admins, max_users, unlimited_invoices, demo_days) VALUES
('STANDARD',   'Standard',   5000,  60000,  1, 2,  TRUE, 14),
('BUSINESS',   'Business',   10000, 90000,  1, 4,  TRUE, 14),
('ENTERPRISE', 'Enterprise', 20000, 200000, 1, 10, TRUE, 14);

CREATE TABLE organizations (
    org_id VARCHAR(32) PRIMARY KEY,
    org_name VARCHAR(150) NOT NULL,
    city_address TEXT,
    phone VARCHAR(64),
    ntn_strn VARCHAR(64),
    plan_code VARCHAR(32) NOT NULL REFERENCES subscription_plans(plan_code),
    billing_cycle VARCHAR(16) NOT NULL DEFAULT 'MONTHLY',
    status VARCHAR(24) NOT NULL DEFAULT 'TRIAL',
    expiry_date DATE NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

CREATE TABLE subscription_payments (
    payment_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    org_id VARCHAR(32) NOT NULL REFERENCES organizations(org_id) ON DELETE CASCADE,
    plan_code VARCHAR(32) NOT NULL REFERENCES subscription_plans(plan_code),
    billing_cycle VARCHAR(16) NOT NULL,
    amount_pkr NUMERIC(12, 2) NOT NULL,
    gateway VARCHAR(80) NOT NULL,
    transaction_id VARCHAR(64) NOT NULL,
    sender_mobile VARCHAR(32),
    status VARCHAR(24) NOT NULL DEFAULT 'PENDING',
    submitted_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    verified_at TIMESTAMP WITH TIME ZONE
);

CREATE TABLE org_users (
    user_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    org_id VARCHAR(32) NOT NULL REFERENCES organizations(org_id) ON DELETE CASCADE,
    username VARCHAR(64) NOT NULL,
    password_hash TEXT NOT NULL,
    full_name VARCHAR(120) NOT NULL,
    role VARCHAR(16) NOT NULL CHECK (role IN ('ADMIN', 'USER')),
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    privileges JSONB NOT NULL DEFAULT '{"accounts":true,"invoices":true,"vouchers":true,"reports":true,"dayend":true}'::jsonb,
    UNIQUE(org_id, username)
);

CREATE TABLE accounts (
    account_id SERIAL PRIMARY KEY,
    org_id VARCHAR(32) NOT NULL REFERENCES organizations(org_id) ON DELETE CASCADE,
    account_code VARCHAR(32) NOT NULL,
    account_title VARCHAR(150) NOT NULL,
    account_type VARCHAR(32) NOT NULL,
    phone VARCHAR(64),
    city VARCHAR(64),
    opening_dr NUMERIC(14, 2) NOT NULL DEFAULT 0,
    opening_cr NUMERIC(14, 2) NOT NULL DEFAULT 0,
    profit_share_pct NUMERIC(5, 2) NOT NULL DEFAULT 0,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    UNIQUE(org_id, account_code)
);

CREATE TABLE items (
    item_id SERIAL PRIMARY KEY,
    org_id VARCHAR(32) NOT NULL REFERENCES organizations(org_id) ON DELETE CASCADE,
    item_code VARCHAR(32) NOT NULL,
    item_name VARCHAR(150) NOT NULL,
    unit VARCHAR(24) NOT NULL DEFAULT 'Kg',
    opening_qty NUMERIC(14, 3) NOT NULL DEFAULT 0,
    opening_rate NUMERIC(14, 2) NOT NULL DEFAULT 0,
    sale_rate NUMERIC(14, 2) NOT NULL DEFAULT 0,
    UNIQUE(org_id, item_code)
);

CREATE TABLE invoices (
    invoice_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    org_id VARCHAR(32) NOT NULL REFERENCES organizations(org_id) ON DELETE CASCADE,
    inv_type VARCHAR(4) NOT NULL CHECK (inv_type IN ('SI', 'PI')),
    inv_no VARCHAR(32) NOT NULL,
    inv_date DATE NOT NULL,
    party_account_id INT NOT NULL REFERENCES accounts(account_id),
    vehicle_no VARCHAR(32),
    freight NUMERIC(14, 2) NOT NULL DEFAULT 0,
    labor NUMERIC(14, 2) NOT NULL DEFAULT 0,
    discount NUMERIC(14, 2) NOT NULL DEFAULT 0,
    net_amount NUMERIC(14, 2) NOT NULL DEFAULT 0,
    bill_note TEXT,
    created_by VARCHAR(64),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    UNIQUE(org_id, inv_type, inv_no)
);

CREATE TABLE invoice_lines (
    line_id SERIAL PRIMARY KEY,
    invoice_id UUID NOT NULL REFERENCES invoices(invoice_id) ON DELETE CASCADE,
    item_id INT NOT NULL REFERENCES items(item_id),
    crates NUMERIC(12, 2) DEFAULT 0,
    gross_weight NUMERIC(14, 3) DEFAULT 0,
    tare_weight NUMERIC(14, 3) DEFAULT 0,
    net_qty NUMERIC(14, 3) NOT NULL,
    rate NUMERIC(14, 2) NOT NULL,
    line_total NUMERIC(14, 2) NOT NULL
);

CREATE TABLE vouchers (
    voucher_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    org_id VARCHAR(32) NOT NULL REFERENCES organizations(org_id) ON DELETE CASCADE,
    v_type VARCHAR(8) NOT NULL CHECK (v_type IN ('CPV', 'CRV', 'BPV', 'BRV', 'TRF', 'JV')),
    v_no VARCHAR(32) NOT NULL,
    v_date DATE NOT NULL,
    remarks TEXT,
    total_amount NUMERIC(14, 2) NOT NULL DEFAULT 0,
    created_by VARCHAR(64),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    UNIQUE(org_id, v_type, v_no)
);

CREATE TABLE voucher_lines (
    line_id SERIAL PRIMARY KEY,
    voucher_id UUID NOT NULL REFERENCES vouchers(voucher_id) ON DELETE CASCADE,
    account_id INT NOT NULL REFERENCES accounts(account_id),
    narration TEXT,
    dr_amount NUMERIC(14, 2) NOT NULL DEFAULT 0,
    cr_amount NUMERIC(14, 2) NOT NULL DEFAULT 0
);

CREATE TABLE stock_adjustments (
    adj_id SERIAL PRIMARY KEY,
    org_id VARCHAR(32) NOT NULL REFERENCES organizations(org_id) ON DELETE CASCADE,
    adj_date DATE NOT NULL,
    item_id INT NOT NULL REFERENCES items(item_id),
    adj_type VARCHAR(16) NOT NULL CHECK (adj_type IN ('IN', 'OUT', 'SHRINKAGE')),
    qty NUMERIC(14, 3) NOT NULL,
    rate NUMERIC(14, 2) NOT NULL,
    reason TEXT
);

CREATE TABLE day_ends (
    dayend_id SERIAL PRIMARY KEY,
    org_id VARCHAR(32) NOT NULL REFERENCES organizations(org_id) ON DELETE CASCADE,
    closing_date DATE NOT NULL,
    cash_in_hand NUMERIC(14, 2) NOT NULL,
    bank_total NUMERIC(14, 2) NOT NULL,
    closed_by VARCHAR(64),
    closed_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    UNIQUE(org_id, closing_date)
);

INSERT INTO organizations (org_id, org_name, city_address, phone, plan_code, billing_cycle, status, expiry_date)
VALUES ('NOBLE-01', 'Noble Poultry & Feed', 'Johar Town, Lahore', '0300-4459543', 'ENTERPRISE', 'YEARLY', 'ACTIVE', '2027-12-31');
