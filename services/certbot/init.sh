#!/bin/sh
set -eu

if [ -f /secrets/LETSENCRYPT_STATE ]; then
  base64 -d /secrets/LETSENCRYPT_STATE | tar xzf - -C /etc/letsencrypt
fi
umask 077
token=$(cat /secrets/CLOUDFLARE_API_TOKEN)
printf 'dns_cloudflare_api_token = %s\n' "$token" > /secrets/cloudflare.ini
unset token
umask 022

ca=acme-v02.api.letsencrypt.org
if [ "$TLS_STAGING" = "true" ]; then ca=acme-staging-v02.api.letsencrypt.org; fi
cert="/etc/letsencrypt/live/$UI_HOST/fullchain.pem"
conf="/etc/letsencrypt/renewal/$UI_HOST.conf"
if ! { [ -f "$cert" ] && grep -q "^server = https://$ca/" "$conf" 2>/dev/null; }; then
  set -- certonly --dns-cloudflare --dns-cloudflare-credentials /secrets/cloudflare.ini \
    --dns-cloudflare-propagation-seconds 30 -d "$UI_HOST" --agree-tos --non-interactive
  if [ -n "$TLS_EMAIL" ]; then set -- "$@" --email "$TLS_EMAIL"; else set -- "$@" --register-unsafely-without-email; fi
  if [ "$TLS_STAGING" = "true" ]; then set -- "$@" --staging; fi
  if [ -f "$cert" ]; then set -- "$@" --force-renewal --break-my-certs; fi
  certbot "$@"
fi

sh /scripts/pack.sh "$UI_HOST" /etc/letsencrypt /state/LETSENCRYPT_STATE
