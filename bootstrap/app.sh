# Boots the application: environment, framework, models, handlers, routes.
#
# Like PHP, Laravel Bash shares nothing between requests. Bash Stack runs a
# fresh core.sh per connection, and the catch-all page sources this file every
# time. It is also what artisan and tinker load.

cd "${PROJECT_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}" || exit 1

# Bash Stack expects GNU find, stat and realpath. macOS ships BSD ones.
for __gnubin in /opt/homebrew/opt/coreutils/libexec/gnubin /opt/homebrew/opt/findutils/libexec/gnubin \
  /usr/local/opt/coreutils/libexec/gnubin /usr/local/opt/findutils/libexec/gnubin; do
  [[ -d $__gnubin && ":$PATH:" != *":$__gnubin:"* ]] && PATH="$__gnubin:$PATH"
done
export PATH
unset __gnubin

# .env, without overriding what the environment already set (tests rely on it).
__env_file=.env
[[ -f $__env_file ]] || __env_file=.env.example
while IFS='=' read -r __key __value; do
  [[ $__key =~ ^[A-Z_][A-Z0-9_]*$ ]] || continue
  [[ -v $__key ]] || export "$__key=$__value"
done <"$__env_file"
unset __env_file __key __value

for __component in Support Http Routing View Database Session Validation Queue Mail Foundation Console Commands Testing; do
  source "vendor/laravel/framework/src/Illuminate/$__component.sh"
done
unset __component

for __file in models/*.sh jobs/*.sh listeners/*.sh handlers/*.sh commands/*.sh database/factories/*.sh; do
  [[ -f $__file ]] && source "$__file"
done
unset __file

Route::group web "" routes/web.sh
Route::group api /api routes/api.sh
