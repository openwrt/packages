#!/bin/sh

# shellcheck shell=busybox

case "$1" in
openldap-utils)
	ldapurl -H "ldap://ldap.example.org/dc=example,dc=org" | \
		grep -Fx "dn: dc=example,dc=org"
	;;
openldap-server)
	slappasswd -s secret | grep -E '^\{SSHA\}'
	;;
esac
