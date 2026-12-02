# Illuminate\Console, in Bash: Artisan.

declare -A ARTISAN_COMMANDS=() ARTISAN_DESCRIPTIONS=()

# Artisan::command NAME DESCRIPTION FUNCTION
Artisan::command() {
  ARTISAN_COMMANDS[$1]=$3
  ARTISAN_DESCRIPTIONS[$1]=$2
}

Artisan::call() {
  local name=${1:-list}
  shift 2>/dev/null
  if [[ -z ${ARTISAN_COMMANDS[$name]:-} ]]; then
    Console::error "Command \"$name\" is not defined."
    return 1
  fi
  "${ARTISAN_COMMANDS[$name]}" "$@"
}

Artisan::list() {
  local name group last=""
  printf '\e[32mLaravel Bash Framework\e[0m \e[33m%s\e[0m \e[2m(on Bash Stack %s, GNU bash %s)\e[0m\n\n' \
    "$LARAVEL_BASH_VERSION" "$(Console::bashstack_version)" "${BASH_VERSION%%(*}"
  printf '\e[33mUsage:\e[0m\n  ./artisan <command> [arguments]\n\n\e[33mAvailable commands:\e[0m\n'
  while read -r name; do
    group=${name%%:*}
    [[ $group == "$name" ]] && group=""
    if [[ -n $group && $group != "$last" ]]; then
      printf ' \e[33m%s\e[0m\n' "$group"
      last=$group
    fi
    printf '  \e[32m%-22s\e[0m %s\n' "$name" "${ARTISAN_DESCRIPTIONS[$name]}"
  done < <(printf '%s\n' "${!ARTISAN_COMMANDS[@]}" | awk -F: '{ print (NF > 1 ? 1 : 0) "\t" $0 }' | sort | cut -f2)
}

Console::bashstack_version() {
  sed -n 's/^VERSION=//p' vendor/bashstack/core.sh
}

Console::dots() {
  local n=$(($2 - ${#1}))
  ((n > 0)) || n=1
  printf '%*s' "$n" '' | tr ' ' '.'
}

Console::ms() {
  local us=$((${EPOCHREALTIME/./} - ${1/./}))
  printf '%d.%02dms' $((us / 1000)) $((us % 1000 / 10))
}

Console::info() { printf '\n  \e[44;37m INFO \e[0m %s\n\n' "$*"; }
Console::error() { printf '\n  \e[41;37m ERROR \e[0m %s\n\n' "$*" >&2; }

# Console::task LABEL COMMAND: Laravel's "label ........ 3ms DONE" line.
Console::task() {
  local label=$1 started=$EPOCHREALTIME out
  if out=$(eval "$2" 2>&1); then
    printf '  %s \e[2m%s %s\e[0m \e[32mDONE\e[0m\n' "$label" "$(Console::dots "$label" 64)" "$(Console::ms "$started")"
  else
    printf '  %s \e[2m%s %s\e[0m \e[31mFAIL\e[0m\n' "$label" "$(Console::dots "$label" 64)" "$(Console::ms "$started")"
    printf '%s\n' "$out" >&2
    return 1
  fi
}
