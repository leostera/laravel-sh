# Illuminate\Database, in Bash: DB, Schema, migrations and Eloquent.
#
# The database is SQLite through the sqlite3 CLI. Rows travel as JSON.
#
# Eloquent's fluent query builder becomes a Unix pipeline. Each stage reads the
# query so far as JSON on stdin and writes it back out, and a terminal stage
# (get, first, count, pluck, delete) runs it:
#
#   User::query | where email = leo@example.com | latest | limit 5 | get
#
# SQL is assembled by jq, which quotes every value and only accepts plain
# identifiers, so input never reaches SQLite unquoted.

declare -A MODEL_TABLE=() MODEL_FILLABLE=() MODEL_HIDDEN=()

DB::path() {
  printf '%s' "${DB_DATABASE:-database/database.sqlite}"
}

DB::sqlite() {
  sqlite3 -bail -cmd '.timeout 5000' "$(DB::path)" "$@"
}

DB::statement() {
  DB::sqlite "$1" >/dev/null
}

# DB::select SQL: rows as a compact JSON array.
DB::select() {
  local out
  out=$(DB::sqlite -json "$1") || return 1
  jq -c . <<<"${out:-[]}"
}

DB::scalar() {
  DB::sqlite "$1"
}

# The jq half of the query builder: SQL quoting and the SELECT compiler.
DB_JQ_PRELUDE='
def ident: if test("^[A-Za-z_][A-Za-z0-9_]*$") then "\"" + . + "\"" else error("invalid identifier: " + .) end;
def lit: if . == null then "NULL" elif type == "number" then tostring else "'"'"'" + (tostring | gsub("'"'"'"; "'"'"''"'"'")) + "'"'"'" end;
def op: if IN("=", "!=", "<", ">", "<=", ">=", "like") then . else error("invalid operator: " + .) end;
def wheres: if (.wheres | length) == 0 then "" else " where " + (.wheres | map((.[0] | ident) + " " + (.[1] | op) + " " + (.[2] | lit)) | join(" and ")) end;
def orders: if (.orders | length) == 0 then "" else " order by " + (.orders | map((.[0] | ident) + " " + (if .[1] == "desc" then "desc" else "asc" end)) | join(", ")) end;
def limit: if .limit == null then "" else " limit " + (.limit | tonumber | tostring) end;
'

Builder::new() {
  jq -nc --arg t "$1" --arg m "$2" '{table: $t, model: $m, wheres: [], orders: [], limit: null}'
}

Builder::sql() {
  jq -r "$DB_JQ_PRELUDE"' "select " + ($select // "*") + " from " + (.table | ident) + wheres + orders + limit' --arg select "${2:-*}" <<<"$1"
}

# where COLUMN [OPERATOR] VALUE
where() {
  local q
  q=$(cat)
  if (($# == 2)); then set -- "$1" = "$2"; fi
  jq -c --arg c "$1" --arg o "$2" --arg v "$3" '.wheres += [[$c, $o, $v]]' <<<"$q"
}

order_by() {
  local q
  q=$(cat)
  jq -c --arg c "$1" --arg d "${2:-asc}" '.orders += [[$c, $d]]' <<<"$q"
}

latest() { order_by "${1:-created_at}" desc | order_by id desc; }
oldest() { order_by "${1:-created_at}" asc; }

limit() {
  local q
  q=$(cat)
  jq -c --arg n "$1" '.limit = ($n | tonumber)' <<<"$q"
}

take() { limit "$@"; }

Model::hide() {
  local model=$1 hidden=${MODEL_HIDDEN[$1]:-}
  if [[ -z $hidden ]]; then cat; return; fi
  jq -c --arg h "$hidden" '($h | split(" ")) as $hidden | map(with_entries(select(.key as $k | $hidden | index($k) | not)))'
}

get() {
  local q sql model
  q=$(cat)
  sql=$(Builder::sql "$q") || return 1
  model=$(jq -r .model <<<"$q")
  DB::select "$sql" | Model::hide "$model"
}

first() {
  limit 1 | get | jq -c '.[0] // empty'
}

count() {
  local q
  q=$(cat)
  DB::scalar "$(Builder::sql "$q" 'count(*)')"
}

exists() {
  (($(count) > 0))
}

pluck() {
  get | jq -r --arg c "$1" '.[][$c] | if type == "string" then . else tojson end'
}

# delete: deletes every row the query matches.
delete() {
  local q sql
  q=$(cat)
  sql=$(jq -r "$DB_JQ_PRELUDE"' "delete from " + (.table | ident) + wheres' <<<"$q") || return 1
  DB::statement "$sql"
}

# Model::args KEY=VALUE...: a JSON object, keeping only fillable keys.
Model::attributes() {
  local model=$1 kv key
  shift
  local -a args=()
  for kv in "$@"; do
    key=${kv%%=*}
    [[ " ${MODEL_FILLABLE[$model]:-} " == *" $key "* ]] || continue
    args+=(--arg "$key" "${kv#*=}")
  done
  jq -nc '$ARGS.named' "${args[@]}"
}

Model::create() {
  local model=$1 attrs sql
  shift
  attrs=$(Model::attributes "$model" "$@" | jq -c --arg now "$(now)" '. + {created_at: $now, updated_at: $now}')
  sql=$(jq -r "$DB_JQ_PRELUDE"' "insert into " + ($t | ident) + " (" + (keys_unsorted | map(ident) | join(", ")) + ") values (" + ([.[] | lit] | join(", ")) + ") returning *"' \
    --arg t "${MODEL_TABLE[$model]}" <<<"$attrs") || return 1
  DB::select "$sql" | Model::hide "$model" | jq -c '.[0]'
}

Model::update() {
  local model=$1 id=$2 attrs sql
  shift 2
  attrs=$(Model::attributes "$model" "$@" | jq -c --arg now "$(now)" '. + {updated_at: $now}')
  sql=$(jq -r "$DB_JQ_PRELUDE"' "update " + ($t | ident) + " set " + (to_entries | map((.key | ident) + " = " + (.value | lit)) | join(", ")) + " where id = " + ($id | lit) + " returning *"' \
    --arg t "${MODEL_TABLE[$model]}" --arg id "$id" <<<"$attrs") || return 1
  DB::select "$sql" | Model::hide "$model" | jq -c '.[0] // empty'
}

# Model::define MODEL TABLE fillable="a b" hidden="c": generates the static
# methods Laravel gives every model.
Model::define() {
  local model=$1 table=$2 kv
  shift 2
  [[ $model =~ ^[A-Z][A-Za-z0-9]*$ ]] || return 1
  MODEL_TABLE[$model]=$table
  for kv in "$@"; do
    case $kv in
      fillable=*) MODEL_FILLABLE[$model]=${kv#*=} ;;
      hidden=*) MODEL_HIDDEN[$model]=${kv#*=} ;;
    esac
  done
  eval "
    $model::query() { Builder::new $table $model; }
    $model::all() { $model::query | get; }
    $model::where() { $model::query | where \"\$@\"; }
    $model::latest() { $model::query | latest \"\$@\"; }
    $model::count() { $model::query | count; }
    $model::find() { $model::query | where id = \"\$1\" | first; }
    $model::find_or_fail() {
      local row
      row=\$($model::find \"\$1\")
      [[ -n \$row ]] || abort 404 \"No query results for model [$model] \$1\"
      printf '%s\n' \"\$row\"
    }
    $model::create() { Model::create $model \"\$@\"; }
    $model::update() { Model::update $model \"\$@\"; }
    $model::destroy() { local id; for id; do $model::query | where id = \"\$id\" | delete; done; }
  "
}

# factory MODEL [COUNT] [key=value...]: create rows from database/factories.
factory() {
  local model=$1 count=${2:-1} i
  shift 2 2>/dev/null || shift $#
  local -a attrs
  for ((i = 0; i < count; i++)); do
    mapfile -t attrs < <("${model}Factory::definition")
    "$model::create" "${attrs[@]}" "$@"
  done
}

fake::name() {
  local -a first=(Taylor Jess Nuno Mohamed Dries Joe Tim Ian Leo Brian Steve Linus Chet)
  local -a last=(Otwell Archer Maduro Said Vints Dixon MacDonald Landsman Ostera Fox Bourne Torvalds Ramey)
  printf '%s %s' "${first[RANDOM % ${#first[@]}]}" "${last[RANDOM % ${#last[@]}]}"
}

fake::email() {
  printf '%s.%s@example.com' "$(Str::slug "$1")" "$RANDOM"
}

# Schema::create TABLE <<BLUEPRINT: one column per line, Laravel style:
#
#   id
#   string email unique
#   timestamp email_verified_at nullable
#   boolean done default=0
#   timestamps
Schema::create() {
  local table=$1 type name modifiers sqltype col
  local -a cols=()
  while read -r type name modifiers; do
    [[ -z $type || $type == \#* ]] && continue
    case $type in
      id) cols+=('"id" integer primary key autoincrement') && continue ;;
      timestamps) cols+=('"created_at" text' '"updated_at" text') && continue ;;
      rememberToken) cols+=('"remember_token" text') && continue ;;
      string | text | timestamp | date) sqltype=text ;;
      integer | bigInteger | foreignId | boolean) sqltype=integer ;;
      float | decimal) sqltype=real ;;
      *) printf 'Unknown column type [%s]\n' "$type" >&2 && return 1 ;;
    esac
    col="\"$name\" $sqltype"
    [[ " $modifiers " == *" nullable "* ]] || col+=" not null"
    [[ " $modifiers " == *" unique "* ]] && col+=" unique"
    [[ $modifiers =~ default=([^ ]+) ]] && col+=" default ${BASH_REMATCH[1]}"
    [[ $modifiers =~ constrained=([^ ]+) ]] && col+=" references \"${BASH_REMATCH[1]}\"(\"id\") on delete cascade"
    cols+=("$col")
  done
  local IFS=,
  DB::statement "create table \"$table\" (${cols[*]})"
}

Schema::drop_if_exists() {
  DB::statement "drop table if exists \"$1\""
}

Migrator::ensure_table() {
  mkdir -p "$(dirname "$(DB::path)")"
  DB::statement 'create table if not exists migrations (id integer primary key autoincrement, migration text not null, batch integer not null)'
}

Migrator::ran() {
  DB::scalar 'select migration from migrations'
}

Migrator::migrate() {
  Migrator::ensure_table
  local batch file name ran
  ran=$(Migrator::ran)
  batch=$(($(DB::scalar 'select coalesce(max(batch), 0) from migrations') + 1))
  local pending=0
  for file in database/migrations/*.sh; do
    name=$(basename "$file" .sh)
    grep -qxF "$name" <<<"$ran" && continue
    pending=1
    Console::task "$name" "( source '$file' && up )" || return 1
    DB::statement "insert into migrations (migration, batch) values ('$name', $batch)"
  done
  ((pending)) || Console::info "Nothing to migrate."
}

Migrator::rollback() {
  Migrator::ensure_table
  local batch name
  batch=$(DB::scalar 'select coalesce(max(batch), 0) from migrations')
  ((batch > 0)) || {
    Console::info "Nothing to rollback."
    return 0
  }
  while read -r name; do
    Console::task "$name" "( source 'database/migrations/$name.sh' && down )" || return 1
    DB::statement "delete from migrations where migration = '$name'"
  done < <(DB::scalar "select migration from migrations where batch = $batch order by id desc")
}

Migrator::status() {
  Migrator::ensure_table
  local file name ran batch
  ran=$(Migrator::ran)
  printf '\n  \e[2m%-60s %s\e[0m\n' "Migration name" "Batch / Status"
  for file in database/migrations/*.sh; do
    name=$(basename "$file" .sh)
    if grep -qxF "$name" <<<"$ran"; then
      batch=$(DB::scalar "select batch from migrations where migration = '$name'")
      printf '  %-60s \e[32m[%s] Ran\e[0m\n' "$name" "$batch"
    else
      printf '  %-60s \e[33mPending\e[0m\n' "$name"
    fi
  done
  printf '\n'
}
