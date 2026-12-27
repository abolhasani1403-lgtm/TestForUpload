-- ============================================================================
-- EAD HooshKadeh Quiz — V3.8 Supabase SQL Migration (Safe & Non-Destructive)
-- هیچ جدول یا داده موجودی حذف نمی‌شود (100% Idempotent / Safe)
-- ============================================================================

-- 1. جدول بازیکنان (players)
CREATE TABLE IF NOT EXISTS public.players (
  player_id TEXT PRIMARY KEY,
  username TEXT NOT NULL DEFAULT 'بازیکن',
  score INTEGER NOT NULL DEFAULT 0,
  correct INTEGER NOT NULL DEFAULT 0,
  correct_count INTEGER NOT NULL DEFAULT 0,
  wrong INTEGER NOT NULL DEFAULT 0,
  wrong_count INTEGER NOT NULL DEFAULT 0,
  games_played INTEGER NOT NULL DEFAULT 0,
  hard_correct INTEGER NOT NULL DEFAULT 0,
  avg_speed_sec NUMERIC(6,2) DEFAULT 0,
  level INTEGER NOT NULL DEFAULT 1,
  xp INTEGER NOT NULL DEFAULT 0,
  coins INTEGER NOT NULL DEFAULT 250,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.players ADD COLUMN IF NOT EXISTS correct INTEGER NOT NULL DEFAULT 0;
ALTER TABLE public.players ADD COLUMN IF NOT EXISTS correct_count INTEGER NOT NULL DEFAULT 0;
ALTER TABLE public.players ADD COLUMN IF NOT EXISTS wrong INTEGER NOT NULL DEFAULT 0;
ALTER TABLE public.players ADD COLUMN IF NOT EXISTS wrong_count INTEGER NOT NULL DEFAULT 0;
ALTER TABLE public.players ADD COLUMN IF NOT EXISTS games_played INTEGER NOT NULL DEFAULT 0;
ALTER TABLE public.players ADD COLUMN IF NOT EXISTS hard_correct INTEGER NOT NULL DEFAULT 0;
ALTER TABLE public.players ADD COLUMN IF NOT EXISTS avg_speed_sec NUMERIC(6,2) DEFAULT 0;
ALTER TABLE public.players ADD COLUMN IF NOT EXISTS level INTEGER NOT NULL DEFAULT 1;
ALTER TABLE public.players ADD COLUMN IF NOT EXISTS xp INTEGER NOT NULL DEFAULT 0;
ALTER TABLE public.players ADD COLUMN IF NOT EXISTS coins INTEGER NOT NULL DEFAULT 250;
ALTER TABLE public.players ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE public.players ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE INDEX IF NOT EXISTS idx_players_score_desc ON public.players (score DESC);

-- 2. جدول نتایج مسابقات دوره‌ای (hk_results) با جلوگیری از ثبت تکراری و جایزه دوباره
CREATE TABLE IF NOT EXISTS public.hk_results (
  id BIGSERIAL PRIMARY KEY,
  mode TEXT NOT NULL,            -- 'daily' | 'weekend_speed' | 'weekly_league'
  period_key TEXT NOT NULL,      -- e.g. '2026-12-26' or '2026-W52'
  player_id TEXT NOT NULL,
  username TEXT NOT NULL DEFAULT 'بازیکن',
  score INTEGER NOT NULL DEFAULT 0,
  correct_count INTEGER NOT NULL DEFAULT 0,
  total_questions INTEGER NOT NULL DEFAULT 0,
  avg_speed_sec NUMERIC(6,2) DEFAULT 0,
  reward_coins INTEGER NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT hk_results_unique_entry UNIQUE (mode, period_key, player_id)
);

CREATE INDEX IF NOT EXISTS idx_hk_results_board
  ON public.hk_results (mode, period_key, score DESC, avg_speed_sec ASC);

-- 3. جدول دوئل دوستانه با کد ۶ رقمی (duels)
CREATE TABLE IF NOT EXISTS public.duels (
  id BIGSERIAL PRIMARY KEY,
  room_code TEXT UNIQUE NOT NULL,
  topic_id TEXT NOT NULL DEFAULT 'mixed',
  seed INTEGER NOT NULL DEFAULT 12345,
  host_id TEXT NOT NULL,
  host_name TEXT NOT NULL DEFAULT 'میزبان',
  host_score INTEGER DEFAULT NULL,
  guest_id TEXT DEFAULT NULL,
  guest_name TEXT DEFAULT NULL,
  guest_score INTEGER DEFAULT NULL,
  status TEXT NOT NULL DEFAULT 'waiting', -- 'waiting' | 'playing' | 'finished'
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.duels ADD COLUMN IF NOT EXISTS seed INTEGER NOT NULL DEFAULT 12345;
ALTER TABLE public.duels ADD COLUMN IF NOT EXISTS host_score INTEGER DEFAULT NULL;
ALTER TABLE public.duels ADD COLUMN IF NOT EXISTS guest_score INTEGER DEFAULT NULL;
ALTER TABLE public.duels ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE INDEX IF NOT EXISTS idx_duels_room_code ON public.duels (room_code);

-- 4. ستون‌های گزارش و وضعیت در جدول سؤالات (questions) + جدول گزارش‌ها (question_reports)
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'questions') THEN
    ALTER TABLE public.questions ADD COLUMN IF NOT EXISTS reported_count INTEGER NOT NULL DEFAULT 0;
    ALTER TABLE public.questions ADD COLUMN IF NOT EXISTS status TEXT NOT NULL DEFAULT 'approved';
    ALTER TABLE public.questions ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
  END IF;
END $$;

CREATE TABLE IF NOT EXISTS public.question_reports (
  id BIGSERIAL PRIMARY KEY,
  question_id TEXT NOT NULL,
  question_text TEXT,
  topic TEXT,
  reason TEXT NOT NULL DEFAULT 'اشتباه در سؤال یا پاسخ',
  player_id TEXT,
  status TEXT NOT NULL DEFAULT 'pending', -- 'pending' | 'resolved' | 'dismissed'
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_question_reports_status ON public.question_reports (status, created_at DESC);

-- 5. تابع RPC: hk_join (ثبت نتیجه مسابقه آنلاین با جلوگیری از ثبت تکراری و اعطای جایزه یک‌باره)
CREATE OR REPLACE FUNCTION public.hk_join(
  p_mode TEXT,
  p_period_key TEXT,
  p_player_id TEXT,
  p_username TEXT,
  p_score INTEGER,
  p_correct INTEGER DEFAULT 0,
  p_total INTEGER DEFAULT 0,
  p_avg_sec NUMERIC DEFAULT 0
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_exists BOOLEAN;
  v_reward INTEGER := 0;
  v_rank INTEGER := 1;
BEGIN
  SELECT EXISTS(
    SELECT 1 FROM public.hk_results
    WHERE mode = p_mode AND period_key = p_period_key AND player_id = p_player_id
  ) INTO v_exists;

  IF v_exists THEN
    SELECT COUNT(*) + 1 INTO v_rank
    FROM public.hk_results
    WHERE mode = p_mode AND period_key = p_period_key
      AND score > (
        SELECT score FROM public.hk_results
        WHERE mode = p_mode AND period_key = p_period_key AND player_id = p_player_id
        LIMIT 1
      );
    RETURN jsonb_build_object(
      'accepted', false,
      'duplicate', true,
      'reward_coins', 0,
      'rank', v_rank,
      'message', 'نتیجه شما در این دوره قبلاً ثبت شده است.'
    );
  END IF;

  -- محاسبه پاداش یک‌باره (۳۰ یا ۶۰ سکه برای لیگ هفتگی و جام‌ها)
  IF p_mode = 'weekly_league' THEN
    v_reward := CASE WHEN p_correct >= 14 OR p_score >= 180 THEN 60 ELSE 30 END;
  ELSIF p_mode = 'weekend_speed' THEN
    v_reward := CASE WHEN p_correct >= 4 THEN 60 ELSE 30 END;
  ELSE
    v_reward := CASE WHEN p_correct >= 7 THEN 60 ELSE 30 END;
  END IF;

  INSERT INTO public.hk_results (
    mode, period_key, player_id, username, score, correct_count, total_questions, avg_speed_sec, reward_coins
  ) VALUES (
    p_mode, p_period_key, p_player_id, COALESCE(NULLIF(TRIM(p_username), ''), 'بازیکن'),
    GREATEST(0, p_score), GREATEST(0, p_correct), GREATEST(0, p_total), COALESCE(p_avg_sec, 0), v_reward
  );

  SELECT COUNT(*) + 1 INTO v_rank
  FROM public.hk_results
  WHERE mode = p_mode AND period_key = p_period_key AND score > GREATEST(0, p_score);

  RETURN jsonb_build_object(
    'accepted', true,
    'duplicate', false,
    'reward_coins', v_reward,
    'rank', v_rank,
    'message', 'نتیجه با موفقیت ثبت شد!'
  );
END;
$$;

-- 6. تابع RPC: hk_report (گزارش سؤال اشتباه توسط بازیکن)
CREATE OR REPLACE FUNCTION public.hk_report(
  p_question_id TEXT,
  p_question_text TEXT DEFAULT '',
  p_topic TEXT DEFAULT '',
  p_reason TEXT DEFAULT 'اشتباه در سؤال یا پاسخ',
  p_player_id TEXT DEFAULT ''
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.question_reports (question_id, question_text, topic, reason, player_id, status)
  VALUES (
    COALESCE(p_question_id, 'unknown'),
    LEFT(COALESCE(p_question_text, ''), 500),
    COALESCE(p_topic, ''),
    COALESCE(NULLIF(TRIM(p_reason), ''), 'اشتباه در سؤال یا پاسخ'),
    COALESCE(p_player_id, ''),
    'pending'
  );

  -- اگر سؤال در جدول questions وجود داشته باشد، شمارنده گزارش آن را افزایش بده
  IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'questions') THEN
    BEGIN
      UPDATE public.questions
      SET reported_count = COALESCE(reported_count, 0) + 1,
          status = 'pending',
          updated_at = NOW()
      WHERE id::text = p_question_id;
    EXCEPTION WHEN OTHERS THEN
      -- نادیده گرفتن خطا در صورت عدم تطابق نوع شناسه
      NULL;
    END;
  END IF;

  RETURN jsonb_build_object('ok', true, 'message', 'گزارش شما با موفقیت ثبت شد.');
END;
$$;

-- 7. مجوزهای دسترسی و RLS (Row Level Security)
ALTER TABLE public.players ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hk_results ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.duels ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.question_reports ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  -- players policies
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'players' AND policyname = 'hk_players_select') THEN
    CREATE POLICY hk_players_select ON public.players FOR SELECT USING (true);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'players' AND policyname = 'hk_players_insert') THEN
    CREATE POLICY hk_players_insert ON public.players FOR INSERT WITH CHECK (true);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'players' AND policyname = 'hk_players_update') THEN
    CREATE POLICY hk_players_update ON public.players FOR UPDATE USING (true) WITH CHECK (true);
  END IF;

  -- hk_results policies
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'hk_results' AND policyname = 'hk_results_select') THEN
    CREATE POLICY hk_results_select ON public.hk_results FOR SELECT USING (true);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'hk_results' AND policyname = 'hk_results_insert') THEN
    CREATE POLICY hk_results_insert ON public.hk_results FOR INSERT WITH CHECK (true);
  END IF;

  -- duels policies
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'duels' AND policyname = 'hk_duels_select') THEN
    CREATE POLICY hk_duels_select ON public.duels FOR SELECT USING (true);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'duels' AND policyname = 'hk_duels_insert') THEN
    CREATE POLICY hk_duels_insert ON public.duels FOR INSERT WITH CHECK (true);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'duels' AND policyname = 'hk_duels_update') THEN
    CREATE POLICY hk_duels_update ON public.duels FOR UPDATE USING (true) WITH CHECK (true);
  END IF;

  -- question_reports policies
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'question_reports' AND policyname = 'hk_reports_select') THEN
    CREATE POLICY hk_reports_select ON public.question_reports FOR SELECT USING (true);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'question_reports' AND policyname = 'hk_reports_insert') THEN
    CREATE POLICY hk_reports_insert ON public.question_reports FOR INSERT WITH CHECK (true);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'question_reports' AND policyname = 'hk_reports_update') THEN
    CREATE POLICY hk_reports_update ON public.question_reports FOR UPDATE USING (true) WITH CHECK (true);
  END IF;
END $$;

GRANT USAGE ON SCHEMA public TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON public.players TO anon, authenticated;
GRANT SELECT, INSERT ON public.hk_results TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON public.duels TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON public.question_reports TO anon, authenticated;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.hk_join(TEXT, TEXT, TEXT, TEXT, INTEGER, INTEGER, INTEGER, NUMERIC) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.hk_report(TEXT, TEXT, TEXT, TEXT, TEXT) TO anon, authenticated;
