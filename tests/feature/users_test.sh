test_a_user_can_register() {
  POST /users name=Taylor email=taylor@laravel.com password=secret-password
  assert_redirect /
  assert_database_has users email taylor@laravel.com
}

test_registration_queues_a_welcome_email() {
  POST /users name=Taylor email=taylor@laravel.com password=secret-password
  ls "$QUEUE_DIR"/*.job >/dev/null 2>&1 || Testing::fail "Expected a queued job."
  Queue::work true >/dev/null
  grep -q "To: taylor@laravel.com" "$MAIL_LOG" || Testing::fail "Expected a welcome email."
}

test_registration_is_validated() {
  POST /users name= email=not-an-email password=short
  assert_status 302
  assert_database_missing users email not-an-email
}

test_a_user_page_shows_the_user() {
  local id
  id=$(User::create name=Jess email=jess@example.com password=x | jq -r .id)
  GET "/users/$id"
  assert_status 200
  assert_see "jess@example.com"
}

test_a_missing_user_is_404() {
  GET /users/999
  assert_status 404
}

test_a_user_can_be_deleted_with_method_spoofing() {
  local id
  id=$(User::create name=Jess email=jess@example.com password=x | jq -r .id)
  POST "/users/$id" _method=DELETE
  assert_redirect /
  assert_database_missing users email jess@example.com
}
