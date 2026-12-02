# Illuminate\Support, in Bash.
#
# Helpers every other component leans on. Bash 5.2 turned `&` in pattern
# replacements into "the matched text", which breaks HTML escaping, so the
# framework turns that off before doing anything else.

shopt -u patsub_replacement 2>/dev/null || true

LARAVEL_BASH_VERSION="0.1.0"

# e VALUE: escape VALUE for HTML, like Blade's {{ }}.
e() {
  local s=$1
  s=${s//&/&amp;}
  s=${s//</&lt;}
  s=${s//>/&gt;}
  s=${s//\"/&quot;}
  s=${s//\'/&#39;}
  printf '%s' "$s"
}

# data_get JSON PATH: read a dotted PATH out of a JSON document.
# Strings come out raw; anything else comes out as compact JSON.
data_get() {
  [[ -n $1 ]] || return 0
  jq -r --arg p "$2" \
    'getpath($p | split(".") | map(tonumber? // .)) // empty | if type == "string" then . else tojson end' <<<"$1"
}

# filled VALUE / blank VALUE: Laravel's emptiness checks, JSON aware.
blank() {
  [[ -z $1 || $1 == "[]" || $1 == "{}" || $1 == "null" ]]
}

filled() {
  ! blank "$1"
}

now() {
  date -u '+%Y-%m-%d %H:%M:%S'
}

Str::random() {
  LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c "${1:-16}"
}

Str::slug() {
  local s=${1,,}
  s=$(printf '%s' "$s" | LC_ALL=C tr -cs 'a-z0-9' '-')
  s=${s#-}
  printf '%s' "${s%-}"
}

Str::studly() {
  local part out=""
  local -a parts
  IFS='_- ' read -ra parts <<<"$1"
  for part in "${parts[@]}"; do
    out+="${part^}"
  done
  printf '%s' "$out"
}

Str::snake() {
  printf '%s' "$1" | sed -E 's/([a-z0-9])([A-Z])/\1_\2/g' | tr '[:upper:]' '[:lower:]'
}

# Hash::make PASSWORD: "bcrypt", for a generous definition of bcrypt.
Hash::make() {
  local salt
  salt=$(Str::random 16)
  printf '$bash$%s$%s' "$salt" "$(printf '%s%s%s' "${APP_KEY:-}" "$salt" "$1" | shasum -a 256 | cut -d' ' -f1)"
}

# Hash::check PASSWORD HASH
Hash::check() {
  local salt=${2#\$bash\$}
  salt=${salt%%\$*}
  [[ $2 == "\$bash\$$salt\$$(printf '%s%s%s' "${APP_KEY:-}" "$salt" "$1" | shasum -a 256 | cut -d' ' -f1)" ]]
}

Log::write() {
  local level=$1
  shift
  mkdir -p storage/logs
  printf '[%s] %s.%s: %s\n' "$(now)" "${APP_ENV:-local}" "$level" "$*" >>storage/logs/laravel.log
}

Log::info() { Log::write INFO "$@"; }
Log::warning() { Log::write WARNING "$@"; }
Log::error() { Log::write ERROR "$@"; }

# dd VALUE...: dump and die. Ends the request with the values on screen.
dd() {
  local out="" v
  for v in "$@"; do
    out+="<pre style=\"background:#18171b;color:#ff8400;padding:1rem\">$(e "$v")</pre>"
  done
  response::header Content-Type "text/html; charset=utf-8"
  response::halt "$out"
}
