# Illuminate\Testing, in Bash.
#
# Feature tests need no server: Bash Stack's core.sh reads one HTTP request on
# stdin and writes the response on stdout, so a test pipes raw HTTP into it.
#
#   test_it_shows_the_welcome_page() {
#     GET /
#     assert_status 200
#     assert_see "Laravel Bash"
#   }

TEST_STATUS="" TEST_BODY=""
declare -A TEST_HEADERS=()

Testing::request() {
  local method=$1 path=$2 content_type=${3:-} body=${4:-} response line
  local request="$method $path HTTP/1.1"$'\r\n'"Host: localhost"$'\r\n'"Accept: ${TEST_ACCEPT:-text/html}"$'\r\n'
  [[ -n $content_type ]] && request+="Content-Type: $content_type"$'\r\n'
  [[ -n ${TEST_PREFIX:-} ]] && request+="X-Forwarded-Prefix: $TEST_PREFIX"$'\r\n'
  [[ -n ${TEST_PUBLIC_PREFIX:-} ]] && request+="X-Public-Prefix: $TEST_PUBLIC_PREFIX"$'\r\n'
  request+="Content-Length: ${#body}"$'\r\n\r\n'"$body"
  response=$(printf '%s' "$request" | CORE_SH="$PWD/vendor/bashstack/core.sh" CONFIG_SH="$PWD/bootstrap/bashstack.sh" \
    PROJECT_ROOT="$PWD" bash vendor/bashstack/core.sh 2>>storage/logs/testing.log)
  TEST_HEADERS=()
  TEST_BODY=""
  local in_body=0
  {
    IFS= read -r line
    line=${line%$'\r'}
    TEST_STATUS=$(cut -d' ' -f2 <<<"$line")
    while IFS= read -r line; do
      line=${line%$'\r'}
      [[ -z $line ]] && break
      TEST_HEADERS[${line%%:*}]=${line#*: }
    done
    TEST_BODY=$(cat)
  } <<<"$response"
}

GET() { Testing::request GET "$1"; }
DELETE() { Testing::request DELETE "$1"; }

# POST PATH [key=value...]: a form submission.
POST() {
  local path=$1 kv body=""
  shift
  for kv in "$@"; do
    body+="${body:+&}$(urlencode "${kv%%=*}")=$(urlencode "${kv#*=}")"
  done
  Testing::request POST "$path" application/x-www-form-urlencoded "$body"
}

# POST_JSON PATH JSON
POST_JSON() {
  TEST_ACCEPT=application/json Testing::request POST "$1" application/json "$2"
}

urlencode() {
  local LC_ALL=C i c
  for ((i = 0; i < ${#1}; i++)); do
    c=${1:i:1}
    case $c in
      [a-zA-Z0-9.~_-]) printf '%s' "$c" ;;
      *) printf '%%%02X' "'$c" ;;
    esac
  done
}

Testing::fail() {
  printf '    \e[31m%s\e[0m\n' "$*" >&2
  printf '    \e[2mbody: %s\e[0m\n' "$(head -c 300 <<<"$TEST_BODY")" >&2
  exit 1
}

assert_status() {
  [[ $TEST_STATUS == "$1" ]] || Testing::fail "Expected status [$1] but received [$TEST_STATUS]."
}

assert_see() {
  [[ $TEST_BODY == *"$1"* ]] || Testing::fail "Expected to see [$1]."
}

assert_dont_see() {
  [[ $TEST_BODY != *"$1"* ]] || Testing::fail "Expected not to see [$1]."
}

assert_redirect() {
  assert_status 302
  [[ ${TEST_HEADERS[Location]:-} == "$1" ]] || Testing::fail "Expected redirect to [$1] but got [${TEST_HEADERS[Location]:-}]."
}

# assert_json JQ_PATH EXPECTED
assert_json() {
  local actual
  actual=$(jq -r "$1" <<<"$TEST_BODY" 2>/dev/null)
  [[ $actual == "$2" ]] || Testing::fail "Expected [$1] to be [$2] but it was [$actual]."
}

assert_database_has() {
  local table=$1 column=$2 value=$3
  (($(Builder::new "$table" "" | where "$column" = "$value" | count) > 0)) ||
    Testing::fail "Expected table [$table] to have [$column = $value]."
}

assert_database_missing() {
  local table=$1 column=$2 value=$3
  (($(Builder::new "$table" "" | where "$column" = "$value" | count) == 0)) ||
    Testing::fail "Expected table [$table] not to have [$column = $value]."
}

Testing::run() {
  local file fn started passed=0 failed=0 suite_started=$EPOCHREALTIME
  mkdir -p storage/logs
  for file in tests/*/*_test.sh; do
    printf '\n  \e[1m%s\e[0m\n' "${file#tests/}"
    while read -r fn; do
      Migrator::fresh_quietly
      started=$EPOCHREALTIME
      if (source "$file" && "$fn") 2>/tmp/laravel-bash-test.$$; then
        passed=$((passed + 1))
        printf '  \e[32m✓\e[0m %s \e[2m%s\e[0m\n' "$(Testing::describe "$fn")" "$(Console::ms "$started")"
      else
        failed=$((failed + 1))
        printf '  \e[31m⨯\e[0m %s \e[2m%s\e[0m\n' "$(Testing::describe "$fn")" "$(Console::ms "$started")"
        cat /tmp/laravel-bash-test.$$
      fi
    done < <(bash -c "source '$file'; declare -F" | awk '$3 ~ /^test_/ { print $3 }')
  done
  rm -f /tmp/laravel-bash-test.$$
  printf '\n  \e[2mTests:\e[0m    '
  ((failed)) && printf '\e[31m%d failed\e[0m, ' "$failed"
  printf '\e[32m%d passed\e[0m\n  \e[2mDuration:\e[0m %s\n\n' "$passed" "$(Console::ms "$suite_started")"
  ((failed == 0))
}

Testing::describe() {
  local name=${1#test_}
  printf '%s' "${name//_/ }"
}

Migrator::fresh_quietly() {
  rm -f "$(DB::path)"
  Migrator::migrate >/dev/null
}
