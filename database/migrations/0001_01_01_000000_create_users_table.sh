up() {
  Schema::create users <<'BLUEPRINT'
    id
    string name
    string email unique
    timestamp email_verified_at nullable
    string password
    rememberToken
    timestamps
BLUEPRINT
}

down() {
  Schema::drop_if_exists users
}
