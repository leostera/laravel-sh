# Illuminate\Foundation, in Bash: the HTTP kernel and the error page.
#
# Kernel::handle runs once per request, inside the Bash Stack page that every
# URL lands on. It matches a route, runs middleware and the handler in a
# subshell, and writes the status line's headers and body back to Bash Stack,
# which owns the socket. The status travels as Bash Stack's encoded exit code.

Kernel::handle() {
  local started=$EPOCHREALTIME body rc status key value
  RESPONSE_META=$(mktemp "${TMPDIR:-/tmp}/laravel-bash.XXXXXX")
  local errors="$RESPONSE_META.stderr"

  [[ $REQUEST_METHOD == POST && -n ${FORM_DATA[_method]:-} ]] && REQUEST_METHOD=${FORM_DATA[_method]^^}

  Router::match "$REQUEST_METHOD" "$REQUEST_PATH"
  Session::boot

  body=$(
    HANDLER_PID=$BASHPID
    trap 'exit 0' USR1
    Kernel::pipeline 2>"$errors"
  )
  rc=$?
  [[ -s $errors ]] && cat "$errors" >&2

  status=$(awk -F'\t' '$1 == "status" { s = $2 } END { print s }' "$RESPONSE_META")
  [[ -f $RESPONSE_META.body ]] && body=$(<"$RESPONSE_META.body")
  if [[ -z $status && $rc -ne 0 ]]; then
    status=500
    Log::error "Handler [$ROUTE_ACTION] exited with $rc: $(tail -n 5 "$errors" | tr '\n' ' ')"
    body=$(Kernel::render_exception "$rc" "$errors")
    printf 'header\tContent-Type\ttext/html; charset=utf-8\n' >>"$RESPONSE_META"
  fi
  status=${status:-200}
  # Bash Stack reads this page through $(...), which strips trailing newlines,
  # and with an empty body that eats the blank line ending the headers. So a
  # response always has a body.
  [[ -n $body ]] || body=" "

  local -A headers=([Content-Type]="text/html; charset=utf-8")
  while IFS=$'\t' read -r _ key value; do
    headers[$key]=$value
  done < <(grep '^header' "$RESPONSE_META")
  for key in "${!headers[@]}"; do
    header "$key" "${headers[$key]}"
  done
  end_headers
  printf '%s' "$body"

  rm -f "$RESPONSE_META" "$RESPONSE_META.body" "$errors"
  Kernel::log_request "$status" "$started"
  return "$(status_code "$status")"
}

Kernel::pipeline() {
  if [[ -f storage/framework/down ]]; then
    abort 503
  fi
  [[ -n $ROUTE_ERROR ]] && abort "$ROUTE_ERROR"
  Middleware::verify_csrf_token
  local -a action
  read -ra action <<<"$ROUTE_ACTION"
  "${action[@]}" "${ROUTE_ARGS[@]}"
}

Kernel::log_request() {
  local color=32
  (($1 >= 400)) && color=31
  (($1 >= 300 && $1 < 400)) && color=33
  printf '  \e[2m%s\e[0m \e[%sm%s\e[0m %s %s \e[2m%s\e[0m\n' "$(date '+%F %T')" "$color" "$1" "$REQUEST_METHOD" \
    "$REQUEST_PATH" "$(Console::ms "$2")" >&2
}

# Ignition, for Bash: the error page you get with APP_DEBUG=true.
Kernel::render_exception() {
  local rc=$1 errors=$2
  if [[ ${APP_DEBUG:-false} != true ]]; then
    view::render errors.http code=500 message="Server Error"
    return
  fi
  local -a action
  read -ra action <<<"$ROUTE_ACTION"
  view::render errors.ignition \
    rc="$rc" \
    action="$ROUTE_ACTION" \
    stderr="$(<"$errors")" \
    source="$(declare -f "${action[0]}" 2>/dev/null)"
}
