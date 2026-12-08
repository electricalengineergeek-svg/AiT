CREATE TABLE public.telegram_game_seasons (
  id text PRIMARY KEY,
  game_key text NOT NULL,
  name text NOT NULL,
  starts_at timestamptz NOT NULL DEFAULT now(),
  is_active boolean NOT NULL DEFAULT false
);

CREATE UNIQUE INDEX ux_telegram_game_seasons_active_game
  ON public.telegram_game_seasons (game_key)
  WHERE is_active;

ALTER TABLE public.telegram_game_scores
  ADD COLUMN season_id text;

INSERT INTO public.telegram_game_seasons (id, game_key, name, starts_at, is_active)
SELECT
  'legacy-' || game_key,
  game_key,
  'Результати до сезонів',
  min(created_at),
  true
FROM public.telegram_game_scores
GROUP BY game_key
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.telegram_game_seasons (id, game_key, name, starts_at, is_active)
VALUES (
  'legacy-flappy_car',
  'flappy_car',
  'Результати до сезонів',
  now(),
  true
)
ON CONFLICT (id) DO NOTHING;

UPDATE public.telegram_game_scores
SET season_id = 'legacy-' || game_key
WHERE season_id IS NULL;

ALTER TABLE public.telegram_game_scores
  ALTER COLUMN season_id SET NOT NULL;

ALTER TABLE public.telegram_game_scores
  DROP CONSTRAINT ux_telegram_game_scores_user_game;

ALTER TABLE public.telegram_game_scores
  ADD CONSTRAINT fk_telegram_game_scores_season
    FOREIGN KEY (season_id) REFERENCES public.telegram_game_seasons (id),
  ADD CONSTRAINT ux_telegram_game_scores_season_user_game
    UNIQUE (season_id, user_id, game_key);

DROP INDEX public.idx_telegram_game_scores_game_created;
DROP INDEX public.idx_telegram_game_scores_game_score;
DROP INDEX public.idx_telegram_game_scores_user_game;

CREATE INDEX idx_telegram_game_scores_season_created
  ON public.telegram_game_scores (game_key, season_id, created_at DESC);

CREATE INDEX idx_telegram_game_scores_season_score
  ON public.telegram_game_scores (game_key, season_id, score DESC, created_at ASC);

CREATE INDEX idx_telegram_game_scores_season_user
  ON public.telegram_game_scores (user_id, game_key, season_id, score DESC);

ALTER TABLE public.telegram_game_seasons ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Allow anon insert telegram launches"
  ON public.telegram_launches;

CREATE OR REPLACE FUNCTION public.upsert_game_score_if_better(
  p_user_id bigint,
  p_username text,
  p_first_name text,
  p_game_key text,
  p_season_id text,
  p_score integer,
  p_created_at timestamptz DEFAULT now()
)
RETURNS void
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $function$
  INSERT INTO public.telegram_game_scores (
    user_id,
    username,
    first_name,
    game_key,
    season_id,
    score,
    created_at
  )
  VALUES (
    p_user_id,
    p_username,
    p_first_name,
    p_game_key,
    p_season_id,
    p_score,
    coalesce(p_created_at, now())
  )
  ON CONFLICT (season_id, user_id, game_key) DO UPDATE
  SET username = excluded.username,
      first_name = excluded.first_name,
      score = excluded.score,
      created_at = excluded.created_at
  WHERE excluded.score > public.telegram_game_scores.score;
$function$;

CREATE OR REPLACE FUNCTION public.upsert_game_score_if_better(
  p_user_id bigint,
  p_username text,
  p_first_name text,
  p_game_key text,
  p_score integer,
  p_created_at timestamptz DEFAULT now()
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $function$
DECLARE
  v_season_id text;
BEGIN
  SELECT id
  INTO v_season_id
  FROM public.telegram_game_seasons
  WHERE game_key = p_game_key AND is_active;

  IF v_season_id IS NULL THEN
    RAISE EXCEPTION 'No active season for game_key %', p_game_key;
  END IF;

  PERFORM public.upsert_game_score_if_better(
    p_user_id,
    p_username,
    p_first_name,
    p_game_key,
    v_season_id,
    p_score,
    p_created_at
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.upsert_game_score_if_better(
  bigint, text, text, text, text, integer, timestamptz
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.upsert_game_score_if_better(
  bigint, text, text, text, text, integer, timestamptz
) TO service_role;

REVOKE ALL ON FUNCTION public.upsert_game_score_if_better(
  bigint, text, text, text, integer, timestamptz
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.upsert_game_score_if_better(
  bigint, text, text, text, integer, timestamptz
) TO service_role;
