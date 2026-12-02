SendWelcomeEmail::handle() {
  local user
  user=$(User::find "$1")
  [[ -n $user ]] || return 1
  Mail::send "$(data_get "$user" email)" "Welcome to ${APP_NAME:-Laravel}!" \
    "Hi $(data_get "$user" name), thanks for signing up. Your app is written in Bash. We're sorry."
}
