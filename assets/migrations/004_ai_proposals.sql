ALTER TABLE ai_chat_messages
    ADD COLUMN IF NOT EXISTS proposal_json JSONB;
