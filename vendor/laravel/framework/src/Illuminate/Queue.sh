# Illuminate\Queue, Illuminate\Events and Illuminate\Broadcasting, in Bash.
#
# Queue: one file per job in storage/framework/jobs, the job name then one
# argument per line. dispatch writes a line to a FIFO to wake the worker, so
# `artisan queue:work` blocks on a read instead of polling.
#
# Broadcasting rides on Bash Stack's pub/sub: every open Server-Sent Events
# connection to /broadcasting/<channel> owns a FIFO under pubsub/<channel>.
# BROADCAST_CONNECTION=none turns it off.

QUEUE_DIR=${QUEUE_DIR:-storage/framework/jobs}
QUEUE_FIFO=${QUEUE_FIFO:-storage/framework/queue.fifo}

declare -A EVENT_LISTENERS=()

# dispatch JOB [ARG...]: queue JOB; JOB::handle ARG... runs on the worker.
dispatch() {
  local job=$1 id
  shift
  mkdir -p "$QUEUE_DIR"
  id="${EPOCHREALTIME/./}-$RANDOM"
  printf '%s\n' "$job" "$@" >"$QUEUE_DIR/$id.tmp"
  mv "$QUEUE_DIR/$id.tmp" "$QUEUE_DIR/$id.job"
  if [[ -p $QUEUE_FIFO ]]; then
    local fd
    exec {fd}<>"$QUEUE_FIFO"
    printf '\n' >&"$fd"
    exec {fd}>&-
  fi
  Log::info "Queued [$job] as $id"
}

# dispatch_sync JOB [ARG...]: run the job now, in this process.
dispatch_sync() {
  local job=$1
  shift
  "$job::handle" "$@"
}

Queue::work_once() {
  local file claimed job started
  local -a lines
  local worked=1
  for file in "$QUEUE_DIR"/*.job; do
    [[ -f $file ]] || continue
    claimed="${file%.job}.processing"
    mv "$file" "$claimed" 2>/dev/null || continue
    mapfile -t lines <"$claimed"
    job=${lines[0]}
    started=$EPOCHREALTIME
    printf '  \e[2m%s\e[0m %s \e[2m%s\e[0m \e[33mRUNNING\e[0m\n' "$(date '+%F %T')" "App\\Jobs\\$job" "$(Console::dots "App\\Jobs\\$job" 60)"
    if ("$job::handle" "${lines[@]:1}"); then
      printf '  \e[2m%s\e[0m %s \e[2m%s %s\e[0m \e[32mDONE\e[0m\n' "$(date '+%F %T')" "App\\Jobs\\$job" "$(Console::dots "App\\Jobs\\$job" 52)" "$(Console::ms "$started")"
      rm -f "$claimed"
    else
      printf '  \e[2m%s\e[0m %s \e[2m%s %s\e[0m \e[31mFAIL\e[0m\n' "$(date '+%F %T')" "App\\Jobs\\$job" "$(Console::dots "App\\Jobs\\$job" 52)" "$(Console::ms "$started")"
      mkdir -p storage/framework/failed_jobs
      mv "$claimed" storage/framework/failed_jobs/
    fi
    worked=0
  done
  return $worked
}

Queue::work() {
  local stop_when_empty=$1
  mkdir -p "$QUEUE_DIR"
  [[ -p $QUEUE_FIFO ]] || mkfifo "$QUEUE_FIFO"
  local fd _
  exec {fd}<>"$QUEUE_FIFO"
  [[ $stop_when_empty == true ]] || Console::info "Processing jobs from the [file] queue."
  while :; do
    while Queue::work_once; do :; done
    [[ $stop_when_empty == true ]] && return 0
    read -r -u "$fd" _
  done
}

# Event::listen EVENT LISTENER, Event::dispatch EVENT [PAYLOAD...]
Event::listen() {
  EVENT_LISTENERS[$1]+="$2 "
}

Event::dispatch() {
  local name=$1 listener
  shift
  for listener in ${EVENT_LISTENERS[$name]:-}; do
    "$listener" "$@"
  done
}

# broadcast CHANNEL EVENT HTML: push HTML to every browser on CHANNEL.
broadcast() {
  local channel=$1 name=$2 data=${3//$'\n'/}
  local -a pipes
  [[ $channel =~ ^[A-Za-z0-9_.-]+$ ]] || return 1
  [[ ${BROADCAST_CONNECTION:-sse} == none ]] && return 0
  mapfile -t pipes < <(find "pubsub/$channel" -type p 2>/dev/null)
  ((${#pipes[@]})) || return 0
  # A FIFO whose browser left blocks the writer, so never wait long on one.
  printf 'event: %s\ndata: %s\n\n' "$name" "$data" | timeout 2 tee "${pipes[@]}" >/dev/null || true
}
