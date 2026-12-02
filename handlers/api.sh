api::version() {
  json "$(jq -nc \
    --arg laravel "$LARAVEL_BASH_VERSION" \
    --arg bashstack "$(Console::bashstack_version)" \
    --arg bash "$BASH_VERSION" \
    '{laravel: $laravel, bashstack: $bashstack, bash: $bash}')"
}

api::users_index() {
  User::latest | get | json
}

api::users_show() {
  User::find_or_fail "$1" | json
}

api::users_store() {
  validate \
    'name=required|max:255' \
    'email=required|email|unique:users,email' \
    'password=required|min:8'

  local user
  user=$(User::create \
    name="$(request::input name)" \
    email="$(request::input email)" \
    password="$(Hash::make "$(request::input password)")")
  Event::dispatch UserRegistered "$user"

  response::status 201
  json "$user"
}

api::users_destroy() {
  User::find_or_fail "$1" >/dev/null
  User::destroy "$1"
  json '{"message":"Deleted."}'
}
