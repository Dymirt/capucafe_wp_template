#!/usr/bin/env bash
# Fake OpenSSH and sleep. No credentials, network or production changes.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
export PATH="$work:$PATH" TMPDIR="$work" SSH_KEY=test-key SSH_KNOWN_HOSTS=test-host
export DEPLOY_SHA=0123456789abcdef0123456789abcdef01234567

cat > "$work/ssh" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
echo ssh >> "$TMPDIR/events"
[[ -z ${SSH_KEY:-} && -z ${SSH_KNOWN_HOSTS:-} ]]
[[ "$*" == *"StrictHostKeyChecking=yes"* && "$*" == *"ConnectTimeout=60"* ]]
[[ "$*" == *"capucafe@panel50.mydevil.net deploy $DEPLOY_SHA" ]]
while [[ $1 != -E ]]; do shift; done
log=$2
[[ ! -s "$log" && $(cat "${log%/*}/key") == test-key && $(cat "${log%/*}/known_hosts") == test-host ]]
timeout='ssh: connect to host panel50.mydevil.net port 22: Connection timed out'
case "$scenario" in
  success) exit 0 ;;
  recover) if grep -q sleep "$TMPDIR/events"; then exit 0; fi
           printf '%s\r\n' "$timeout" >> "$log" ;;
  exhaust) echo "$timeout" >> "$log" ;;
  dns) if grep -q sleep "$TMPDIR/events"; then exit 0; fi
       echo 'ssh: Could not resolve hostname panel50.mydevil.net: Temporary failure in name resolution' >> "$log" ;;
  auth) echo 'Permission denied (publickey).' >> "$log" ;;
  hostkey) echo 'Host key verification failed.' >> "$log" ;;
  disconnect) echo 'client_loop: send disconnect: Broken pipe' >> "$log" ;;
  remote) echo "$timeout" >&2 ;;
  build) exit 42 ;;
  *) exit 99 ;;
esac
exit 255
MOCK
printf '%s\n' '#!/usr/bin/env bash' 'echo "sleep $1" >> "$TMPDIR/events"' > "$work/sleep"
chmod +x "$work/ssh" "$work/sleep"

check() {
  export scenario="$1"
  local status=0
  : > "$work/events"
  bash .github/scripts/deploy-ssh.sh > "$work/output" 2>&1 || status=$?
  if [[ "$status" != "$2" || "$(paste -sd, "$work/events")" != "$3" ]] ||
     grep -Eq 'test-key|test-host' "$work/output" ||
     [[ -n $(find "$work" -name key -print) ]]; then
    echo "FAIL $scenario (exit $status)" >&2
    cat "$work/events" "$work/output" >&2
    exit 1
  fi
  echo "PASS $scenario"
}

check success 0 ssh
check recover 0 'ssh,sleep 5,ssh'
check dns 0 'ssh,sleep 5,ssh'
check exhaust 255 'ssh,sleep 5,ssh,sleep 10,ssh,sleep 20,ssh,sleep 40,ssh'
check auth 255 ssh
check hostkey 255 ssh
check disconnect 255 ssh
check remote 255 ssh
check build 42 ssh
DEPLOY_SHA=invalid check invalid-sha 2 ''
