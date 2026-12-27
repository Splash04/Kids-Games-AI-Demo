#!/usr/bin/env bash
# seed_assets.sh — generate deterministic placeholder PNGs for local/demo content packs,
# update pack_assets sha256/size_bytes metadata in seed.sql if requested, and upload to
# the local Supabase Storage bucket `content-packs` when the local stack is running.
#
# Usage: scripts/api/seed_assets.sh [--generate-only | --write-seed | --upload-only | --remote]
#
# Modes:
#   --remote         upload ONLY pack PNG assets from 04 API/seed-assets/ to the hosted Supabase
#                    project's `content-packs` bucket (uses SUPABASE_URL + SUPABASE_SERVICE_ROLE_KEY
#                    or resolves the service key via SUPABASE_PROJECT_REF/SUPABASE_ACCESS_TOKEN).
#                    Never writes seed.sql or synthetic insight rows to hosted databases.
#
# Exit: 0 ok · 1 upload or generation failure · 2 setup error

set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(git -C "$here" rev-parse --show-toplevel 2>/dev/null) \
  || root=$(git -C "$PWD" rev-parse --show-toplevel 2>/dev/null) \
  || root="$(cd "$here/../.." && pwd)"

api_dir="$root/04 API"
assets_dir="$api_dir/seed-assets"
seed_sql="$api_dir/supabase/seed.sql"

mode="all"
case "${1:-}" in
  "") ;;
  --generate-only) mode="generate" ;;
  --write-seed)    mode="write-seed" ;;
  --upload-only)   mode="upload" ;;
  --remote)        mode="remote" ;;
  -h|--help)       grep '^#' "$0" | sed '1d; s/^# \{0,1\}//'; exit 0 ;;
  *) echo "VERDICT: SETUP ERROR (unknown flag '$1')" >&2; exit 2 ;;
esac

resolve_bin() {
  local name="$1"
  if command -v "$name" >/dev/null 2>&1; then
    command -v "$name"
    return 0
  fi
  if command -v mise >/dev/null 2>&1; then
    local p
    if p=$(mise which "$name" 2>/dev/null) && [ -n "$p" ] && [ -x "$p" ]; then
      printf '%s\n' "$p"
      return 0
    fi
  fi
  return 1
}

python_bin=$(resolve_bin python3) || {
  echo "VERDICT: SETUP ERROR (python3 missing)" >&2
  exit 2
}

if [ "$mode" = "all" ] || [ "$mode" = "generate" ] || [ "$mode" = "write-seed" ]; then
  "$python_bin" - "$assets_dir" "$seed_sql" "$mode" <<'PY'
import hashlib
import json
import os
import struct
import sys
import zlib
from pathlib import Path

assets_dir = Path(sys.argv[1])
seed_sql = Path(sys.argv[2])
mode = sys.argv[3]

# Soft sensory-safe pastel palette (no neon, no harsh contrast).
PACKS = [
    {
        "id": "starter",
        "game": "find_a_pair",
        "tier": "free",
        "unlock": {"type": "none"},
        "product_ids": None,
        "sort": 1,
        "thumb_color": (232, 244, 236),
        "thumb_fg": (94, 158, 122),
        "title": {
            "ru": "Животные (базовый)",
            "en": "Animals (Starter)",
            "es": "Animales (inicial)",
            "fr": "Animaux (début)",
            "de": "Tiere (Starter)",
            "pt": "Animais (inicial)",
        },
        "assets": [
            ("bear", "circle", (214, 189, 165), (138, 102, 72), {
                "ru": "Добрый бурый медведь",
                "en": "Friendly brown bear",
                "es": "Oso marrón amable",
                "fr": "Ours brun amical",
                "de": "Freundlicher Braunbär",
                "pt": "Urso marrom amigável",
            }),
            ("rabbit", "diamond", (236, 232, 242), (146, 134, 173), {
                "ru": "Мягкий зайчик",
                "en": "Soft bunny",
                "es": "Conejito suave",
                "fr": "Petit lapin doux",
                "de": "Weiches Häschen",
                "pt": "Coelhinho macio",
            }),
            ("fox", "triangle", (247, 224, 206), (204, 122, 78), {
                "ru": "Рыжая лисичка",
                "en": "Orange fox",
                "es": "Zorro naranja",
                "fr": "Renard roux",
                "de": "Oranger Fuchs",
                "pt": "Raposa laranja",
            }),
            ("owl", "square", (228, 233, 240), (105, 126, 156), {
                "ru": "Спокойная сова",
                "en": "Calm owl",
                "es": "Búho tranquilo",
                "fr": "Hibou calme",
                "de": "Ruhige Eule",
                "pt": "Coruja tranquila",
            }),
        ],
    },
    {
        "id": "garden-friends",
        "game": "find_a_pair",
        "tier": "free",
        "unlock": {"type": "levelsCompleted", "value": 5},
        "product_ids": None,
        "sort": 2,
        "thumb_color": (245, 241, 225),
        "thumb_fg": (132, 168, 99),
        "title": {
            "ru": "Друзья сада",
            "en": "Garden Friends",
            "es": "Amigos del jardín",
            "fr": "Amis du jardin",
            "de": "Gartenfreunde",
            "pt": "Amigos do jardim",
        },
        "assets": [
            ("tulip", "triangle", (247, 229, 234), (199, 108, 132), {
                "ru": "Розовый тюльпан",
                "en": "Pink tulip",
                "es": "Tulipán rosa",
                "fr": "Tulipe rose",
                "de": "Rosa Tulpe",
                "pt": "Tulipa rosa",
            }),
            ("daisy", "circle", (249, 246, 226), (212, 178, 76), {
                "ru": "Белая ромашка",
                "en": "White daisy",
                "es": "Margarita blanca",
                "fr": "Marguerite blanche",
                "de": "Weißes Gänseblümchen",
                "pt": "Margarida branca",
            }),
            ("ladybug", "circle", (247, 226, 222), (189, 92, 82), {
                "ru": "Божья коровка",
                "en": "Ladybug",
                "es": "Mariquita",
                "fr": "Coccinelle",
                "de": "Marienkäfer",
                "pt": "Joaninha",
            }),
            ("bee", "diamond", (248, 241, 212), (191, 152, 61), {
                "ru": "Добрая пчёлка",
                "en": "Gentle bee",
                "es": "Abeja amable",
                "fr": "Abeille douce",
                "de": "Freundliche Biene",
                "pt": "Abelha gentil",
            }),
            ("butterfly", "diamond", (226, 238, 245), (104, 152, 189), {
                "ru": "Голубая бабочка",
                "en": "Blue butterfly",
                "es": "Mariposa azul",
                "fr": "Papillon bleu",
                "de": "Blauer Schmetterling",
                "pt": "Borboleta azul",
            }),
            ("snail", "circle", (236, 229, 214), (156, 134, 101), {
                "ru": "Маленькая улитка",
                "en": "Little snail",
                "es": "Caracol pequeño",
                "fr": "Petit escargot",
                "de": "Kleine Schnecke",
                "pt": "Caracol pequeno",
            }),
            ("clover", "square", (224, 240, 226), (92, 148, 104), {
                "ru": "Зелёный клевер",
                "en": "Green clover",
                "es": "Trébol verde",
                "fr": "Trèfle vert",
                "de": "Grüner Klee",
                "pt": "Trevo verde",
            }),
            ("sunflower", "circle", (249, 240, 209), (196, 142, 54), {
                "ru": "Тёплый подсолнух",
                "en": "Warm sunflower",
                "es": "Girasol cálido",
                "fr": "Tournesol lumineux",
                "de": "Warme Sonnenblume",
                "pt": "Girassol alegre",
            }),
        ],
    },
    {
        "id": "ocean-premium",
        "game": "find_a_pair",
        "tier": "premium",
        "unlock": {"type": "none"},
        "product_ids": ["kidsgames.premium.monthly", "kidsgames.premium.yearly"],
        "sort": 3,
        "thumb_color": (222, 239, 245),
        "thumb_fg": (76, 138, 168),
        "title": {
            "ru": "Океан",
            "en": "Ocean",
            "es": "Océano",
            "fr": "Océan",
            "de": "Ozean",
            "pt": "Oceano",
        },
        "assets": [
            ("whale", "circle", (220, 235, 245), (78, 126, 166), {
                "ru": "Синий кит",
                "en": "Blue whale",
                "es": "Ballena azul",
                "fr": "Baleine bleue",
                "de": "Blauwal",
                "pt": "Baleia azul",
            }),
            ("dolphin", "diamond", (222, 240, 242), (82, 148, 158), {
                "ru": "Игривый дельфин",
                "en": "Playful dolphin",
                "es": "Delfín juguetón",
                "fr": "Dauphin joueur",
                "de": "Verspielter Delfin",
                "pt": "Golfinho brincalhão",
            }),
            ("turtle", "square", (223, 240, 230), (88, 148, 114), {
                "ru": "Морская черепаха",
                "en": "Sea turtle",
                "es": "Tortuga marina",
                "fr": "Tortue de mer",
                "de": "Meeresschildkröte",
                "pt": "Tartaruga marinha",
            }),
            ("octopus", "circle", (238, 228, 242), (144, 108, 168), {
                "ru": "Милый осьминог",
                "en": "Cute octopus",
                "es": "Pulpo simpático",
                "fr": "Pieuvre mignonne",
                "de": "Niedlicher Oktopus",
                "pt": "Polvo simpático",
            }),
            ("starfish", "diamond", (247, 230, 217), (199, 122, 86), {
                "ru": "Морская звезда",
                "en": "Starfish",
                "es": "Estrella de mar",
                "fr": "Étoile de mer",
                "de": "Seestern",
                "pt": "Estrela-do-mar",
            }),
            ("crab", "square", (247, 226, 222), (189, 98, 86), {
                "ru": "Красный краб",
                "en": "Red crab",
                "es": "Cangrejo rojo",
                "fr": "Crabe rouge",
                "de": "Rote Krabbe",
                "pt": "Caranguejo vermelho",
            }),
            ("seahorse", "triangle", (246, 238, 214), (184, 152, 74), {
                "ru": "Морской конёк",
                "en": "Seahorse",
                "es": "Caballito de mar",
                "fr": "Hippocampe",
                "de": "Seepferdchen",
                "pt": "Cavalo-marinho",
            }),
            ("shell", "triangle", (242, 234, 226), (166, 134, 114), {
                "ru": "Перламутровая ракушка",
                "en": "Pearl shell",
                "es": "Concha de nácar",
                "fr": "Coquillage nacré",
                "de": "Perlmuttermuschel",
                "pt": "Concha perolada",
            }),
        ],
    },
]

LAUNCH_LANGS = ("ru", "en", "es", "fr", "de", "pt")


def png_chunk(chunk_type: bytes, data: bytes) -> bytes:
    crc = zlib.crc32(chunk_type + data) & 0xFFFFFFFF
    return struct.pack(">I", len(data)) + chunk_type + data + struct.pack(">I", crc)


def render_png(size: int, bg: tuple[int, int, int], fg: tuple[int, int, int], shape: str) -> bytes:
    cx = (size - 1) / 2.0
    cy = (size - 1) / 2.0
    radius = size * 0.30
    border = max(2, size // 32)
    raw = bytearray()
    for y in range(size):
        raw.append(0)  # filter type 0 (None)
        dy = y - cy
        for x in range(size):
            dx = x - cx
            in_border = x < border or y < border or x >= size - border or y >= size - border
            if shape == "circle":
                hit = (dx * dx + dy * dy) <= radius * radius
            elif shape == "square":
                hit = abs(dx) <= radius * 0.85 and abs(dy) <= radius * 0.85
            elif shape == "diamond":
                hit = (abs(dx) + abs(dy)) <= radius * 1.15
            else:  # triangle
                top = cy - radius
                bottom = cy + radius * 0.85
                if top <= y <= bottom:
                    t = (y - top) / (bottom - top)
                    hit = abs(dx) <= t * radius
                else:
                    hit = False
            if hit or in_border:
                r, g, b = fg
            else:
                r, g, b = bg
            raw.extend((r, g, b, 255))
    ihdr = struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)
    idat = zlib.compress(bytes(raw), level=9)
    return b"\x89PNG\r\n\x1a\n" + png_chunk(b"IHDR", ihdr) + png_chunk(b"IDAT", idat) + png_chunk(b"IEND", b"")


def sql_str(s: str) -> str:
    return "'" + s.replace("'", "''") + "'"


def sql_json(obj: dict) -> str:
    return sql_str(json.dumps(obj, ensure_ascii=False, sort_keys=True)) + "::jsonb"


asset_rows = []
generated_count = 0

for pack in PACKS:
    for lang in LAUNCH_LANGS:
        if lang not in pack["title"]:
            raise SystemExit(f"pack {pack['id']} missing title for language {lang}")
    pack_dir = assets_dir / pack["id"]
    ver_dir = pack_dir / "1"
    ver_dir.mkdir(parents=True, exist_ok=True)

    thumb_bytes = render_png(128, pack["thumb_color"], pack["thumb_fg"], "circle")
    (pack_dir / "thumb.png").write_bytes(thumb_bytes)
    generated_count += 1

    for asset_id, shape, bg, fg, labels in pack["assets"]:
        for lang in LAUNCH_LANGS:
            if lang not in labels:
                raise SystemExit(f"asset {pack['id']}/{asset_id} missing label for language {lang}")
        data = render_png(128, bg, fg, shape)
        path = ver_dir / f"{asset_id}.png"
        path.write_bytes(data)
        generated_count += 1
        digest = hashlib.sha256(data).hexdigest()
        storage_path = f"{pack['id']}/1/{asset_id}.png"
        asset_rows.append((pack["id"], 1, asset_id, storage_path, digest, len(data), labels))

if mode == "write-seed":
    lines = [
        "-- Local and demo seed data only. Never pushed to production (`supabase db push` does not run seed).",
        "-- Generated asset checksums/sizes match 04 API/seed-assets/ (regenerate via scripts/api/seed_assets.sh --write-seed).",
        "",
        "-- Remote config defaults (platform: ios)",
        "insert into public.remote_config (platform, key, value)",
        "values",
        "  ('ios', 'minimum_supported_version', '\"1.0.0\"'::jsonb),",
        "  ('ios', 'ttl_seconds', '3600'::jsonb),",
        "  ('ios', 'features', '{\"contentPacks\": true, \"parentInsights\": true}'::jsonb),",
        "  ('ios', 'games', '{\"find_a_pair\": {\"enabled\": true}, \"bubbleGarden\": {\"enabled\": true}}'::jsonb)",
        "on conflict (platform, key) do update set",
        "  value = excluded.value,",
        "  updated_at = now();",
        "",
        "-- Content packs",
        "insert into public.content_packs (id, game, tier, unlock, product_ids, title, sort, published)",
        "values",
    ]
    pack_vals = []
    for p in PACKS:
        pids = "null" if p["product_ids"] is None else "array[" + ", ".join(sql_str(x) for x in p["product_ids"]) + "]::text[]"
        pack_vals.append(
            f"  ({sql_str(p['id'])}, {sql_str(p['game'])}, {sql_str(p['tier'])}, {sql_json(p['unlock'])}, {pids}, {sql_json(p['title'])}, {p['sort']}, true)"
        )
    lines.append(",\n".join(pack_vals))
    lines.extend([
        "on conflict (id) do update set",
        "  game = excluded.game,",
        "  tier = excluded.tier,",
        "  unlock = excluded.unlock,",
        "  product_ids = excluded.product_ids,",
        "  title = excluded.title,",
        "  sort = excluded.sort,",
        "  published = excluded.published;",
        "",
        "-- Current pack versions",
        "insert into public.pack_versions (pack_id, version, is_current)",
        "values",
        "  ('starter', 1, true),",
        "  ('garden-friends', 1, true),",
        "  ('ocean-premium', 1, true)",
        "on conflict (pack_id, version) do update set",
        "  is_current = excluded.is_current;",
        "",
        "-- Pack assets (sha256 and size_bytes computed from 04 API/seed-assets/)",
        "insert into public.pack_assets (pack_id, version, asset_id, storage_path, sha256, size_bytes, accessibility_label)",
        "values",
    ])
    a_vals = []
    for pack_id, version, asset_id, storage_path, digest, size_bytes, labels in asset_rows:
        a_vals.append(
            f"  ({sql_str(pack_id)}, {version}, {sql_str(asset_id)}, {sql_str(storage_path)}, {sql_str(digest)}, {size_bytes}, {sql_json(labels)})"
        )
    lines.append(",\n".join(a_vals))
    lines.extend([
        "on conflict (pack_id, version, asset_id) do update set",
        "  storage_path = excluded.storage_path,",
        "  sha256 = excluded.sha256,",
        "  size_bytes = excluded.size_bytes,",
        "  accessibility_label = excluded.accessibility_label;",
        "",
        "-- ~300 synthetic insight submissions for the current ISO week (150 activeDays + 150 findAPairLevels)",
        "-- Deterministic UUIDs keep repeated resets reproducible.",
        "insert into public.insight_submissions (week, metric, bin, nonce, received_on)",
        "select",
        "  to_char(current_date, 'IYYY-\"W\"IW'),",
        "  'activeDays',",
        "  case",
        "    when g <= 18 then '0'",
        "    when g <= 54 then '1-2'",
        "    when g <= 114 then '3-4'",
        "    else '5-7'",
        "  end,",
        "  md5('kg-seed-activeDays-' || g::text)::uuid,",
        "  current_date",
        "from generate_series(1, 150) as g",
        "on conflict (nonce, metric) do nothing;",
        "",
        "insert into public.insight_submissions (week, metric, bin, nonce, received_on)",
        "select",
        "  to_char(current_date, 'IYYY-\"W\"IW'),",
        "  'findAPairLevels',",
        "  case",
        "    when g <= 15 then '0'",
        "    when g <= 45 then '1-2'",
        "    when g <= 96 then '3-5'",
        "    when g <= 132 then '6-10'",
        "    else '11+'",
        "  end,",
        "  md5('kg-seed-findAPairLevels-' || g::text)::uuid,",
        "  current_date",
        "from generate_series(1, 150) as g",
        "on conflict (nonce, metric) do nothing;",
        "",
    ])
    seed_sql.write_text("\n".join(lines), encoding="utf-8")

print(f"GENERATED: {generated_count} PNG file(s) under {assets_dir}")
PY
fi

if [ "$mode" = "all" ] || [ "$mode" = "upload" ] || [ "$mode" = "remote" ]; then
  curl_bin=$(resolve_bin curl) || {
    echo "VERDICT: SETUP ERROR (curl missing)" >&2
    exit 2
  }
  supabase_bin=$(resolve_bin supabase || true)
  if [ "$mode" != "remote" ] && [ -z "$supabase_bin" ]; then
    echo "VERDICT: SETUP ERROR (supabase missing — run: mise install supabase)" >&2
    exit 2
  fi

  # Read credentials in a subshell so nothing leaks to stdout or logs.
  (
    tmp_env=$(mktemp "${TMPDIR:-/tmp}/kg-seed-env.XXXXXX")
    trap 'rm -f "$tmp_env"' EXIT
    chmod 600 "$tmp_env"

    if [ "$mode" = "remote" ]; then
      api_url="${SUPABASE_URL:-}"
      service_key="${SUPABASE_SERVICE_ROLE_KEY:-}"
      if [ -z "$api_url" ]; then
        echo "VERDICT: SEED_ASSETS FAILED (SUPABASE_URL is required for --remote)" >&2
        exit 1
      fi
      case "$api_url" in
        https://*) ;;
        *)
          echo "VERDICT: SEED_ASSETS FAILED (SUPABASE_URL must use https:// for --remote)" >&2
          exit 1
          ;;
      esac
      if [ -z "$service_key" ]; then
        if [ -z "$supabase_bin" ] || [ -z "${SUPABASE_PROJECT_REF:-}" ]; then
          echo "VERDICT: SEED_ASSETS FAILED (set SUPABASE_SERVICE_ROLE_KEY, or SUPABASE_PROJECT_REF with supabase CLI + SUPABASE_ACCESS_TOKEN)" >&2
          exit 1
        fi
        if ! (cd "$api_dir" && "$supabase_bin" projects api-keys --project-ref "$SUPABASE_PROJECT_REF" --output json) >"$tmp_env" 2>/dev/null; then
          echo "VERDICT: SEED_ASSETS FAILED (could not fetch API keys from hosted Supabase project)" >&2
          exit 1
        fi
        if ! service_key=$("$python_bin" - "$tmp_env" <<'PY'
import json, sys
keys = json.loads(open(sys.argv[1], encoding="utf-8").read() or "[]")
if isinstance(keys, dict):
    keys = keys.get("keys") or keys.get("api_keys") or []
for item in keys:
    name = str(item.get("name") or item.get("type") or "").lower()
    if name in ("service_role", "secret"):
        print(str(item.get("api_key") or item.get("key") or ""))
        break
PY
        ); then
          echo "VERDICT: SEED_ASSETS FAILED (could not parse API keys JSON from Supabase CLI)" >&2
          exit 1
        fi
      fi
    else
      if ! (cd "$api_dir" && "$supabase_bin" status --output-format json) >"$tmp_env" 2>/dev/null; then
        echo "SKIPPED: local Supabase stack is not running (run scripts/api/local.sh start to upload seed assets)"
        exit 0
      fi

      parsed_status=$("$python_bin" - "$tmp_env" <<'PY'
import json, sys
raw = open(sys.argv[1], encoding="utf-8").read().strip()
api_url = ""
service_key = ""
try:
    data = json.loads(raw)
    env_map = data.get("env") if isinstance(data.get("env"), dict) else data
    api_url = str(env_map.get("API_URL") or "")
    service_key = str(env_map.get("SERVICE_ROLE_KEY") or env_map.get("SECRET_KEY") or "")
except json.JSONDecodeError:
    for line in raw.splitlines():
        if "=" not in line:
            continue
        k, v = line.split("=", 1)
        v = v.strip().strip('"').strip("'")
        if k == "API_URL" and not api_url:
            api_url = v
        elif k in ("SERVICE_ROLE_KEY", "SECRET_KEY") and not service_key:
            service_key = v
print(api_url)
print(service_key)
PY
      )
      api_url=$(printf '%s\n' "$parsed_status" | sed -n '1p')
      service_key=$(printf '%s\n' "$parsed_status" | sed -n '2p')
    fi

    if [ -z "$api_url" ] || [ -z "$service_key" ]; then
      echo "VERDICT: SEED_ASSETS FAILED (API_URL or SERVICE_ROLE_KEY/SECRET_KEY missing)" >&2
      exit 1
    fi

    api_url="${api_url%/}"
    uploaded=0
    while IFS= read -r png_file; do
      [ -z "$png_file" ] && continue
      rel_path="${png_file#"$assets_dir"/}"
      http_code=$("$curl_bin" -sS -o /dev/null -w '%{http_code}' \
        -X POST \
        -H "Authorization: Bearer ${service_key}" \
        -H "apikey: ${service_key}" \
        -H "Content-Type: image/png" \
        -H "x-upsert: true" \
        --data-binary "@${png_file}" \
        "${api_url}/storage/v1/object/content-packs/${rel_path}")
      case "$http_code" in
        200|201) uploaded=$((uploaded + 1)) ;;
        *)
          echo "VERDICT: SEED_ASSETS FAILED (upload ${rel_path} returned HTTP ${http_code})" >&2
          exit 1
          ;;
      esac
    done < <(find "$assets_dir" -type f -name '*.png' | sort)

    echo "UPLOADED: ${uploaded} PNG file(s) to bucket content-packs"
  )
fi

echo "VERDICT: SEED_ASSETS OK"
