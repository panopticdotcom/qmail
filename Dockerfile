# panoptic qmail: build netqmail 1.06 (plus the changes listed in
# CHANGES and README.md) and install it in /var/qmail.
#
# Build:  podman build -t qmail .     (docker build works the same)
#
# The image holds qmail itself and nothing site-specific: no control
# files, no domains, no aliases.  Mount those at run time.

# AlmaLinux 9.9 (2026-11-16), pinned by digest; GCC 11 compiles
# qmail's pre-ANSI C without extra flags.
ARG BUILD_IMAGE=docker.io/library/almalinux:9.9-20261116@sha256:02df05719ef287ebd0df0a1eedb9172a00bd70703aed7b25660e426b8e0d6047
ARG RUN_IMAGE=docker.io/library/almalinux:9.9-minimal-20261116@sha256:4af44be4e5e2a369bec919a213a7c372207f5532f33fff29634ea272ec85b46e

FROM ${BUILD_IMAGE} AS build
# groff-base provides nroff, which "make man" uses to format the
# preformatted manual pages that "make setup" installs.
RUN dnf -y install gcc make groff-base && dnf clean all
COPY container/qmail-ids.sh /usr/local/sbin/qmail-ids.sh
RUN sh /usr/local/sbin/qmail-ids.sh
WORKDIR /src
COPY src/ .
# qmail compiles the users' numeric IDs into its binaries (auto_uids.c),
# so the users must exist before "make".  "setup" installs into
# /var/qmail; "check" verifies every installed file's owner and mode.
RUN make it man && make setup check

# checkpassword 0.90 (djb), for SMTP AUTH against local accounts.
WORKDIR /checkpassword
COPY checkpassword/ .
RUN make it

# checkldappassword (ours), for SMTP AUTH against LDAP accounts.
RUN dnf -y install openldap-devel && dnf clean all
WORKDIR /checkldappassword
COPY checkldappassword/ .
RUN cc -O2 -Wall -Wextra -Werror -o checkldappassword checkldappassword.c -lldap -llber

FROM ${RUN_IMAGE}
COPY container/qmail-ids.sh /usr/local/sbin/qmail-ids.sh
RUN sh /usr/local/sbin/qmail-ids.sh && rm /usr/local/sbin/qmail-ids.sh
COPY --from=build /var/qmail /var/qmail
# Re-check owners, modes and setuid bits after the copy between stages.
COPY --from=build /src/instcheck /tmp/instcheck
RUN /tmp/instcheck && rm /tmp/instcheck
# checkpassword reads /etc/shadow, so it is setuid root; only group
# nofiles, which qmail-smtpd runs as, may run it.
COPY --from=build /checkpassword/checkpassword /var/qmail/bin/checkpassword
RUN chown root:nofiles /var/qmail/bin/checkpassword && \
    chmod 4750 /var/qmail/bin/checkpassword
# checkldappassword binds to LDAP as the user and needs no privileges;
# it refuses to run if it is ever made setuid.
COPY --from=build /checkldappassword/checkldappassword /var/qmail/bin/checkldappassword
LABEL org.opencontainers.image.title="panoptic qmail" \
      org.opencontainers.image.description="netqmail 1.06 plus a short list of documented changes" \
      org.opencontainers.image.source="https://github.com/panopticdotcom/qmail" \
      org.opencontainers.image.licenses="LicenseRef-public-domain AND CC0-1.0"
CMD ["/var/qmail/bin/qmail-showctl"]
