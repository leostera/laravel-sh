# Illuminate\Routing, in Bash.
#
# Bash Stack routes by file name. Laravel routes by declaration. We point every
# request at one Bash Stack catch-all page (pages/[[...uri]].sh, our
# public/index.php), then match it against the routes declared in routes/*.sh.

declare -a ROUTES_METHOD=() ROUTES_URI=() ROUTES_ACTION=() ROUTES_NAME=() ROUTES_GROUP=()
declare -A ROUTE_PARAMS=()
ROUTE_PREFIX=""
ROUTE_CURRENT_GROUP="web"
ROUTE_FALLBACK=""

Route::add() {
  local method=$1 uri=$2
  shift 2
  uri="${ROUTE_PREFIX}${uri}"
  [[ $uri == / ]] || uri=${uri%/}
  ROUTES_METHOD+=("$method")
  ROUTES_URI+=("$uri")
  ROUTES_ACTION+=("$*")
  ROUTES_NAME+=("")
  ROUTES_GROUP+=("$ROUTE_CURRENT_GROUP")
}

Route::get() { Route::add GET "$@"; }
Route::post() { Route::add POST "$@"; }
Route::put() { Route::add PUT "$@"; }
Route::patch() { Route::add PATCH "$@"; }
Route::delete() { Route::add DELETE "$@"; }

# Route::view URI VIEW: a route that only renders a view.
Route::view() { Route::add GET "$1" view "$2"; }

# Route::redirect FROM TO
Route::redirect() { Route::add GET "$1" redirect "$2"; }

Route::fallback() { ROUTE_FALLBACK="$*"; }

# Route::name NAME: names the route declared last.
Route::name() {
  ROUTES_NAME[${#ROUTES_NAME[@]} - 1]=$1
}

# Route::group GROUP PREFIX FILE: load FILE with a middleware group and prefix.
Route::group() {
  local saved_group=$ROUTE_CURRENT_GROUP saved_prefix=$ROUTE_PREFIX
  ROUTE_CURRENT_GROUP=$1
  ROUTE_PREFIX="${ROUTE_PREFIX}$2"
  source "$3"
  ROUTE_CURRENT_GROUP=$saved_group
  ROUTE_PREFIX=$saved_prefix
}

# route NAME [PARAM...]: the URL of a named route, filling {params} in order,
# under the app's prefix (see url).
route() {
  local name=$1 i uri
  shift
  for i in "${!ROUTES_NAME[@]}"; do
    [[ ${ROUTES_NAME[$i]} == "$name" ]] || continue
    uri=${ROUTES_URI[$i]}
    while [[ $uri =~ \{[A-Za-z_]+\} ]] && (($#)); do
      uri=${uri/"${BASH_REMATCH[0]}"/"$1"}
      shift
    done
    url "$uri"
    return 0
  done
  printf 'Route [%s] not defined.\n' "$name" >&2
  return 1
}

Route::regex() {
  local regex=$1
  regex=${regex//./\\.}
  while [[ $regex =~ \{([A-Za-z_]+)\} ]]; do
    regex=${regex/"${BASH_REMATCH[0]}"/"([^/]+)"}
  done
  printf '^%s$' "$regex"
}

# Router::match METHOD PATH: sets ROUTE_ACTION, ROUTE_GROUP, ROUTE_PARAMS and
# ROUTE_ARGS, or ROUTE_ERROR to 404 or 405.
Router::match() {
  local method=$1 path=$2 i regex
  local -a names values allowed=()
  [[ $path == / ]] || path=${path%/}
  [[ $method == HEAD ]] && method=GET
  ROUTE_ACTION="" ROUTE_ERROR="" ROUTE_GROUP="web"
  ROUTE_ARGS=()
  for i in "${!ROUTES_URI[@]}"; do
    regex=$(Route::regex "${ROUTES_URI[$i]}")
    [[ $path =~ $regex ]] || continue
    if [[ ${ROUTES_METHOD[$i]} != "$method" ]]; then
      allowed+=("${ROUTES_METHOD[$i]}")
      continue
    fi
    values=("${BASH_REMATCH[@]:1}")
    [[ ${ROUTES_URI[$i]} =~ $regex ]]
    names=("${BASH_REMATCH[@]:1}")
    local j name
    for j in "${!names[@]}"; do
      name=${names[$j]//[\{\}]/}
      ROUTE_PARAMS[$name]=${values[$j]}
      ROUTE_ARGS+=("${values[$j]}")
    done
    ROUTE_ACTION=${ROUTES_ACTION[$i]}
    ROUTE_GROUP=${ROUTES_GROUP[$i]}
    ROUTE_NAME=${ROUTES_NAME[$i]}
    return 0
  done
  if ((${#allowed[@]})); then
    ROUTE_ERROR=405
  elif [[ -n $ROUTE_FALLBACK ]]; then
    ROUTE_ACTION=$ROUTE_FALLBACK
  else
    ROUTE_ERROR=404
  fi
}

Route::list() {
  local i
  printf '\n'
  for i in "${!ROUTES_URI[@]}"; do
    printf '  \e[1;%sm%-7s\e[0m %-28s %-18s \e[2m%s\e[0m\n' \
      "$(Route::method_color "${ROUTES_METHOD[$i]}")" "${ROUTES_METHOD[$i]}" "${ROUTES_URI[$i]}" \
      "${ROUTES_NAME[$i]}" "${ROUTES_ACTION[$i]}"
  done
  printf '\n  \e[2mShowing [%d] routes\e[0m\n\n' "${#ROUTES_URI[@]}"
}

Route::method_color() {
  case $1 in GET) echo 34 ;; POST) echo 33 ;; DELETE) echo 31 ;; *) echo 35 ;; esac
}
