CREATE TABLE IF NOT EXISTS ai_memories (
    id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    category         TEXT NOT NULL DEFAULT 'preference',
    memory_key       TEXT NOT NULL UNIQUE,
    content          TEXT NOT NULL,
    confidence       NUMERIC(3,2) NOT NULL DEFAULT 0.80,
    reinforcements   INT NOT NULL DEFAULT 1,
    is_pinned        BOOLEAN NOT NULL DEFAULT FALSE,
    source           TEXT NOT NULL DEFAULT 'observed',
    last_observed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at       TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_ai_memories_rank
    ON ai_memories (is_pinned DESC, confidence DESC, last_observed_at DESC);
