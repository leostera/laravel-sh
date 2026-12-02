# Illuminate\Mail, in Bash. Only the "log" mailer, which is what you use
# locally anyway: mail is appended to MAIL_LOG (storage/logs/mail.log).

Mail::send() {
  local to=$1 subject=$2 body=$3
  local log=${MAIL_LOG:-storage/logs/mail.log}
  mkdir -p "$(dirname "$log")"
  printf 'Date: %s\nFrom: %s\nTo: %s\nSubject: %s\n\n%s\n\n' \
    "$(now)" "${MAIL_FROM_ADDRESS:-hello@example.com}" "$to" "$subject" "$body" >>"$log"
  Log::info "Mail [$subject] sent to $to"
}
