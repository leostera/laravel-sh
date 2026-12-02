# sse
# Bash Stack streams pub/sub topic <channel> to the browser as Server-Sent
# Events. broadcast CHANNEL EVENT HTML publishes to it.
topic() {
  [[ ${PATH_VARS[channel]} =~ ^[A-Za-z0-9_.-]+$ ]] && printf '%s' "${PATH_VARS[channel]}"
}
