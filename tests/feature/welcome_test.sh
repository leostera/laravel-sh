test_it_shows_the_welcome_page() {
  GET /
  assert_status 200
  assert_see "Let's get started"
  assert_see "No users yet"
}

test_it_lists_users_escaped() {
  User::create name="<script>alert(1)</script>" email=xss@example.com password=x >/dev/null
  GET /
  assert_see "&lt;script&gt;alert(1)&lt;/script&gt;"
  assert_dont_see "<script>alert(1)"
}

test_the_health_check_is_up() {
  GET /up
  assert_status 200
  assert_see "Application up"
}

test_unknown_routes_are_404() {
  GET /this/does/not/exist
  assert_status 404
  assert_see "Not Found"
}

test_wrong_methods_are_405() {
  DELETE /
  assert_status 405
}

test_broken_handlers_render_ignition() {
  GET /oops
  assert_status 500
  assert_see "definitely_not_a_command"
}

test_home_redirects_to_root() {
  GET /home
  assert_redirect /
}

test_links_follow_the_proxy_prefix() {
  TEST_PREFIX=/vm/laravel/http GET /
  assert_see 'href="/vm/laravel/http/static/app.css"'
  assert_see 'action="/vm/laravel/http/users"'
  assert_see 'href="/vm/laravel/http/about"'
}

test_redirects_follow_the_proxy_prefix() {
  TEST_PREFIX=/vm/laravel/http GET /home
  assert_redirect /vm/laravel/http/
}

# Bash Stack strips trailing newlines from a page's output, so an empty body
# would cut the blank line that ends the headers.
test_redirects_have_a_body() {
  GET /home
  assert_see "Redirecting to"
}

test_a_public_prefix_overrides_the_forwarded_one() {
  TEST_PREFIX=/vm/laravel/http TEST_PUBLIC_PREFIX=/ GET /
  assert_see 'href="/static/app.css"'
}
