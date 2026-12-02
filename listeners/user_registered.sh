Event::listen UserRegistered Listeners::send_welcome_email
Event::listen UserRegistered Listeners::broadcast_user

Listeners::send_welcome_email() {
  dispatch SendWelcomeEmail "$(data_get "$1" id)"
}

# Every open welcome page prepends the new user, live.
Listeners::broadcast_user() {
  broadcast users user.registered "$(view::render users.item user="$1")"
}
