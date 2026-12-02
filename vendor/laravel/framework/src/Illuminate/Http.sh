# Illuminate\Http, in Bash.
#
# Bash Stack has already parsed the request into REQUEST_METHOD, REQUEST_PATH,
# REQUEST_BODY, HTTP_HEADERS, QUERY_PARAMS, FORM_DATA and COOKIES by the time
# we run. These helpers read those.
#
# Handlers run in a subshell, so a response is built out of band: status and
# headers go to the file in RESPONSE_META, and the body is whatever the handler
# prints. response::halt ends the handler early (abort, redirect, failed
# validation) even from a nested $(...), by signalling HANDLER_PID.

request::is_json() {
  [[ ${HTTP_HEADERS[content-type]:-} == application/json* ]]
}

request::wants_json() {
  request::is_json || [[ ${HTTP_HEADERS[accept]:-} == *json* || ${ROUTE_GROUP:-} == api ]]
}

request::is_htmx() {
  [[ ${HTTP_HEADERS[hx-request]:-} == true ]]
}

request::header() {
  printf '%s' "${HTTP_HEADERS[${1,,}]:-}"
}

request::route() {
  printf '%s' "${ROUTE_PARAMS[$1]:-}"
}

# request::input KEY [DEFAULT]: the body, then the query string, then DEFAULT.
request::input() {
  local key=$1 default=${2:-}
  if request::is_json && [[ -n ${REQUEST_BODY:-} ]]; then
    local value
    value=$(jq -r --arg k "$key" '.[$k] // empty | if type == "string" then . else tojson end' <<<"$REQUEST_BODY" 2>/dev/null)
    printf '%s' "${value:-$default}"
  elif [[ -v FORM_DATA[$key] ]]; then
    printf '%s' "${FORM_DATA[$key]}"
  elif [[ -v QUERY_PARAMS[$key] ]]; then
    printf '%s' "${QUERY_PARAMS[$key]}"
  else
    printf '%s' "$default"
  fi
}

# request::all: every input as one JSON object, minus the framework's own fields.
request::all() {
  if request::is_json && [[ -n ${REQUEST_BODY:-} ]]; then
    jq -c . <<<"$REQUEST_BODY"
    return
  fi
  local -a args=()
  local k
  for k in "${!QUERY_PARAMS[@]}"; do args+=(--arg "$k" "${QUERY_PARAMS[$k]}"); done
  for k in "${!FORM_DATA[@]}"; do
    [[ $k == _token || $k == _method ]] && continue
    args+=(--arg "$k" "${FORM_DATA[$k]}")
  done
  jq -nc '$ARGS.named' "${args[@]}"
}

response::status() {
  printf 'status\t%s\n' "$1" >>"$RESPONSE_META"
}

response::header() {
  printf 'header\t%s\t%s\n' "$1" "$2" >>"$RESPONSE_META"
}

response::halt() {
  printf '%s' "${1:-}" >"$RESPONSE_META.body"
  kill -USR1 "$HANDLER_PID" 2>/dev/null
  exit 0
}

# json [BODY]: respond with JSON, from BODY or stdin.
json() {
  response::header Content-Type application/json
  if (($#)); then printf '%s' "$1"; else cat; fi
}

http::reason() {
  case $1 in
    200) echo OK ;; 201) echo Created ;; 204) echo "No Content" ;;
    301) echo "Moved Permanently" ;; 302) echo Found ;;
    400) echo "Bad Request" ;; 401) echo Unauthorized ;; 403) echo Forbidden ;;
    404) echo "Not Found" ;; 405) echo "Method Not Allowed" ;; 419) echo "Page Expired" ;;
    422) echo "Unprocessable Content" ;; 429) echo "Too Many Requests" ;;
    500) echo "Server Error" ;; 503) echo "Service Unavailable" ;;
    *) echo "HTTP $1" ;;
  esac
}

# abort CODE [MESSAGE]: stop the request with an HTTP error.
abort() {
  local code=$1 message=${2:-$(http::reason "$1")}
  response::status "$code"
  if request::wants_json; then
    response::header Content-Type application/json
    response::halt "$(jq -nc --arg m "$message" '{message: $m}')"
  fi
  response::header Content-Type "text/html; charset=utf-8"
  response::halt "$(view::render errors.http code="$code" message="$message")"
}

# url PATH: PATH under the prefix a proxy mounted the app at, from
# X-Forwarded-Prefix (for example /vm/laravel/http when it runs in unkernel).
# X-Public-Prefix wins when a second proxy in front maps that prefix back to
# what the public sees ("/" for the root).
url() {
  local prefix=${HTTP_HEADERS[x-public-prefix]:-${HTTP_HEADERS[x-forwarded-prefix]:-}}
  prefix=${prefix%/}
  if [[ -n $prefix && $1 == /* && $1 != "$prefix"/* && $1 != "$prefix" ]]; then
    printf '%s%s' "$prefix" "$1"
  else
    printf '%s' "$1"
  fi
}

asset() {
  url "/${1#/}"
}

# redirect URL: a 302, which htmx gets as HX-Location so it does the right thing.
redirect() {
  set -- "$(url "$1")" "${2:-}"
  response::status "${2:-302}"
  response::header Location "$1"
  request::is_htmx && response::header HX-Location "$1"
  response::halt "<!DOCTYPE html><meta charset=\"UTF-8\"><meta http-equiv=\"refresh\" content=\"0;url='$(e "$1")'\"><title>Redirecting to $(e "$1")</title>Redirecting to <a href=\"$(e "$1")\">$(e "$1")</a>."
}

back() {
  redirect "${HTTP_HEADERS[referer]:-/}"
}

# view NAME [key=value...]: render a Blade view as the response.
view() {
  response::header Content-Type "text/html; charset=utf-8"
  view::render "$@"
}
