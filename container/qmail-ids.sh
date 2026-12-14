#!/bin/sh
# Create qmail's groups and users (see INSTALL.ids) with fixed numeric
# IDs, so that the build stage, the final image and any queue volume
# carried across image upgrades all agree.  The IDs only need to be
# unused inside the container.
set -e
groupadd -g 200 nofiles
groupadd -g 201 qmail
useradd -M -N -u 200 -g nofiles -d /var/qmail/alias -s /sbin/nologin alias
useradd -M -N -u 201 -g nofiles -d /var/qmail -s /sbin/nologin qmaild
useradd -M -N -u 202 -g nofiles -d /var/qmail -s /sbin/nologin qmaill
useradd -M -N -u 203 -g nofiles -d /var/qmail -s /sbin/nologin qmailp
useradd -M -N -u 204 -g qmail   -d /var/qmail -s /sbin/nologin qmailq
useradd -M -N -u 205 -g qmail   -d /var/qmail -s /sbin/nologin qmailr
useradd -M -N -u 206 -g qmail   -d /var/qmail -s /sbin/nologin qmails
