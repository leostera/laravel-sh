test_the_version_endpoint_reports_versions() {
  GET /api/version
  assert_status 200
  assert_json .laravel "$LARAVEL_BASH_VERSION"
  assert_json .bashstack v0.7.0
}

test_users_can_be_created_over_json() {
  POST_JSON /api/users '{"name":"Nuno","email":"nuno@laravel.com","password":"pest-is-great"}'
  assert_status 201
  assert_json .email nuno@laravel.com
  assert_json .password null
}

test_invalid_json_input_is_422() {
  POST_JSON /api/users '{"email":"nope"}'
  assert_status 422
  assert_json '.errors.name[0]' "The name field is required."
  assert_json '.errors.email[0]' "The email field must be a valid email address."
}

test_emails_must_be_unique() {
  User::create name=Nuno email=nuno@laravel.com password=x >/dev/null
  POST_JSON /api/users '{"name":"Nuno","email":"nuno@laravel.com","password":"pest-is-great"}'
  assert_status 422
  assert_json '.errors.email[0]' "The email has already been taken."
}

test_missing_users_are_json_404s() {
  GET /api/users/42
  assert_status 404
  assert_json .message "No query results for model [User] 42"
}

test_users_can_be_deleted_over_json() {
  local id
  id=$(User::create name=Nuno email=nuno@laravel.com password=x | jq -r .id)
  TEST_ACCEPT=application/json DELETE "/api/users/$id"
  assert_status 200
  assert_database_missing users email nuno@laravel.com
}
