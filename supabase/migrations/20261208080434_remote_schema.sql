SET local check_function_bodies = off;

CREATE TABLE "public"."telegram_game_scores" (
  "id"         bigint                   GENERATED ALWAYS AS IDENTITY NOT NULL,
  "created_at" timestamp with time zone NOT NULL DEFAULT now(),
  "user_id"    bigint                   NOT NULL,
  "username"   text,
  "first_name" text,
  "game_key"   text                     NOT NULL,
  "score"      integer                  NOT NULL,
  CONSTRAINT "telegram_game_scores_pkey" PRIMARY KEY (id),
  CONSTRAINT "telegram_game_scores_score_check" CHECK ((score >= 0)),
  CONSTRAINT "ux_telegram_game_scores_user_game" UNIQUE (user_id, game_key)
);

ALTER TABLE "public"."telegram_game_scores"
  ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."telegram_launches" (
  "id"            bigint                   GENERATED ALWAYS AS IDENTITY NOT NULL,
  "created_at"    timestamp with time zone NOT NULL DEFAULT now(),
  "user_id"       bigint                   NOT NULL,
  "username"      text,
  "first_name"    text,
  "last_name"     text,
  "language_code" text,
  "is_premium"    boolean,
  "is_bot"        boolean,
  "app_path"      text,
  "app_url"       text,
  "platform"      text,
  "launch_source" text,
  CONSTRAINT "telegram_launches_pkey" PRIMARY KEY (id)
);

ALTER TABLE "public"."telegram_launches"
  ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION public.upsert_game_score_if_better (
  p_user_id    bigint,
  p_username   text,
  p_first_name text,
  p_game_key   text,
  p_score      integer,
  p_created_at timestamp with time zone DEFAULT now()
)
  RETURNS void
  LANGUAGE sql
  SECURITY DEFINER
  SET search_path TO 'public'
  AS $function$
  insert into public.telegram_game_scores (
    user_id,
    username,
    first_name,
    game_key,
    score,
    created_at
  )
  values (
    p_user_id,
    p_username,
    p_first_name,
    p_game_key,
    p_score,
    coalesce(p_created_at, now())
  )
  on conflict (user_id, game_key) do update
  set username = excluded.username,
      first_name = excluded.first_name,
      score = excluded.score,
      created_at = excluded.created_at
  where excluded.score > public.telegram_game_scores.score;
$function$;

CREATE INDEX idx_telegram_game_scores_game_created ON public.telegram_game_scores USING btree (game_key, created_at DESC);

CREATE INDEX idx_telegram_game_scores_game_score ON public.telegram_game_scores USING btree (game_key, score DESC, created_at);

CREATE INDEX idx_telegram_game_scores_user_game ON public.telegram_game_scores USING btree (user_id, game_key, score DESC);

CREATE INDEX idx_telegram_launches_created_at ON public.telegram_launches USING btree (created_at DESC);

CREATE INDEX idx_telegram_launches_user_id ON public.telegram_launches USING btree (user_id);

CREATE UNIQUE INDEX ux_telegram_launches_user_id ON public.telegram_launches USING btree (user_id);

CREATE POLICY "Allow anon insert telegram launches" ON "public"."telegram_launches"
  FOR INSERT
  TO "anon"
  WITH CHECK (true);

GRANT EXECUTE ON FUNCTION "public"."upsert_game_score_if_better"(bigint, text, text, text, integer, timestamp WITH time zone) TO PUBLIC, "anon", "authenticated";

REVOKE ALL ON FUNCTION "public"."upsert_game_score_if_better"(bigint, text, text, text, integer, timestamp WITH time zone) FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."upsert_game_score_if_better"(bigint, text, text, text, integer, timestamp WITH time zone) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."upsert_game_score_if_better"(bigint, text, text, text, integer, timestamp WITH time zone) TO "service_role";

REVOKE ALL ON SEQUENCE "public"."telegram_game_scores_id_seq" FROM "anon";

GRANT SELECT, UPDATE, USAGE ON SEQUENCE "public"."telegram_game_scores_id_seq" TO "anon";

REVOKE ALL ON SEQUENCE "public"."telegram_game_scores_id_seq" FROM "authenticated";

GRANT SELECT, UPDATE, USAGE ON SEQUENCE "public"."telegram_game_scores_id_seq" TO "authenticated";

REVOKE ALL ON SEQUENCE "public"."telegram_game_scores_id_seq" FROM "postgres";

GRANT SELECT, UPDATE, USAGE ON SEQUENCE "public"."telegram_game_scores_id_seq" TO "postgres";

REVOKE ALL ON SEQUENCE "public"."telegram_game_scores_id_seq" FROM "service_role";

GRANT SELECT, UPDATE, USAGE ON SEQUENCE "public"."telegram_game_scores_id_seq" TO "service_role";

REVOKE ALL ON SEQUENCE "public"."telegram_launches_id_seq" FROM "anon";

GRANT SELECT, UPDATE, USAGE ON SEQUENCE "public"."telegram_launches_id_seq" TO "anon";

REVOKE ALL ON SEQUENCE "public"."telegram_launches_id_seq" FROM "authenticated";

GRANT SELECT, UPDATE, USAGE ON SEQUENCE "public"."telegram_launches_id_seq" TO "authenticated";

REVOKE ALL ON SEQUENCE "public"."telegram_launches_id_seq" FROM "postgres";

GRANT SELECT, UPDATE, USAGE ON SEQUENCE "public"."telegram_launches_id_seq" TO "postgres";

REVOKE ALL ON SEQUENCE "public"."telegram_launches_id_seq" FROM "service_role";

GRANT SELECT, UPDATE, USAGE ON SEQUENCE "public"."telegram_launches_id_seq" TO "service_role";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."telegram_game_scores" TO "anon", "authenticated";

REVOKE ALL ON TABLE "public"."telegram_game_scores" FROM "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."telegram_game_scores" TO "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."telegram_game_scores" TO "service_role";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."telegram_launches" TO "anon", "authenticated";

REVOKE ALL ON TABLE "public"."telegram_launches" FROM "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."telegram_launches" TO "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."telegram_launches" TO "service_role";
