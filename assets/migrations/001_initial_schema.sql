CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- 1. App Settings (single-admin preferences & reminder thresholds)
CREATE TABLE IF NOT EXISTS app_settings (
    id                  SMALLINT PRIMARY KEY DEFAULT 1 CHECK (id = 1),
    agency_name         TEXT NOT NULL DEFAULT 'My Software Agency',
    default_currency    TEXT NOT NULL DEFAULT 'USD',
    sprint_warn_days    INT NOT NULL DEFAULT 3,
    payment_warn_days   INT NOT NULL DEFAULT 5,
    infra_warn_days     INT NOT NULL DEFAULT 30,
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO app_settings (id) VALUES (1) ON CONFLICT (id) DO NOTHING;

-- 2. Clients
CREATE TABLE IF NOT EXISTS clients (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name            TEXT NOT NULL,
    company         TEXT,
    email           TEXT,
    phone           TEXT,
    contact_channel TEXT,
    notes           TEXT,
    auth_user_id    TEXT,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 3. Projects
CREATE TABLE IF NOT EXISTS projects (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    client_id           UUID NOT NULL REFERENCES clients(id) ON DELETE RESTRICT,
    title               TEXT NOT NULL,
    project_type        TEXT NOT NULL DEFAULT 'web_app',
    requirements        TEXT,
    status              TEXT NOT NULL DEFAULT 'active',
    agreed_budget       NUMERIC(12, 2) NOT NULL DEFAULT 0,
    currency            TEXT NOT NULL DEFAULT 'USD',
    start_date          DATE NOT NULL,
    original_end_date   DATE NOT NULL,
    current_end_date    DATE NOT NULL,
    total_delay_days    INT NOT NULL DEFAULT 0,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 4. Agile Sprints
CREATE TABLE IF NOT EXISTS sprints (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    project_id          UUID NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
    sprint_number       INT NOT NULL,
    title               TEXT NOT NULL,
    summary             TEXT,
    status              TEXT NOT NULL DEFAULT 'planned',
    start_date          DATE NOT NULL,
    original_end_date   DATE NOT NULL,
    current_end_date    DATE NOT NULL,
    total_delay_days    INT NOT NULL DEFAULT 0,
    completed_at        TIMESTAMPTZ,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (project_id, sprint_number)
);

-- 5. Team Members (Developers, Contractors, Commission/Referral Partners)
CREATE TABLE IF NOT EXISTS team_members (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name            TEXT NOT NULL,
    primary_role    TEXT NOT NULL DEFAULT 'developer',
    email           TEXT,
    phone           TEXT,
    payout_details  TEXT,
    is_active       BOOLEAN NOT NULL DEFAULT TRUE,
    auth_user_id    TEXT,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 6. Sprint Goals / Deliverables
CREATE TABLE IF NOT EXISTS sprint_goals (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    sprint_id           UUID NOT NULL REFERENCES sprints(id) ON DELETE CASCADE,
    title               TEXT NOT NULL,
    description         TEXT,
    assigned_member_id  UUID REFERENCES team_members(id) ON DELETE SET NULL,
    is_completed        BOOLEAN NOT NULL DEFAULT FALSE,
    completed_at        TIMESTAMPTZ,
    sort_order          INT NOT NULL DEFAULT 0,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 7. Client Sprint Progress Updates
CREATE TABLE IF NOT EXISTS sprint_updates (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    sprint_id           UUID NOT NULL REFERENCES sprints(id) ON DELETE CASCADE,
    update_title        TEXT NOT NULL,
    highlights          TEXT NOT NULL,
    demo_url            TEXT,
    shared_with_client  BOOLEAN NOT NULL DEFAULT FALSE,
    shared_at           TIMESTAMPTZ,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 8. Delay & Timeline Extension Audit Log
CREATE TABLE IF NOT EXISTS delay_logs (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    project_id          UUID NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
    sprint_id           UUID REFERENCES sprints(id) ON DELETE CASCADE,
    extra_days          INT NOT NULL CHECK (extra_days > 0),
    reason              TEXT NOT NULL,
    caused_by           TEXT NOT NULL DEFAULT 'scope_change',
    cascaded_to_future  BOOLEAN NOT NULL DEFAULT TRUE,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 9. Flexible Client Payments (Decoupled from Sprints, optional sprint_id)
CREATE TABLE IF NOT EXISTS client_payments (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    project_id      UUID NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
    sprint_id       UUID REFERENCES sprints(id) ON DELETE SET NULL,
    label           TEXT NOT NULL,
    amount          NUMERIC(12, 2) NOT NULL CHECK (amount > 0),
    currency        TEXT NOT NULL DEFAULT 'USD',
    status          TEXT NOT NULL DEFAULT 'received',
    due_date        DATE,
    paid_at         TIMESTAMPTZ,
    payment_method  TEXT,
    reference_no    TEXT,
    notes           TEXT,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 10. Project Resource & Commission Assignments
CREATE TABLE IF NOT EXISTS project_assignments (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    project_id          UUID NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
    team_member_id      UUID NOT NULL REFERENCES team_members(id) ON DELETE RESTRICT,
    assignment_role     TEXT NOT NULL DEFAULT 'developer',
    compensation_type   TEXT NOT NULL DEFAULT 'fixed',
    fixed_amount        NUMERIC(12, 2) NOT NULL DEFAULT 0,
    percentage_rate     NUMERIC(5, 2) NOT NULL DEFAULT 0,
    notes               TEXT,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 11. Outgoing Payouts to Developers & Commission Partners (Chunk-Based)
CREATE TABLE IF NOT EXISTS member_payouts (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    assignment_id   UUID NOT NULL REFERENCES project_assignments(id) ON DELETE CASCADE,
    project_id      UUID NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
    team_member_id  UUID NOT NULL REFERENCES team_members(id) ON DELETE RESTRICT,
    amount          NUMERIC(12, 2) NOT NULL CHECK (amount > 0),
    currency        TEXT NOT NULL DEFAULT 'USD',
    status          TEXT NOT NULL DEFAULT 'paid',
    due_date        DATE,
    paid_at         TIMESTAMPTZ,
    payment_method  TEXT,
    reference_no    TEXT,
    notes           TEXT,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 12. Domains, Hosting & Recurring Infrastructure
CREATE TABLE IF NOT EXISTS infra_assets (
    id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    project_id            UUID REFERENCES projects(id) ON DELETE SET NULL,
    client_id             UUID REFERENCES clients(id) ON DELETE SET NULL,
    asset_type            TEXT NOT NULL DEFAULT 'domain',
    name                  TEXT NOT NULL,
    provider              TEXT NOT NULL,
    renewal_date          DATE NOT NULL,
    billing_cycle         TEXT NOT NULL DEFAULT 'yearly',
    cost                  NUMERIC(12, 2) NOT NULL DEFAULT 0,
    currency              TEXT NOT NULL DEFAULT 'USD',
    paid_by               TEXT NOT NULL DEFAULT 'client',
    auto_renew            BOOLEAN NOT NULL DEFAULT FALSE,
    reminder_days_before  INT NOT NULL DEFAULT 30,
    status                TEXT NOT NULL DEFAULT 'active',
    account_hint          TEXT,
    notes                 TEXT,
    created_at            TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at            TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 13. Snoozed / Dismissed Reminder State
CREATE TABLE IF NOT EXISTS reminder_states (
    reminder_key    TEXT PRIMARY KEY,
    status          TEXT NOT NULL DEFAULT 'active',
    snoozed_until   TIMESTAMPTZ,
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Performance Indexes
CREATE INDEX IF NOT EXISTS idx_projects_client ON projects(client_id);
CREATE INDEX IF NOT EXISTS idx_projects_status ON projects(status);
CREATE INDEX IF NOT EXISTS idx_sprints_project ON sprints(project_id, sprint_number);
CREATE INDEX IF NOT EXISTS idx_payments_project ON client_payments(project_id);
CREATE INDEX IF NOT EXISTS idx_assignments_project ON project_assignments(project_id);
CREATE INDEX IF NOT EXISTS idx_payouts_assignment ON member_payouts(assignment_id);
CREATE INDEX IF NOT EXISTS idx_infra_renewal ON infra_assets(renewal_date) WHERE status = 'active';
