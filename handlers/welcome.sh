welcome::show() {
  view welcome \
    users="$(User::latest | limit 10 | get)" \
    user_count="$(User::count)" \
    status="$(session::get status)"
}

welcome::oops() {
  local answer=42
  definitely_not_a_command --with-feeling "$answer"
}
