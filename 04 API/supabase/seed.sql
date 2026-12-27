-- Local and demo seed data only. Never pushed to production (`supabase db push` does not run seed).
-- Generated asset checksums/sizes match 04 API/seed-assets/ (regenerate via scripts/api/seed_assets.sh --write-seed).

-- Remote config defaults (platform: ios)
insert into public.remote_config (platform, key, value)
values
  ('ios', 'minimum_supported_version', '"1.0.0"'::jsonb),
  ('ios', 'ttl_seconds', '3600'::jsonb),
  ('ios', 'features', '{"contentPacks": true, "parentInsights": true}'::jsonb),
  ('ios', 'games', '{"find_a_pair": {"enabled": true}, "bubbleGarden": {"enabled": true}}'::jsonb)
on conflict (platform, key) do update set
  value = excluded.value,
  updated_at = now();

-- Content packs
insert into public.content_packs (id, game, tier, unlock, product_ids, title, sort, published)
values
  ('starter', 'find_a_pair', 'free', '{"type": "none"}'::jsonb, null, '{"de": "Tiere (Starter)", "en": "Animals (Starter)", "es": "Animales (inicial)", "fr": "Animaux (début)", "pt": "Animais (inicial)", "ru": "Животные (базовый)"}'::jsonb, 1, true),
  ('garden-friends', 'find_a_pair', 'free', '{"type": "levelsCompleted", "value": 5}'::jsonb, null, '{"de": "Gartenfreunde", "en": "Garden Friends", "es": "Amigos del jardín", "fr": "Amis du jardin", "pt": "Amigos do jardim", "ru": "Друзья сада"}'::jsonb, 2, true),
  ('ocean-premium', 'find_a_pair', 'premium', '{"type": "none"}'::jsonb, array['kidsgames.premium.monthly', 'kidsgames.premium.yearly']::text[], '{"de": "Ozean", "en": "Ocean", "es": "Océano", "fr": "Océan", "pt": "Oceano", "ru": "Океан"}'::jsonb, 3, true)
on conflict (id) do update set
  game = excluded.game,
  tier = excluded.tier,
  unlock = excluded.unlock,
  product_ids = excluded.product_ids,
  title = excluded.title,
  sort = excluded.sort,
  published = excluded.published;

-- Current pack versions
insert into public.pack_versions (pack_id, version, is_current)
values
  ('starter', 1, true),
  ('garden-friends', 1, true),
  ('ocean-premium', 1, true)
on conflict (pack_id, version) do update set
  is_current = excluded.is_current;

-- Pack assets (sha256 and size_bytes computed from 04 API/seed-assets/)
insert into public.pack_assets (pack_id, version, asset_id, storage_path, sha256, size_bytes, accessibility_label)
values
  ('starter', 1, 'bear', 'starter/1/bear.png', '843c6d1db7dcd0b540d98002cecea6afcd38930a5f77d7942000ad5459f1a55d', 531, '{"de": "Freundlicher Braunbär", "en": "Friendly brown bear", "es": "Oso marrón amable", "fr": "Ours brun amical", "pt": "Urso marrom amigável", "ru": "Добрый бурый медведь"}'::jsonb),
  ('starter', 1, 'rabbit', 'starter/1/rabbit.png', 'ca982dc4776fab53045ef50fb292356b6de14a5b6781f3268e1aed8641c37d02', 665, '{"de": "Weiches Häschen", "en": "Soft bunny", "es": "Conejito suave", "fr": "Petit lapin doux", "pt": "Coelhinho macio", "ru": "Мягкий зайчик"}'::jsonb),
  ('starter', 1, 'fox', 'starter/1/fox.png', 'bbefab78189ec7d0d99ae2c5745bf55e9ad5786c5f446e73baa0e255f0238250', 546, '{"de": "Oranger Fuchs", "en": "Orange fox", "es": "Zorro naranja", "fr": "Renard roux", "pt": "Raposa laranja", "ru": "Рыжая лисичка"}'::jsonb),
  ('starter', 1, 'owl', 'starter/1/owl.png', 'dcfba46cb3f767bc68c43f891b9541f4bfd89eef615bf312f58d8e9495e87aa9', 392, '{"de": "Ruhige Eule", "en": "Calm owl", "es": "Búho tranquilo", "fr": "Hibou calme", "pt": "Coruja tranquila", "ru": "Спокойная сова"}'::jsonb),
  ('garden-friends', 1, 'tulip', 'garden-friends/1/tulip.png', '565fbfb6fa8878cda0a1394f375fe3c4456a604b894ff92908491285e2950096', 546, '{"de": "Rosa Tulpe", "en": "Pink tulip", "es": "Tulipán rosa", "fr": "Tulipe rose", "pt": "Tulipa rosa", "ru": "Розовый тюльпан"}'::jsonb),
  ('garden-friends', 1, 'daisy', 'garden-friends/1/daisy.png', 'ef8c6c8f37759757232dd490ee6ed956e516b97ba03b40bf24775b780e4ecea7', 530, '{"de": "Weißes Gänseblümchen", "en": "White daisy", "es": "Margarita blanca", "fr": "Marguerite blanche", "pt": "Margarida branca", "ru": "Белая ромашка"}'::jsonb),
  ('garden-friends', 1, 'ladybug', 'garden-friends/1/ladybug.png', '3cffa16ea40f3d9ea62241604391c57655cffa85b5d3f024e73297d1570476a5', 530, '{"de": "Marienkäfer", "en": "Ladybug", "es": "Mariquita", "fr": "Coccinelle", "pt": "Joaninha", "ru": "Божья коровка"}'::jsonb),
  ('garden-friends', 1, 'bee', 'garden-friends/1/bee.png', '1bea541a151afff3081531da962e75b2b82ff35c6ac959b9e86367284c2ae36f', 665, '{"de": "Freundliche Biene", "en": "Gentle bee", "es": "Abeja amable", "fr": "Abeille douce", "pt": "Abelha gentil", "ru": "Добрая пчёлка"}'::jsonb),
  ('garden-friends', 1, 'butterfly', 'garden-friends/1/butterfly.png', 'eebd1efdb554e0884ee55160c9dcf07a53b72dfe09dbe65edfe4b24ff27c7f0f', 665, '{"de": "Blauer Schmetterling", "en": "Blue butterfly", "es": "Mariposa azul", "fr": "Papillon bleu", "pt": "Borboleta azul", "ru": "Голубая бабочка"}'::jsonb),
  ('garden-friends', 1, 'snail', 'garden-friends/1/snail.png', '9e0767ea70998085386d82a45a3547410f2427478730fd0f5f112e237a42c59a', 531, '{"de": "Kleine Schnecke", "en": "Little snail", "es": "Caracol pequeño", "fr": "Petit escargot", "pt": "Caracol pequeno", "ru": "Маленькая улитка"}'::jsonb),
  ('garden-friends', 1, 'clover', 'garden-friends/1/clover.png', 'dc8909f7f74794fcdb53f4e112345bd83ead038f900f36364264d8d340c14a28', 392, '{"de": "Grüner Klee", "en": "Green clover", "es": "Trébol verde", "fr": "Trèfle vert", "pt": "Trevo verde", "ru": "Зелёный клевер"}'::jsonb),
  ('garden-friends', 1, 'sunflower', 'garden-friends/1/sunflower.png', '5db2ff2fc22cf5b6d6ea906dfe908e6ef760b2767788d860aefe3c2a47f711b7', 530, '{"de": "Warme Sonnenblume", "en": "Warm sunflower", "es": "Girasol cálido", "fr": "Tournesol lumineux", "pt": "Girassol alegre", "ru": "Тёплый подсолнух"}'::jsonb),
  ('ocean-premium', 1, 'whale', 'ocean-premium/1/whale.png', '605b91ba586fd499e571cbe91f6b81dd951a39bca3dcd6fd7470e8993097129d', 530, '{"de": "Blauwal", "en": "Blue whale", "es": "Ballena azul", "fr": "Baleine bleue", "pt": "Baleia azul", "ru": "Синий кит"}'::jsonb),
  ('ocean-premium', 1, 'dolphin', 'ocean-premium/1/dolphin.png', '3ab8e8e055156ff3944c3eb0b19b6f31346fea97a455a4489d74e4b47effb396', 665, '{"de": "Verspielter Delfin", "en": "Playful dolphin", "es": "Delfín juguetón", "fr": "Dauphin joueur", "pt": "Golfinho brincalhão", "ru": "Игривый дельфин"}'::jsonb),
  ('ocean-premium', 1, 'turtle', 'ocean-premium/1/turtle.png', '2a9662a4a34f409b0318e02562ee2e799287a9107e1889ea329b72bcd45a65b1', 392, '{"de": "Meeresschildkröte", "en": "Sea turtle", "es": "Tortuga marina", "fr": "Tortue de mer", "pt": "Tartaruga marinha", "ru": "Морская черепаха"}'::jsonb),
  ('ocean-premium', 1, 'octopus', 'ocean-premium/1/octopus.png', 'b2328581ec851e47ab075ca0fc5b9008dd1dace2ed1fabd55fbc040951614f3f', 530, '{"de": "Niedlicher Oktopus", "en": "Cute octopus", "es": "Pulpo simpático", "fr": "Pieuvre mignonne", "pt": "Polvo simpático", "ru": "Милый осьминог"}'::jsonb),
  ('ocean-premium', 1, 'starfish', 'ocean-premium/1/starfish.png', 'c001817c16d07cf785e4adabeff5615a6b473b17fa06c2486c11e92071a7248e', 665, '{"de": "Seestern", "en": "Starfish", "es": "Estrella de mar", "fr": "Étoile de mer", "pt": "Estrela-do-mar", "ru": "Морская звезда"}'::jsonb),
  ('ocean-premium', 1, 'crab', 'ocean-premium/1/crab.png', 'a826a04e8cc90c6a904d12ff089aad6fb6f6de9226faf5a68e45b571438bd71f', 392, '{"de": "Rote Krabbe", "en": "Red crab", "es": "Cangrejo rojo", "fr": "Crabe rouge", "pt": "Caranguejo vermelho", "ru": "Красный краб"}'::jsonb),
  ('ocean-premium', 1, 'seahorse', 'ocean-premium/1/seahorse.png', '5840baa767ec66dcd0a39dc890466877cf3591c4b3d8f4253014e8d693bcbb99', 546, '{"de": "Seepferdchen", "en": "Seahorse", "es": "Caballito de mar", "fr": "Hippocampe", "pt": "Cavalo-marinho", "ru": "Морской конёк"}'::jsonb),
  ('ocean-premium', 1, 'shell', 'ocean-premium/1/shell.png', 'a125a6fac5cafd1728d4041e900b37e345d0532bb47bf25a7cce845f5c811785', 546, '{"de": "Perlmuttermuschel", "en": "Pearl shell", "es": "Concha de nácar", "fr": "Coquillage nacré", "pt": "Concha perolada", "ru": "Перламутровая ракушка"}'::jsonb)
on conflict (pack_id, version, asset_id) do update set
  storage_path = excluded.storage_path,
  sha256 = excluded.sha256,
  size_bytes = excluded.size_bytes,
  accessibility_label = excluded.accessibility_label;

-- ~300 synthetic insight submissions for the current ISO week (150 activeDays + 150 findAPairLevels)
-- Deterministic UUIDs keep repeated resets reproducible.
insert into public.insight_submissions (week, metric, bin, nonce, received_on)
select
  to_char(current_date, 'IYYY-"W"IW'),
  'activeDays',
  case
    when g <= 18 then '0'
    when g <= 54 then '1-2'
    when g <= 114 then '3-4'
    else '5-7'
  end,
  md5('kg-seed-activeDays-' || g::text)::uuid,
  current_date
from generate_series(1, 150) as g
on conflict (nonce, metric) do nothing;

insert into public.insight_submissions (week, metric, bin, nonce, received_on)
select
  to_char(current_date, 'IYYY-"W"IW'),
  'findAPairLevels',
  case
    when g <= 15 then '0'
    when g <= 45 then '1-2'
    when g <= 96 then '3-5'
    when g <= 132 then '6-10'
    else '11+'
  end,
  md5('kg-seed-findAPairLevels-' || g::text)::uuid,
  current_date
from generate_series(1, 150) as g
on conflict (nonce, metric) do nothing;
