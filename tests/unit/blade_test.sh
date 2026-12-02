test_blade_escapes_and_reads_json() {
  local out
  out=$(view::render users.item user='{"id":7,"name":"A & B","email":"a@b.c"}')
  [[ $out == *'href="/users/7"'* && $out == *'A &amp; B'* ]] || Testing::fail "Got: $out"
}

test_the_query_builder_is_a_pipeline() {
  User::create name=One email=one@example.com password=x >/dev/null
  User::create name=Two email=two@example.com password=x >/dev/null
  [[ $(User::query | where name = Two | pluck email) == two@example.com ]] || Testing::fail "where | pluck"
  [[ $(User::query | where id '>' 0 | count) == 2 ]] || Testing::fail "count"
  [[ $(User::latest | first | jq -r .name) == Two ]] || Testing::fail "latest | first"
}

test_the_query_builder_quotes_values() {
  User::create name="O'Reilly" email=or@example.com password=x >/dev/null
  [[ $(User::where name "O'Reilly" | count) == 1 ]] || Testing::fail "quoting"
  [[ $(User::where name "x' or '1'='1" | count) == 0 ]] || Testing::fail "injection"
}

test_named_routes_fill_parameters() {
  [[ $(route users.show 42) == /users/42 ]] || Testing::fail "route users.show 42"
}
