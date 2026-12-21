#!/usr/bin/env bash
# Runs on the Actions runner. Retry only failures before TCP connected.
set -euo pipefail
export LC_ALL=C
umask 077
[[ "${DEPLOY_SHA:-}" =~ ^[0-9a-f]{40}$ ]] || { echo 'Invalid deploy SHA.' >&2; exit 2; }
: "${SSH_KEY:?Missing production SSH key}" "${SSH_KNOWN_HOSTS:?Missing production host keys}"

dir=$(mktemp -d)
trap 'rm -rf -- "$dir"' EXIT
printf '%s\n' "$SSH_KEY" > "$dir/key"
printf '%s\n' "$SSH_KNOWN_HOSTS" > "$dir/known_hosts"
unset SSH_KEY SSH_KNOWN_HOSTS

host=panel50.mydevil.net
attempts=5
for ((attempt=1; attempt<=attempts; attempt++)); do
  echo "SSH $host:22 — attempt $attempt/$attempts (connect timeout 60s)"
  # -E separates local OpenSSH diagnostics from remote stderr, even for exit 255.
  : > "$dir/ssh.log"
  status=0
  ssh -F /dev/null -E "$dir/ssh.log" -i "$dir/key" -o IdentitiesOnly=yes \
    -o BatchMode=yes -o StrictHostKeyChecking=yes -o "UserKnownHostsFile=$dir/known_hosts" \
    -o ConnectTimeout=60 -o ServerAliveInterval=30 -o ServerAliveCountMax=4 \
    "capucafe@$host" "deploy $DEPLOY_SHA" || status=$?
  cat "$dir/ssh.log" >&2
  if ((status != 255)); then
    exit "$status"
  fi

  # Fail closed on authentication errors, lost sessions and unknown diagnostics.
  message=$(tr -d '\r' < "$dir/ssh.log")
  case "$message" in
    "ssh: connect to host $host port 22: Connection timed out" | \
    "ssh: connect to host $host port 22: Connection refused" | \
    "ssh: connect to host $host port 22: No route to host" | \
    "ssh: connect to host $host port 22: Network is unreachable" | \
    "ssh: Could not resolve hostname $host: Temporary failure in name resolution") ;;
    *) echo 'SSH error. Refusing to replay a possible deployment.' >&2; exit "$status" ;;
  esac
  if ((attempt == attempts)); then
    echo "SSH connection failed after $attempts attempts. Deployment did not start." >&2
    exit "$status"
  fi
  delay=$((5 << (attempt - 1)))
  echo "Retrying connection in ${delay}s."
  sleep "$delay"
done
