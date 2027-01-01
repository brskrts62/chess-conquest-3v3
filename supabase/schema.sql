-- LoreConquest v3.0-B — Supabase PostgreSQL Schema
-- Security model:
--   * `public.questions` stores authoritative answers/facts and is LOCKED DOWN from
--     `anon` and `authenticated` roles. Only server-side `service_role` may read it.
--   * `public.profiles` and `public.match_history` use Row Level Security (RLS).

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ---------------------------------------------------------------------------
-- 1. Questions (Topic-locked, multilingual TR / EN / RU)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.questions (
    id                TEXT PRIMARY KEY,
    topic_key         TEXT NOT NULL UNIQUE,
    category          TEXT NOT NULL CHECK (category IN ('history', 'geography', 'science', 'culture', 'sports', 'chess')),
    difficulty        SMALLINT NOT NULL CHECK (difficulty BETWEEN 1 AND 3),
    q_type            TEXT NOT NULL CHECK (q_type IN ('multiple_choice', 'numeric_estimation', 'mate_in_1', 'chess_tactic')),
    tile_color        TEXT NOT NULL DEFAULT 'white' CHECK (tile_color IN ('white', 'black')),
    text_jsonb        JSONB NOT NULL,
    options_jsonb     JSONB,
    correct_index     SMALLINT,
    numeric_answer    DOUBLE PRECISION,
    numeric_tolerance DOUBLE PRECISION,
    unit_jsonb        JSONB,
    fen               TEXT,
    solution_uci      TEXT,
    hint_jsonb        JSONB NOT NULL,
    fact_jsonb        JSONB NOT NULL,
    is_active         BOOLEAN NOT NULL DEFAULT TRUE,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT chk_mc_fields CHECK (
        q_type <> 'multiple_choice' OR (options_jsonb IS NOT NULL AND correct_index BETWEEN 0 AND 3)
    ),
    CONSTRAINT chk_num_fields CHECK (
        q_type <> 'numeric_estimation' OR (numeric_answer IS NOT NULL AND numeric_tolerance > 0 AND unit_jsonb IS NOT NULL)
    ),
    CONSTRAINT chk_chess_fields CHECK (
        q_type NOT IN ('mate_in_1', 'chess_tactic') OR (fen IS NOT NULL AND solution_uci IS NOT NULL)
    )
);

CREATE INDEX IF NOT EXISTS idx_questions_cat_diff_active
    ON public.questions (category, difficulty)
    WHERE is_active = TRUE;

ALTER TABLE public.questions ENABLE ROW LEVEL SECURITY;

-- Explicitly revoke direct client access so answer keys NEVER leak to browser clients.
REVOKE ALL ON TABLE public.questions FROM anon, authenticated;

DROP POLICY IF EXISTS questions_service_role_all ON public.questions;
CREATE POLICY questions_service_role_all
    ON public.questions
    FOR ALL
    TO service_role
    USING (TRUE)
    WITH CHECK (TRUE);

-- ---------------------------------------------------------------------------
-- 2. Player Profiles
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.profiles (
    id            UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    username      TEXT NOT NULL UNIQUE,
    chess_elo     INTEGER NOT NULL DEFAULT 1200,
    trivia_elo    INTEGER NOT NULL DEFAULT 1200,
    games_played  INTEGER NOT NULL DEFAULT 0,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at    TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS profiles_select_own ON public.profiles;
CREATE POLICY profiles_select_own
    ON public.profiles
    FOR SELECT
    TO authenticated
    USING (auth.uid() = id);

DROP POLICY IF EXISTS profiles_update_own ON public.profiles;
CREATE POLICY profiles_update_own
    ON public.profiles
    FOR UPDATE
    TO authenticated
    USING (auth.uid() = id)
    WITH CHECK (auth.uid() = id);

DROP POLICY IF EXISTS profiles_service_role_all ON public.profiles;
CREATE POLICY profiles_service_role_all
    ON public.profiles
    FOR ALL
    TO service_role
    USING (TRUE)
    WITH CHECK (TRUE);

-- ---------------------------------------------------------------------------
-- 3. Match History
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.match_history (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    room_code       TEXT NOT NULL,
    time_control    TEXT NOT NULL DEFAULT 'rapid_10_0',
    winner_team     SMALLINT NOT NULL DEFAULT 0,
    end_reason      TEXT NOT NULL DEFAULT '',
    total_moves     INTEGER NOT NULL DEFAULT 0,
    alpha_players   JSONB NOT NULL DEFAULT '[]'::jsonb,
    bravo_players   JSONB NOT NULL DEFAULT '[]'::jsonb,
    duel_summary    JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_match_history_created_at
    ON public.match_history (created_at DESC);

ALTER TABLE public.match_history ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS match_history_read_authenticated ON public.match_history;
CREATE POLICY match_history_read_authenticated
    ON public.match_history
    FOR SELECT
    TO authenticated
    USING (TRUE);

DROP POLICY IF EXISTS match_history_service_role_all ON public.match_history;
CREATE POLICY match_history_service_role_all
    ON public.match_history
    FOR ALL
    TO service_role
    USING (TRUE)
    WITH CHECK (TRUE);
