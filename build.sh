#!/bin/sh
set -eu
cd "$(dirname "$0")"
salam=${SALAM:-salam}
"$salam" build server/main.salam --output=spq
"$salam" build client/main.salam --output=spq-client
mkdir -p public
"$salam" build ui/dashboard.salam --platform=web --output=public/dashboard
mv public/dashboard public/dashboard.html
