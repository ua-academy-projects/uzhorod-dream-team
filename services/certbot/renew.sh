#!/bin/sh

while :; do
  certbot renew --quiet
  sh /scripts/pack.sh "$UI_HOST" /etc/letsencrypt /state/LETSENCRYPT_STATE
  sleep 12h
done
