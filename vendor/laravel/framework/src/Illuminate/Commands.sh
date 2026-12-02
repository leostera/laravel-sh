# The commands Artisan ships with.

Artisan::command list "List commands" Artisan::list
Artisan::command about "Display basic information about your application" Commands::about
Artisan::command serve "Serve the application on Bash Stack" Commands::serve
Artisan::command tinker "Interact with your application" Commands::tinker
Artisan::command test "Run the application tests" Commands::test
Artisan::command down "Put the application into maintenance mode" Commands::down
Artisan::command up "Bring the application out of maintenance mode" Commands::up
Artisan::command key:generate "Set the application key" Commands::key_generate
Artisan::command migrate "Run the database migrations" Commands::migrate
Artisan::command migrate:fresh "Drop all tables and re-run all migrations" Commands::migrate_fresh
Artisan::command migrate:rollback "Rollback the last database migration" Migrator::rollback
Artisan::command migrate:status "Show the status of each migration" Migrator::status
Artisan::command db:seed "Seed the database with records" Commands::seed
Artisan::command route:list "List all registered routes" Route::list
Artisan::command queue:work "Start processing jobs on the queue" Commands::queue_work
Artisan::command view:clear "Clear all compiled view files" Commands::view_clear
Artisan::command make:handler "Create a new handler" Commands::make_handler
Artisan::command make:model "Create a new model and its migration" Commands::make_model
Artisan::command make:migration "Create a new migration file" Commands::make_migration
Artisan::command make:job "Create a new job" Commands::make_job

Commands::about() {
  local row
  printf '\n'
  for row in \
    "Environment|" \
    "Application Name|${APP_NAME:-Laravel}" \
    "Laravel Bash Version|$LARAVEL_BASH_VERSION" \
    "Bash Stack Version|$(Console::bashstack_version)" \
    "GNU Bash Version|${BASH_VERSION}" \
    "SQLite Version|$(sqlite3 --version | cut -d' ' -f1)" \
    "Environment|${APP_ENV:-local}" \
    "Debug Mode|$([[ ${APP_DEBUG:-false} == true ]] && echo ENABLED || echo OFF)" \
    "URL|${APP_URL:-http://localhost:8000}" \
    "Maintenance Mode|$([[ -f storage/framework/down ]] && echo ENABLED || echo OFF)" \
    "Drivers|" \
    "Database|sqlite ($(DB::path))" \
    "Queue|file (FIFO wake-ups)" \
    "Session|file (Bash Stack)" \
    "Broadcasting|sse (Bash Stack pub/sub)" \
    "Routes|${#ROUTES_URI[@]}"; do
    if [[ $row == *"|" ]]; then
      printf '\n  \e[32;1m%s\e[0m\n' "${row%|}"
    else
      printf '  %s \e[2m%s\e[0m %s\n' "${row%%|*}" "$(Console::dots "${row%%|*}${row#*|}" 70)" "${row#*|}"
    fi
  done
  printf '\n'
}

Commands::serve() {
  local port=${PORT:-8000} arg
  for arg; do
    case $arg in --port=*) port=${arg#--port=} ;; esac
  done
  command -v tcpserver >/dev/null || {
    Console::error "tcpserver not found. Install ucspi-tcp (brew install ucspi-tcp)."
    return 1
  }
  Console::info "Server running on [http://127.0.0.1:$port]. Press Ctrl+C to stop the server"
  PORT=$port PROJECT_ROOT=$PWD CORE_SH="$PWD/vendor/bashstack/core.sh" CONFIG_SH="$PWD/bootstrap/bashstack.sh" \
    exec vendor/bashstack/start.sh
}

Commands::tinker() {
  local rc
  rc=$(mktemp)
  printf 'source bootstrap/app.sh\nPS1="\\[\\e[32m\\]>\\[\\e[0m\\] "\necho "Psy Shell v0.0.1 (GNU bash %s) -- the app is loaded, try: User::all"\n' "$BASH_VERSION" >"$rc"
  bash --rcfile "$rc" -i
  rm -f "$rc"
}

Commands::down() {
  mkdir -p storage/framework
  touch storage/framework/down
  Console::info "Application is now in maintenance mode."
}

Commands::up() {
  rm -f storage/framework/down
  Console::info "Application is now live."
}

Commands::key_generate() {
  local key
  [[ -f .env ]] || cp .env.example .env
  key="base64:$(head -c 32 /dev/urandom | base64)"
  if grep -q '^APP_KEY=' .env; then
    sed -i.bak "s|^APP_KEY=.*|APP_KEY=$key|" .env && rm -f .env.bak
  else
    printf 'APP_KEY=%s\n' "$key" >>.env
  fi
  Console::info "Application key set successfully."
}

Commands::migrate() {
  Console::info "Running migrations."
  Migrator::migrate || return 1
  [[ " $* " == *" --seed "* ]] && Commands::seed
  printf '\n'
}

Commands::migrate_fresh() {
  rm -f "$(DB::path)"
  Console::info "Dropping all tables."
  Commands::migrate "$@"
}

Commands::seed() {
  Console::info "Seeding database."
  local file
  for file in database/seeders/*.sh; do source "$file"; done
  Console::task DatabaseSeeder DatabaseSeeder::run
}

Commands::queue_work() {
  local stop=false
  [[ " $* " == *" --stop-when-empty "* ]] && stop=true
  Queue::work "$stop"
}

Commands::view_clear() {
  rm -rf storage/framework/views
  Console::info "Compiled views cleared successfully."
}

Commands::make() {
  local path=$1 content=$2
  [[ -e $path ]] && {
    Console::error "$path already exists."
    return 1
  }
  mkdir -p "$(dirname "$path")"
  printf '%s\n' "$content" >"$path"
  Console::info "[$path] created successfully."
}

Commands::make_handler() {
  local name
  name=$(Str::snake "${1:?Usage: artisan make:handler <name>}")
  Commands::make "handlers/$name.sh" "# Handlers for /$name.

$name::index() {
  view welcome
}"
}

Commands::make_model() {
  local model=${1:?Usage: artisan make:model <Name>} table
  table="$(Str::snake "$model")s"
  Commands::make "models/$(Str::snake "$model").sh" "Model::define $model $table fillable=\"\" hidden=\"\"" &&
    Commands::make_migration "create_${table}_table"
}

Commands::make_migration() {
  local name=${1:?Usage: artisan make:migration <name>} table
  table=${name#create_}
  table=${table%_table}
  Commands::make "database/migrations/$(date '+%Y_%m_%d_%H%M%S')_$name.sh" "up() {
  Schema::create $table <<'BLUEPRINT'
    id
    timestamps
BLUEPRINT
}

down() {
  Schema::drop_if_exists $table
}"
}

Commands::make_job() {
  local job=${1:?Usage: artisan make:job <Name>}
  Commands::make "jobs/$(Str::snake "$job").sh" "$job::handle() {
  Log::info \"$job ran with: \$*\"
}"
}

# Like phpunit.xml: a separate environment and database for tests.
Commands::test() {
  rm -rf storage/framework/testing
  APP_ENV=testing DB_DATABASE=storage/framework/testing/database.sqlite \
    QUEUE_DIR=storage/framework/testing/jobs QUEUE_FIFO=storage/framework/testing/queue.fifo \
    MAIL_LOG=storage/framework/testing/mail.log \
    bash -c 'source bootstrap/app.sh && Testing::run'
}
