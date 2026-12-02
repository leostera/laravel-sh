# Illuminate\View, in Bash: Blade.
#
# Like the real thing, Blade compiles each template once into plain code (Bash
# instead of PHP), caches it in storage/framework/views, and recompiles when the
# template changes. Expressions inside {{ }} are Bash, with two sugars:
#
#   {{ $user->name }}       reads a field out of a JSON value (data_get)
#   {{ $name ?? 'Guest' }}  falls back when the variable is empty
#
# Supported directives, each on a line of its own: @if @elseif @else @endif,
# @foreach @endforeach, @forelse @empty @endforelse, @extends @section
# @endsection @include, @csrf, @method, @error @enderror, @bash @endbash, and
# {{-- comments --}}. @yield also works inline.

view::path() {
  printf 'resources/views/%s.blade.html' "${1//.//}"
}

# view::render NAME [key=value...]
view::render() {
  local __view=$1 __src __compiled
  shift
  __src=$(view::path "$__view")
  [[ -f $__src ]] || {
    printf 'View [%s] not found.\n' "$__view" >&2
    return 1
  }
  __compiled="storage/framework/views/${__view}.sh"
  if [[ ! -f $__compiled || $__src -nt $__compiled ]]; then
    mkdir -p storage/framework/views
    blade::compile "$__src" >"$__compiled.$$" && mv "$__compiled.$$" "$__compiled"
  fi
  declare -p __BLADE_SECTIONS &>/dev/null || local -A __BLADE_SECTIONS=()
  local __kv
  for __kv in "$@"; do
    [[ ${__kv%%=*} =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || continue
    local "$__kv"
  done
  source "$__compiled"
}

blade::quote() {
  local s=$1
  s=${s//\\/\\\\}
  s=${s//\"/\\\"}
  s=${s//\$/\\\$}
  s=${s//\`/\\\`}
  printf '%s' "$s"
}

# blade::expr EXPR: turn a Blade expression into a Bash word.
blade::expr() {
  local expr=$1
  expr="${expr#"${expr%%[![:space:]]*}"}"
  expr="${expr%"${expr##*[![:space:]]}"}"
  if [[ $expr =~ ^\$([A-Za-z_][A-Za-z0-9_]*)\ \?\?\ \'(.*)\'$ ]]; then
    printf '${%s:-%s}' "${BASH_REMATCH[1]}" "$(blade::quote "${BASH_REMATCH[2]}")"
    return
  fi
  while [[ $expr =~ \$([A-Za-z_][A-Za-z0-9_]*)-\>([A-Za-z_][A-Za-z0-9_.]*) ]]; do
    expr=${expr/"${BASH_REMATCH[0]}"/"\$(data_get \"\$${BASH_REMATCH[1]}\" ${BASH_REMATCH[2]})"}
  done
  printf '%s' "$expr"
}

blade::arg() {
  local a=$1
  a=${a#*\(}
  a=${a%\)*}
  a=${a//\'/}
  a=${a//\"/}
  printf '%s' "$a"
}

blade::compile_line() {
  local rest=$1 out="" op best bestop pre expr
  while :; do
    best=-1
    for op in '{{' '{!!' '@yield('; do
      pre=${rest%%"$op"*}
      [[ $pre == "$rest" ]] && continue
      if ((best < 0 || ${#pre} < best)); then
        best=${#pre}
        bestop=$op
      fi
    done
    if ((best < 0)); then
      out+=$(blade::quote "$rest")
      break
    fi
    out+=$(blade::quote "${rest:0:best}")
    rest=${rest:best+${#bestop}}
    case $bestop in
      '{{')
        expr=${rest%%'}}'*}
        rest=${rest#*'}}'}
        out+="\$(e \"$(blade::expr "$expr")\")"
        ;;
      '{!!')
        expr=${rest%%'!!}'*}
        rest=${rest#*'!!}'}
        out+="$(blade::expr "$expr")"
        ;;
      '@yield(')
        expr=${rest%%')'*}
        rest=${rest#*')'}
        out+="\${__BLADE_SECTIONS[$(blade::arg "($expr)")]:-}"
        ;;
    esac
  done
  printf 'printf "%%s\\n" "%s"\n' "$out"
}

# A view that @extends a layout only contributes its sections, so everything
# it prints outside them is discarded, like in Laravel.
blade::compile() {
  local compiled extends
  compiled=$(blade::compile_body "$1")
  extends=$(sed -n 's/^#extends //p' <<<"$compiled")
  printf '# Compiled from %s. Do not edit.\n' "$1"
  if [[ -z $extends ]]; then
    printf '%s\n' "$compiled"
  else
    printf '{\n%s\n} >/dev/null\nview::render %q\n' "$compiled" "$extends"
  fi
}

blade::compile_body() {
  local line trimmed arg raw=0 depth=0
  local -a closers=()
  while IFS= read -r line || [[ -n $line ]]; do
    trimmed="${line#"${line%%[![:space:]]*}"}"
    trimmed="${trimmed%"${trimmed##*[![:space:]]}"}"
    if ((raw)); then
      [[ $trimmed == @endbash ]] && raw=0 && continue
      printf '%s\n' "$line"
      continue
    fi
    case $trimmed in
      '{{--'*'--}}') ;;
      @bash) raw=1 ;;
      @if\(*\)) printf 'if %s; then\n' "$(blade::expr "${trimmed:4:${#trimmed}-5}")" ;;
      @elseif\(*\)) printf 'elif %s; then\n' "$(blade::expr "${trimmed:8:${#trimmed}-9}")" ;;
      @else) printf 'else\n' ;;
      @endif | @enderror) printf 'fi\n' ;;
      @foreach\(*\) | @forelse\(*\))
        arg=${trimmed#*\(}
        arg=${arg%\)}
        depth=$((depth + 1))
        printf '__loop_%d=0\nwhile IFS= read -r %s; do\n__loop_%d=1\n' "$depth" "${arg##* as \$}" "$depth"
        closers+=("done < <(blade::each \"${arg%% as *}\")")
        ;;
      @endforeach)
        printf '%s\n' "${closers[-1]}"
        unset 'closers[-1]'
        depth=$((depth - 1))
        ;;
      @empty)
        printf '%s\nif ((!__loop_%d)); then\n' "${closers[-1]}" "$depth"
        unset 'closers[-1]'
        ;;
      @endforelse)
        printf 'fi\n'
        depth=$((depth - 1))
        ;;
      @extends\(*\)) printf '#extends %s\n' "$(blade::arg "$trimmed")" ;;
      @section\(*,*\))
        arg=$(blade::arg "$trimmed")
        printf '__BLADE_SECTIONS[%s]=%q\n' "${arg%%,*}" "$(printf '%s' "${arg#*,}" | sed 's/^ *//')"
        ;;
      @section\(*\)) printf '__BLADE_SECTIONS[%s]=$(\n' "$(blade::arg "$trimmed")" ;;
      @endsection) printf ')\n' ;;
      @include\(*\)) printf 'view::render %q\n' "$(blade::arg "$trimmed")" ;;
      @csrf) printf 'blade::csrf_field\n' ;;
      @method\(*\)) printf 'blade::method_field %q\n' "$(blade::arg "$trimmed")" ;;
      @error\(*\)) printf 'if message=$(blade::error_for %q); then\n' "$(blade::arg "$trimmed")" ;;
      *) blade::compile_line "$line" ;;
    esac
  done <"$1"
}

# blade::each JSON: one item per line, for @foreach.
blade::each() {
  blank "$1" && return 0
  jq -r '.[] | if type == "string" then . else tojson end' <<<"$1"
}

csrf_token() {
  printf '%s' "${SESSION[_token]:-}"
}

blade::csrf_field() {
  printf '<input type="hidden" name="_token" value="%s">\n' "$(csrf_token)"
}

blade::method_field() {
  printf '<input type="hidden" name="_method" value="%s">\n' "$(e "$1")"
}

blade::error_for() {
  local message
  message=$(data_get "${FLASH[errors]:-}" "$1.0")
  [[ -n $message ]] && printf '%s' "$message"
}

# old FIELD [DEFAULT]: the input from before a failed validation.
old() {
  local value
  value=$(data_get "${FLASH[old]:-}" "$1")
  printf '%s' "${value:-${2:-}}"
}
