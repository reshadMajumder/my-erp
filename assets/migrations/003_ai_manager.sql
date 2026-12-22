CREATE TABLE IF NOT EXISTS ai_chat_messages (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    role                TEXT NOT NULL CHECK (role IN ('user', 'assistant', 'system')),
    content             TEXT NOT NULL,
    is_proactive        BOOLEAN NOT NULL DEFAULT FALSE,
    is_read             BOOLEAN NOT NULL DEFAULT TRUE,
    action_plan_json    JSONB,
    action_plan_status  TEXT,
    quick_replies_json  JSONB,
    related_project_id  UUID REFERENCES projects(id) ON DELETE SET NULL,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS ai_self_tasks (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    title               TEXT NOT NULL,
    prompt_context      TEXT NOT NULL,
    trigger_at          TIMESTAMPTZ NOT NULL,
    recurrence          TEXT NOT NULL DEFAULT 'once',
    status              TEXT NOT NULL DEFAULT 'pending',
    project_id          UUID REFERENCES projects(id) ON DELETE CASCADE,
    sprint_id           UUID REFERENCES sprints(id) ON DELETE CASCADE,
    dedupe_key          TEXT UNIQUE,
    triggered_at        TIMESTAMPTZ,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_ai_messages_created ON ai_chat_messages(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_ai_messages_unread ON ai_chat_messages(is_read) WHERE is_read = FALSE;
CREATE INDEX IF NOT EXISTS idx_ai_self_tasks_due ON ai_self_tasks(trigger_at) WHERE status = 'pending';
