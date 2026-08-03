#
# Distributed under the terms of the GNU General Public License (GPL) version 2.0
# 2024 Ansel Horn <dev@cahorn.net>
#
# Script for DDNS support via Porkbun's v3 API for the OpenWRT ddns-scripts package.
#
# Will attempt to create a new or edit an existing A or AAAA record for the
# given domain and subdomain. Existing CNAME and ALIAS records WILL NOT BE
# EDITED OR DELETED!  "username" and "password" configurations should be set to
# Porkbun API key and secret key, respectively.
# For second level domains or nested subdomains use "@" to separate between the subdomain and the domain
# e.g. nested.sub@domain.co.tld
#
# Porkbun API documentation:
# https://porkbun.com/api/json/v3/documentation#DNS%20Create%20Record
#

# Source JSON parser
. /usr/share/libubox/jshn.sh

# Set API base URL
# Porkbun has warned it may change API hostname in the future:
# https://porkbun.com/api/json/v3/documentation#apiHost
__API="https://api.porkbun.com/api/json/v3"

# Check availability of cURL with SSL
[ -z "$CURL" ] && [ -z "$CURL_SSL" ] && write_log 14 "cURL with SSL support required! Please install"

# Validate configuration
[ -z "$domain" ] && write_log 14 "Service section not configured correctly! Missing 'domain'"
[ -z "$username" ] && write_log 14 "Service section not configured correctly! Missing 'username'"
[ -z "$password" ] && write_log 14 "Service section not configured correctly! Missing 'password'"

if echo "$domain" | grep -Fq '@'; then
	# split __SUBDOMAIN __DOMAIN from $domain
	# given data:
	# @example.com for "domain record"
	# host.sub@example.com for a "host record"
	__SUBDOMAIN=$(printf %s "$domain" | cut -d@ -f1)
	__DOMAIN=$(printf %s "$domain" | cut -d@ -f2)
else
	# Split FQDN into domain and subdomain(s)
	__DOMAIN_REGEX='^\(\(.*\)\.\)\?\([^.]\+\.[^.]\+\)$'
	echo $domain | grep "$__DOMAIN_REGEX" > /dev/null || write_log 14 "Invalid domain! Check 'domain' config"
	__DOMAIN=$(echo $domain | sed -e "s/$__DOMAIN_REGEX/\3/")
	__SUBDOMAIN=$(echo $domain | sed -e "s/$__DOMAIN_REGEX/\2/")
fi

# Porkbun returns record names as FQDNs
__FQDN="${__SUBDOMAIN:+${__SUBDOMAIN}.}${__DOMAIN}"

# Determine IPv4 or IPv6 address and record type
if [ "$use_ipv6" -eq 1 ]; then
	expand_ipv6 "$__IP" __ADDR
	__TYPE="AAAA"
else
	__ADDR="$__IP"
	__TYPE="A"
fi


# Inject authentication into API request JSON payload
function json_authenticate() {
	json_add_string "apikey" "$username"
	json_add_string "secretapikey" "$password"
}

# Make Porkbun API call
# $1 - Porkbun API endpoint
# $2 - request JSON payload
function api_call() {
	local url
	url="$__API/$1"
	write_log 7 "API endpoint URL: $url"
	# on failure, curl can leave the answer to an earlier request in $DATFILE
	"$CURL" -s --max-time 30 -X POST "$url" -H "Content-Type: application/json" --data "$2" -o "$DATFILE" 2>"$ERRFILE" || {
		write_log 3 "API request failed: curl error $?"
		return 1
	}
	write_log 7 "API response JSON payload: $(cat "$DATFILE")"
	echo "$(cat "$DATFILE")"
}

# Check Porkbun API response status
function json_check_status() {
	local status
	json_get_var status "status"
	if [ "$status" != "SUCCESS" ]; then
		write_log 3 "API request failed with status '$status'!"
		return 1
	fi
	return 0
}

# Review DNS record and, if it is the record we're looking for, get its id
function callback_review_record() {
	local id name type
	json_select "$2"
	json_get_var id "id"
	json_get_var name "name"
	json_get_var type "type"
	[ "$name" == "$__FQDN" -a "$type" == "$__TYPE" ] && echo "$id"
	json_select ..
}

# Retrieve all DNS records, find the first appropriate A/AAAA record, and get its id
function find_existing_record_id() {
	local request response
	json_init
	json_authenticate
	request=$(json_dump)
	response=$(api_call "/dns/retrieve/$__DOMAIN" "$request")
	json_load "$response"
	json_check_status || return 1
	json_for_each_item callback_review_record "records"
	return 0
}

# Create a new A/AAAA record
function create_record() {
	local request response
	json_init
	json_authenticate
	json_add_string "name" "$__SUBDOMAIN"
	json_add_string "type" "$__TYPE"
	json_add_string "content" "$__ADDR"
	request=$(json_dump)
	response=$(api_call "/dns/create/$__DOMAIN" "$request")
	json_load "$response"
	json_check_status || return 1
	return 0
}

# Retrieve an existing record and get its content
# $1 - record id to retrieve
function retrieve_record_content() {
	local content request response
	json_init
	json_authenticate
	request=$(json_dump)
	response=$(api_call "/dns/retrieve/$__DOMAIN/$1" "$request")
	json_load "$response"
	json_check_status || return 1
	json_select "records"
	json_select 1
	json_get_var content "content"
	echo "$content"
	return 0
}

# Edit an existing A/AAAA record
# $1 - record id to edit
function edit_record() {
	local request response
	json_init
	json_authenticate
	json_add_string "name" "$__SUBDOMAIN"
	json_add_string "type" "$__TYPE"
	json_add_string "content" "$__ADDR"
	request=$(json_dump)
	response=$(api_call "/dns/edit/$__DOMAIN/$1" "$request")
	json_load "$response"
	json_check_status || return 1
	return 0
}


# Try to identify an appropriate existing DNS record to update
if [ -z $rec_id]; then
	write_log 7 "Retrieving DNS $__TYPE record"
	__ID=$(find_existing_record_id)
	__STATUS=$?
	if [ $__STATUS -ne 0 ]; then
		return $__STATUS
	fi
else
	write_log 7 "Using user-supplied DNS record id: $rec_id"
	__ID=$rec_id
fi

# Create or update DNS record with current IP address
if [ -z "$__ID" ]; then
	write_log 7 "Creating new DNS $__TYPE record"
	create_record || return 1
else
	write_log 7 "Updating existing DNS $__TYPE record"
	__EXISTING_CONTENT="$(retrieve_record_content $__ID)"
	__STATUS=$?
	if [ $__STATUS -ne 0 ]; then
		return $__STATUS
	fi
	if [ "$__EXISTING_CONTENT" == "$__ADDR" ]; then
		write_log 7 "Skipping Porkbun-unsupported forced noop update"
	else
		edit_record "$__ID" || return 1
	fi
fi

return 0
