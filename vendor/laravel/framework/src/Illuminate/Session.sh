# Illuminate\Session, in Bash.
#
# Bash Stack keeps the session in SESSION and persists it with save_session,
# one file per session under sessions/. We add Laravel's CSRF token and flash
# data on top. Flashed values live under "_flash.<key>" for one request, and
# are exposed to that request through FLASH.

declare -A FLASH=()

Session::boot() {
  [[ ${ENABLE_SESSIONS:-false} == true && -n ${SESSION_ID:-} ]] || return 0
  local key dirty=0
  if [[ -z ${SESSION[_token]:-} ]]; then
    SESSION[_token]=$(Str::random 40)
    dirty=1
  fi
  for key in "${!SESSION[@]}"; do
    [[ $key == _flash.* ]] || continue
    FLASH[${key#_flash.}]=${SESSION[$key]}
    unset 'SESSION[$key]'
    dirty=1
  done
  ((dirty)) && save_session
  return 0
}

session::get() {
  printf '%s' "${SESSION[$1]:-${FLASH[$1]:-${2:-}}}"
}

# session::put KEY VALUE. Values must fit on one line, so store JSON compact.
session::put() {
  SESSION[$1]=${2//$'\n'/ }
  save_session
}

session::flash() {
  session::put "_flash.$1" "$2"
}

session::forget() {
  unset 'SESSION[$1]'
  save_session
}

Middleware::verify_csrf_token() {
  [[ $ROUTE_GROUP == web && ${APP_ENV:-local} != testing ]] || return 0
  case $REQUEST_METHOD in GET | HEAD | OPTIONS) return 0 ;; esac
  local token=${FORM_DATA[_token]:-${HTTP_HEADERS[x-csrf-token]:-}}
  [[ -n $token && $token == "${SESSION[_token]:-}" ]] || abort 419 "Page Expired"
}
