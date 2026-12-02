# One key=value per line; factory User 10 creates ten.
UserFactory::definition() {
  local name
  name=$(fake::name)
  printf '%s\n' "name=$name" "email=$(fake::email "$name")" "password=$(Hash::make password)"
}
