UPDATE public.telegram_game_seasons
SET is_active = false
WHERE game_key = 'flappy_car' AND is_active;

INSERT INTO public.telegram_game_seasons (id, game_key, name, starts_at, is_active)
VALUES (
  'flappy-car-2026-12-10',
  'flappy_car',
  'Flappy Car — 3-й Сезон',
  now(),
  true
);
