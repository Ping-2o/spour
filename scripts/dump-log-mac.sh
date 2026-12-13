#!/usr/bin/env bash
# Streams the tweak's log lines from Spotify running as an iOS app on this Mac.
# Ctrl-C stops it. The phone counterpart is scripts/dump-log.sh (idevicesyslog).
#
#   scripts/dump-log-mac.sh > out/spotifyglass-mac.log   # then restart Spotify
#
# Matched on the tweak's own prefix alone, the same as the phone script: every line
# SGLog writes carries [spotifyglass]. Spotify's own lines are not let through.
# For what already happened, without streaming:
#   /usr/bin/log show --last 2m --style compact --predicate 'eventMessage CONTAINS "[spotifyglass]"'
#
# Crash reports (the .ips files) land in ~/Library/Logs/DiagnosticReports/.
exec /usr/bin/log stream --style compact --predicate 'eventMessage CONTAINS "[spotifyglass]"' "$@"
