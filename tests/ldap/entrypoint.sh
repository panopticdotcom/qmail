#!/bin/sh
slapd -h "ldap:/// ldaps:///" -f /test/slapd-tls.conf -d 0 &
slapd -h "ldap://:3389/" -f /test/slapd-notls.conf -d 0 &
wait
