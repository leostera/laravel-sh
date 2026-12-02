DatabaseSeeder::run() {
  factory User 10 >/dev/null
  User::create name="Test User" email=test@example.com password="$(Hash::make password)" >/dev/null
}
