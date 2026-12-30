#!/bin/sh
# Jomar Milan @ July 18, 2026: write basic update script
# References: update_sample.sh, update_netcup_com.sh

. /usr/share/libubox/jshn.sh

local __RRTYPE
local __STATUS
local __ENDPOINT

[ -z "$domain" ] && write_log 14 "Service section not configured correctly! Missing 'domain'"
[ -z "$username" ] && write_log 14 "Service section not configured correctly! Missing subdomain as 'username'"
[ -z "$password" ] && write_log 14 "Service section not configured correctly! Missing API Key as 'password'"
[ -z "$param_opt" ] && write_log 14 "Service section not configured correctly! Missing API Secret as 'param_opt'"
[ -z "$__IP" ] && write_log 14 "__IP (current IP) not set by the framework"

[ $use_ipv6 -ne 0 ] && __RRTYPE="AAAA" || __RRTYPE="A"
[ -z "$CURL_SSL" ] && [ -z "$WGET_SSL" ] && write_log 14 "Neither curl nor wget with HTTPS support is available"

__ENDPOINT="https://spaceship.dev/api/v1/dns/records/$domain"

if [ -n "$REGISTERED_IP" ]; then
  # jsonfilter is used to strip away the object root because the api requires an
  # array at the request data root
  json_init
  json_add_array root
  json_add_object ""
  json_add_string type "$__RRTYPE"
  json_add_string address "$REGISTERED_IP"
  json_add_string name "$username"
  json_close_object
  json_close_array
  json_close_object

  if [ -n "$CURL_SSL" ]; then
    __STATUS=$($CURL -Ss -X DELETE "$__ENDPOINT" \
      -H "Content-Type: application/json" \
      -H "Accept: application/json" \
      -H "X-Api-Key: $password" \
      -H "X-Api-Secret: $param_opt" \
      -d "$(jsonfilter -s "$(json_dump)" -e "@.root")" \
      -o "$DATFILE" 2>"$ERRFILE")
  else
    $WGET_SSL -q \
      --header="Content-Type: application/json" \
      --header="Accept: application/json" \
      --header="X-Api-Key: $password" \
      --header="X-Api-Secret: $param_opt" \
      --method="DELETE" \
      --body-data="$(jsonfilter -s "$(json_dump)" -e "@.root")" \
      -O "$DATFILE" \
      "$__ENDPOINT" 2>"$ERRFILE"
    __STATUS=$(awk '/HTTP\/[0-9.]+/{print $2}' $ERRFILE)
  fi

  if [ -z $__STATUS ] || [ $__STATUS != 204 ]; then
    write_log 14 "Existing DNS record deletion failed: $__STATUS \nspaceship.dev answered: $(cat $DATFILE)"
    return 1
  fi
fi

json_init
json_add_array items
json_add_object ""
json_add_string type "$__RRTYPE"
json_add_string address "$__IP"
json_add_string name "$username"
json_close_object
json_close_array
json_close_object

if [ -n "$CURL_SSL" ]; then
  __STATUS=$($CURL -Ss -X PUT "$__ENDPOINT" \
    -H "Content-Type: application/json" \
    -H "Accept: application/json" \
    -H "X-Api-Key: $password" \
    -H "X-Api-Secret: $param_opt" \
    -d "$(json_dump)" \
    -w "%{http_code}\n" \
    -o "$DATFILE" 2>"$ERRFILE")
else
  $WGET_SSL -S -q \
    --header="Content-Type: application/json" \
    --header="Accept: application/json" \
    --header="X-Api-Key: $password" \
    --header="X-Api-Secret: $param_opt" \
    --method="PUT" \
    --body-data="$(json_dump)" \
    -O "$DATFILE" \
    "$__ENDPOINT" 2>"$ERRFILE"
  __STATUS=$(awk '/HTTP\/[0-9.]+/{print $2}' $ERRFILE)
fi

if [ "$__STATUS" != "204" ]; then
  write_log 14 "DNS record creation failed: $__STATUS \nspaceship.dev answered: $(cat $DATFILE)"
  return 1
fi

write_log 7 "spaceship.dev answered: $(cat $DATFILE)"

return 0
