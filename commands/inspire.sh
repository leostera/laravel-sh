Artisan::command inspire "Display an inspiring quote" Commands::inspire

Commands::inspire() {
  local -a quotes=(
    "Simplicity is the ultimate sophistication.|Leonardo da Vinci"
    "Quoting is hard. Quote anyway.|Every shellcheck warning"
    "It works on my machine, and my machine is a for loop.|Anonymous"
    "Everything is a file, especially your database.|Ken Thompson, probably"
    "Write programs that do one thing and do it well.|Doug McIlroy"
    "set -euo pipefail is a lifestyle.|Bash Stack"
    "The best ORM is a pipe.|Laravel Bash"
  )
  local quote=${quotes[RANDOM % ${#quotes[@]}]}
  printf '\n  \e[3m“ %s ”\e[0m\n  \e[2m— %s\e[0m\n\n' "${quote%|*}" "${quote#*|}"
}
