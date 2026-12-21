#!/usr/bin/env bash
# Called under the deployment lock, after switching the live theme.
set -euo pipefail
umask 077
BASE="$HOME/deploy/capucafe"
WP_ROOT="$HOME/domains/capuccinocafe.pl/public_html"
LIVE="$WP_ROOT/wp-content/themes/capucafe_wp_template"
release="${1:?Expected release directory name}"
[[ "$release" =~ ^[0-9]{8}T[0-9]{6}Z-[a-f0-9]{40}$ ]]
[[ "$(readlink "$LIVE")" == "$HOME/domains/capuccinocafe.pl/.capucafe-releases/$release" ]]
[[ "$(cat "$LIVE/.release-sha")" == "${release##*-}" ]]
[[ "$(wp --path="$WP_ROOT" --skip-plugins --skip-themes option get stylesheet)" == capucafe_wp_template ]]

response=$(mktemp "$BASE/health.XXXXXXXX")
trap 'rm -f -- "$response"' EXIT
for path in / /sklep/ /kontakt/; do
  key=$(php82 -r 'echo bin2hex(random_bytes(16));')
  curl --fail --silent --show-error --location --retry 2 --max-time 60 \
    "https://capuccinocafe.pl$path?capucafe_deploy=$key" > "$response"
  echo "Checking $path against $release"
  php82 "$BASE/validate-response.php" "$response" "$release"
done
curl --fail --silent --show-error --location --max-time 30 \
  "https://capuccinocafe.pl/wp-content/themes/capucafe_wp_template/public/css/tailwind.css?deploy=$release" > /dev/null
