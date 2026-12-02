users::store() {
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

  session::flash status "Welcome aboard, $(data_get "$user" name)!"
  redirect "$(route welcome)"
}

users::show() {
  local user
  user=$(User::find_or_fail "$1")
  view users.show user="$user"
}

users::destroy() {
  User::find_or_fail "$1" >/dev/null
  User::destroy "$1"
  session::flash status "User deleted."
  redirect "$(route welcome)"
}
