CREATE TABLE IF NOT EXISTS note_folders (
  id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name       TEXT NOT NULL UNIQUE,
  color_hex  TEXT NOT NULL DEFAULT '#6366F1',
  sort_order INT NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS notes (
  id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  folder_id      UUID REFERENCES note_folders(id) ON DELETE SET NULL,
  title          TEXT NOT NULL DEFAULT '',
  content        TEXT NOT NULL DEFAULT '',
  checklist_json TEXT NOT NULL DEFAULT '[]',
  tags           TEXT NOT NULL DEFAULT '',
  color_key      TEXT NOT NULL DEFAULT 'default',
  is_pinned      BOOLEAN NOT NULL DEFAULT FALSE,
  is_favorite    BOOLEAN NOT NULL DEFAULT FALSE,
  reminder_at    TIMESTAMPTZ,
  created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_notes_pinned_updated
  ON notes (is_pinned DESC, updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_notes_folder_id
  ON notes (folder_id);
