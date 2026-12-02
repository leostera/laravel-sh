# Illuminate\Validation, in Bash.
#
#   validate 'name=required|max:255' 'email=required|email|unique:users,email'
#
# On failure a JSON request gets a 422 with Laravel's error shape. A form
# request is redirected back with the errors and its old input flashed, which
# views read with @error and old.

Validator::check() {
  local rule=$1 field=$2 value=$3 arg=$4
  local label=${field//_/ }
  case $rule in
    required) [[ -n $value ]] || echo "The $label field is required." ;;
    string) ;;
    email) [[ $value =~ ^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$ ]] || echo "The $label field must be a valid email address." ;;
    numeric) [[ $value =~ ^-?[0-9]+(\.[0-9]+)?$ ]] || echo "The $label field must be a number." ;;
    min) ((${#value} >= arg)) || echo "The $label field must be at least $arg characters." ;;
    max) ((${#value} <= arg)) || echo "The $label field must not be greater than $arg characters." ;;
    in) [[ ",$arg," == *",$value,"* ]] || echo "The selected $label is invalid." ;;
    confirmed) [[ $value == "$(request::input "${field}_confirmation")" ]] || echo "The $label field confirmation does not match." ;;
    unique)
      local table=${arg%%,*} column=${arg#*,}
      [[ $column == "$arg" ]] && column=$field
      (($(Builder::new "$table" "" | where "$column" = "$value" | count) == 0)) || echo "The $label has already been taken."
      ;;
    *) echo "Unknown validation rule [$rule]." ;;
  esac
}

validate() {
  local spec field rules rule value message
  local -a list
  local -A errors=()
  for spec in "$@"; do
    field=${spec%%=*}
    rules=${spec#*=}
    value=$(request::input "$field")
    IFS='|' read -ra list <<<"$rules"
    for rule in "${list[@]}"; do
      [[ -z $value && $rules != *required* ]] && break
      message=$(Validator::check "${rule%%:*}" "$field" "$value" "$([[ $rule == *:* ]] && printf '%s' "${rule#*:}")")
      if [[ -n $message ]]; then
        errors[$field]=$message
        break
      fi
    done
  done
  ((${#errors[@]} == 0)) && return 0

  local -a args=()
  for field in "${!errors[@]}"; do args+=(--arg "$field" "${errors[$field]}"); done
  local errors_json
  errors_json=$(jq -nc '$ARGS.named | map_values([.])' "${args[@]}")

  if request::wants_json; then
    response::status 422
    response::header Content-Type application/json
    response::halt "$(jq -nc --argjson e "$errors_json" '{message: ($e | to_entries[0].value[0]), errors: $e}')"
  fi
  session::flash errors "$errors_json"
  session::flash old "$(request::all)"
  back
}
