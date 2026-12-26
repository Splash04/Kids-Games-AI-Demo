#!/usr/bin/env bash
# sanitize_log.sh — redact secrets and personal data from a log or payload before it
# reaches an agent, a ticket, a chat message or a second vendor.
#
# Usage:
#   sanitize_log.sh <file> [--out <path>]   redact a file (default: <file>.sanitized)
#   sanitize_log.sh <file> --out -          redact to stdout
#   sanitize_log.sh <file> --check          report what would be redacted; write nothing
#   ... | sanitize_log.sh                   stdin to stdout
#
# Prints: SANITIZE: <n> replacement(s) across <m> rule(s); output: <path>
# Exit:   0 done · 1 --check found something · 2 setup error
#
# Rule order is deliberate: structured tokens are matched before the generic patterns
# that would otherwise swallow their insides. Every rule writes a distinct placeholder,
# so a reader can tell what was removed and ask for it specifically if it mattered.
#
# The rules exist exactly once, in the here-doc below, and both the counting pass and
# the output pass run that same program. A second copy would drift, and a redactor that
# drifts is a redactor that leaks.
#
# Known blind spots, stated rather than implied: real names, street addresses, unit and
# apartment numbers, and a secret with no recognisable shape AND no keyword near it ("the
# code is 8842"). Redaction is lossy — a correlation id you needed may disappear.
# Regression corpus: tests/sanitize_log_test.sh.
#
# Project-agnostic: no configuration, nothing to adapt.

set -uo pipefail

usage() { grep '^#' "$0" | sed '1d; s/^# \{0,1\}//'; exit 0; }

infile=""; outfile=""; check=false
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage ;;
    --out) outfile="${2:-}"; shift 2 ;;
    --check) check=true; shift ;;
    -*) echo "sanitize_log.sh: unknown flag $1" >&2; exit 2 ;;
    *) infile="$1"; shift ;;
  esac
done

command -v perl >/dev/null 2>&1 || { echo "SETUP ERROR: perl required" >&2; exit 2; }

tmp_in=""; tmp_json=""; tmp_plain=""; tmp_prog=""
# shellcheck disable=SC2329  # called from the trap strings below, which shellcheck does not read
cleanup() { for f in "$tmp_in" "$tmp_json" "$tmp_plain" "$tmp_prog"; do [ -n "$f" ] && rm -f "$f"; done; }
trap cleanup EXIT

if [ -z "$infile" ]; then
  [ -t 0 ] && { echo "SETUP ERROR: no input file and no stdin" >&2; exit 2; }
  tmp_in=$(mktemp -t sanitize_in.XXXXXX) || exit 2
  cat > "$tmp_in"; infile="$tmp_in"; : "${outfile:=-}"
else
  [ -r "$infile" ] || { echo "SETUP ERROR: cannot read $infile" >&2; exit 2; }
  : "${outfile:=${infile}.sanitized}"
fi
$check && outfile=""

work="$infile"

# Structured pass: redact by JSON *field name*, which catches values whose shape gives
# nothing away — a display name, a unit number, a free-text note. Best effort; skipped
# silently when the input is not JSON or jq is absent.
json_hits=0
if command -v jq >/dev/null 2>&1 && jq -e . "$infile" >/dev/null 2>&1; then
  tmp_json=$(mktemp -t sanitize_json.XXXXXX) || exit 2
  # The `.user` sweep runs INSIDE the walk, at every object level. As a separate top-level
  # stage it emitted NOTHING whenever the document root was an array — `.user?` on an array
  # is `empty`, so the whole `if` produced no output and jq still exited 0. A JSON array is
  # exactly what a list endpoint returns. The `-s` test below is the guard that caught it,
  # not the fix: a redaction pass that empties a document must never be accepted silently.
  # Running it inside the walk also catches nested user objects, which the old form missed.
  # A null stays null: "[REDACTED_FIELD]" in its place claims a value existed, and turns a
  # field the reader expects to be empty into a string. Email KEYS ("LastRead": {"<email>": …})
  # are numbered here, because the email rule below would give every one the same name and
  # the duplicate keys would silently collapse into one in any JSON reader.
  if jq '
    walk(
      if type == "object" then
        (to_entries
         | reduce .[] as $e ({n: 0, out: []};
             if ($e.key | test("^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}$"))
             then .n += 1 | .out += [{key: "[REDACTED_EMAIL_KEY_\(.n)]", value: $e.value}]
             else .out += [$e] end)
         | .out | from_entries)
        | with_entries(
          if (.value != null) and ((.key | ascii_downcase)
             | test("^(e?mail|username|user_?id|ip_address|device_?id|installation_?id|phone|phone_?number|authorization|cookie|set-cookie|x-api-key|lat|latitude|lng|lon|longitude|address|street|full_?name|display_?name)$"))
          then .value = "[REDACTED_FIELD]" else . end)
        | (if (.user? | type) == "object"
           then .user |= with_entries(if .value == null then . else .value = "[REDACTED_FIELD]" end) else . end)
      else . end)
  ' "$infile" > "$tmp_json" 2>/dev/null && [ -s "$tmp_json" ]; then
    # Compared with jq's own reformatting of the input, not the input bytes: jq pretty-prints, so
    # compact clean JSON always differed and `--check` reported a redaction that never happened.
    tmp_plain=$(mktemp -t sanitize_plain.XXXXXX) || exit 2
    jq . "$infile" > "$tmp_plain" 2>/dev/null && cmp -s "$tmp_plain" "$tmp_json" || json_hits=1
    rm -f "$tmp_plain"
    work="$tmp_json"
  fi
fi

# ---- the rules: one copy, used by both passes -------------------------------
tmp_prog=$(mktemp -t sanitize_prog.XXXXXX) || exit 2
cat > "$tmp_prog" <<'PERL'
my $t = 0; my $r = 0;
sub hit { my $n = shift; if ($n) { $t += $n; $r++; } }
# A keyed value (rules 3 and 4). In JSON ("key": value with no quote) a null, true or false is
# left alone, and anything else is replaced WITH quotes: a bare [REDACTED_SECRET] for
# `"Password": null` made the whole document unparseable. Returns the text and whether it changed.
sub keyed {
  my ($key, $kq, $sep, $vq, $val, $tag) = @_;
  return ("$key$kq$sep$vq$val", 0) if $vq eq '' && $val =~ /^(?:null|true|false)\s*$/;
  return ("$key$kq$sep\"[$tag]\"", 1) if $vq eq '' && $kq eq '"';
  return ("$key$kq$sep$vq\[$tag]", 1);
}

# 1. JSON Web Tokens — before any generic base64-ish or hash rule.
hit(s/\beyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]*/[REDACTED_JWT]/g);
# 2. Bearer credentials.
hit(s/\bBearer\s+[A-Za-z0-9._~+\/-]+=*/Bearer [REDACTED_TOKEN]/gi);
# 3. Credential-bearing headers.
#    Counted inside the callback: a null left as it is is no replacement (see rule 13).
{
  my $w = 0;
  s/\b(Authorization|Cookie|Set-Cookie|X-Api-Key|X-Auth-Token)(["\x27]?)(\s*[:=]\s*)(["\x27]?)(?!\s*\[REDACTED)([^"\x27\r\n,}]+)/
    do { my ($s, $n) = keyed($1, $2, $3, $4, $5, "REDACTED_HEADER"); $w += $n; $s }/gie;
  hit($w);
}
# 4. Named secrets in assignments. The lookahead stops double-redaction on a re-run.
{
  my $w = 0;
  s/\b(api[_-]?key|access[_-]?token|refresh[_-]?token|client[_-]?secret|token|secret|passwd|password|auth)(["\x27]?)(\s*[:=]\s*)(["\x27]?)(?!\s*\[REDACTED)([^"\x27\s&,}]+)/
    do { my ($s, $n) = keyed($1, $2, $3, $4, $5, "REDACTED_SECRET"); $w += $n; $s }/gie;
  hit($w);
}
# 5. Sensitive query parameters — never let these survive into a URL in a ticket.
hit(s/([?&](?:token|key|email|user|phone|code|session|sig|signature)=)(?!\s*\[REDACTED)[^&\s"\x27]+/${1}[REDACTED_QUERY]/gi);
# 6. Private key blocks.
hit(s/-----BEGIN [A-Z ]*PRIVATE KEY-----.*?-----END [A-Z ]*PRIVATE KEY-----/[REDACTED_PRIVATE_KEY]/gs);
# 7. Vendor token shapes standing alone, with no `key=` around them for rule 4 to trip on.
#    Every other rule needs a keyword, an @, or a pure-hex run, and a bare `ghp_…` has none:
#    one passed a pre-ticket gate clean before these existed. Each is anchored on a prefix
#    AND an open-ended minimum length — `{36}\b` looks more precise and is strictly worse,
#    because a key one character longer than canonical then fails the \b and leaks whole.
hit(s/\b(?:AKIA|ASIA)[0-9A-Z]{16,}\b/[REDACTED_AWS_KEY]/g);
hit(s/\b(?:gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{22,})\b/[REDACTED_VENDOR_TOKEN]/g);
hit(s/\bxox[abposr]-[A-Za-z0-9-]{10,}/[REDACTED_VENDOR_TOKEN]/g);
hit(s/\bsk-ant-[A-Za-z0-9_-]{20,}/[REDACTED_VENDOR_TOKEN]/g);
hit(s/\bsk-(?:proj-)?[A-Za-z0-9_-]{32,}/[REDACTED_VENDOR_TOKEN]/g);
hit(s/\b[sprk]k_(?:live|test)_[A-Za-z0-9]{16,}\b/[REDACTED_VENDOR_TOKEN]/g);
hit(s/\bAIza[0-9A-Za-z_-]{30,}/[REDACTED_VENDOR_TOKEN]/g);
hit(s/\bnpm_[A-Za-z0-9]{36,}\b/[REDACTED_VENDOR_TOKEN]/g);
hit(s/\bsntrys_[A-Za-z0-9_.-]{20,}/[REDACTED_VENDOR_TOKEN]/g);
hit(s/\bATATT[A-Za-z0-9_=-]{20,}/[REDACTED_VENDOR_TOKEN]/g);
hit(s/\bATBB[A-Za-z0-9_=-]{20,}/[REDACTED_VENDOR_TOKEN]/g);
hit(s/\bglpat-[A-Za-z0-9_-]{20,}\b/[REDACTED_VENDOR_TOKEN]/g);
hit(s/\bSG\.[A-Za-z0-9_-]{16,}\.[A-Za-z0-9_-]{16,}/[REDACTED_VENDOR_TOKEN]/g);
hit(s/\bdop_v1_[a-f0-9]{32,}\b/[REDACTED_VENDOR_TOKEN]/g);
hit(s/\bshpat_[a-fA-F0-9]{20,}\b/[REDACTED_VENDOR_TOKEN]/g);
# 7b. A password inside a URL — scheme://user:password@host, the shape of every pasted
#     connection string. Only the password goes; an email username is rule 8's job.
hit(s{\b([a-z][a-z0-9+.-]*://)([^\s:/\@]+):([^\s\@/]{3,})\@}{$1$2:[REDACTED_SECRET]\@}gi);
# 7c. "the password is hunter2" — rule 4 only fires on `password:` / `password=`, and people
#     write the phrase. The stoplist keeps "password is required" a sentence.
{
  my $w = 0;
  s/\b(password|passcode|passphrase|pwd|pin)(\s+(?:is|was)\s+)(["\x27]?)([^\s"\x27,;]{4,})\3/
    do { my ($k, $sep, $q, $v) = ($1, $2, $3, $4);
         ($v =~ m{^(?:required|invalid|incorrect|wrong|missing|empty|correct|reset|changed|expired|blank|hidden|encrypted|redacted|null|none|unknown|optional|visible|masked|stored|saved|cached|shown|displayed|accepted|rejected|set|unset|the|a|not)$}i)
           ? "$k$sep$q$v$q" : do { $w++; "$k$sep$q\[REDACTED_SECRET]$q" } }/ge;
  hit($w);
}
# 8. Email addresses.
hit(s/\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b/[REDACTED_EMAIL]/g);
# 9. Canonical UUIDs — device ids, install ids, session ids.
hit(s/\b[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\b/[REDACTED_UUID]/g);
# 10. Long hex runs — hashes and opaque tokens. After UUID, so the dashed form matches first.
hit(s/\b[0-9a-fA-F]{32,}\b/[REDACTED_HASH]/g);
# 11. IPv4.
hit(s/\b(?:\d{1,3}\.){3}\d{1,3}\b/[REDACTED_IP]/g);
# 12. IPv6 — conservative: three or more hextets, so a timestamp is not eaten.
hit(s/\b(?:[0-9a-fA-F]{1,4}:){3,7}[0-9a-fA-F]{1,4}\b/[REDACTED_IP6]/g);
# 13. Phone numbers. The callback demands nine real digits AND phone formatting (a +,
#     parens, space, dot or dash), and rejects dates and dotted versions. An unformatted
#     10-digit run is overwhelmingly a Unix timestamp or an id: without the formatting test
#     every `[1757280000, 16]` stats bucket became `[REDACTED_PHONE], 16` — destroying data
#     AND breaking the JSON, since a bare number became an unquoted token. Keyed phone
#     fields are still caught by the JSON pass, which is where phone numbers actually live.
#     Counted inside the callback, because s///ge counts a match even when the replacement
#     is identical, which would make --check report a clean file dirty.
{
  my $p = 0;
  s/(?<![\w\/.:-])(\+?[\d(][\d ().-]{7,}\d)(?![\w-])/
    do { my $m = $1; my $d = ($m =~ tr|0-9||);
         ($d >= 9 && $m =~ m{[+()\s.-]} && $m !~ m{\d{4}-\d{2}-\d{2}} && $m !~ m{\d+\.\d+\.\d+})
           ? do { $p++; "[REDACTED_PHONE]" } : $m }/ge;
  hit($p);
}
# 14. Geo coordinates, by field name — a bare float is not redactable.
hit(s/(["\x27](?:lat|latitude|lng|lon|longitude)["\x27]\s*:\s*)(?!"\[REDACTED)-?\d+\.?\d*/${1}"[REDACTED_GEO]"/gi);

print STDERR "COUNTS $t $r\n";
PERL

# Always render to a temp file first: it keeps the counting pass and the output pass as
# one perl invocation, and it means a write failure cannot leave a half-redacted file
# where a fully-redacted one is expected.
tmp_out=$(mktemp -t sanitize_out.XXXXXX) || exit 2
trap 'cleanup; rm -f "$tmp_out"' EXIT
counts=$(perl -0777 -p "$tmp_prog" "$work" 2>&1 1>"$tmp_out") || {
  echo "SETUP ERROR: redaction failed" >&2; exit 2; }

total=$(printf '%s\n' "$counts" | awk '/^COUNTS/{print $2+0}' | tail -1)
rules=$(printf '%s\n' "$counts" | awk '/^COUNTS/{print $3+0}' | tail -1)
: "${total:=0}"; : "${rules:=0}"
[ "$json_hits" -eq 1 ] && { total=$((total+1)); rules=$((rules+1)); }

if $check; then
  echo "SANITIZE: $total replacement(s) across $rules rule(s); output: none (--check)"
  [ "$total" -gt 0 ] && exit 1
  exit 0
fi
if [ "$outfile" = "-" ]; then
  cat "$tmp_out"
  echo "SANITIZE: $total replacement(s) across $rules rule(s); output: stdout" >&2
else
  cat "$tmp_out" > "$outfile" || { echo "SETUP ERROR: could not write $outfile" >&2; exit 2; }
  echo "SANITIZE: $total replacement(s) across $rules rule(s); output: $outfile"
fi
exit 0
