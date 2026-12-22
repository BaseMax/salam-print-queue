#!/bin/bash
set -u
spq=$(realpath "${1:?usage: tests/queue.sh path/to/spq}")
client=$spq-client
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
export FAKE=$work/cups
export PATH=$here/fakecups:$PATH
mkdir -p "$FAKE/printed"
port=$((20000 + RANDOM % 20000))
web=$((port + 1))
ipp=$((port + 2))
printf '[server]\nbind = 127.0.0.1\nport = %s\ndata_dir = %s/data\nidle_seconds = 3\nmax_job_mb = 1\n[printer]\nname = G500\n[web]\nport = %s\npassword = pw\n[ipp]\nport = %s\n' "$port" "$work" "$web" "$ipp" >"$work/spq.ini"
failed=0
server=

run() { "$spq" --config "$work/spq.ini" "$@"; }

start() {
    "$spq" --config "$work/spq.ini" serve >>"$work/server.log" 2>&1 &
    server=$!
    for _ in $(seq 50); do
        (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null && return
        sleep 0.1
    done
}

stop() {
    kill "$server" 2>/dev/null
    wait "$server" 2>/dev/null
}

send() { cat "$1" >"/dev/tcp/127.0.0.1/$port"; }

state() { run jobs | awk -v id="$1" '$1 == id { print $2 }'; }

expect() {
    for _ in $(seq 60); do
        [ "$(state "$1")" = "$2" ] && { echo "ok   job $1 is $2"; return; }
        sleep 0.2
    done
    echo "FAIL job $1 is '$(state "$1")', expected $2"
    failed=1
}

check() {
    if "${@:2}"; then
        echo "ok   $1"
    else
        echo "FAIL $1"
        failed=1
    fi
}

start

printf '^L\nA\000B\000\377\nE\n' >"$work/label.ezpl"
send "$work/label.ezpl"
expect 1 done
check "raw bytes arrive unchanged" cmp -s "$work/label.ezpl" "$FAKE/printed/1"
check "printer language is sent raw" grep -qx yes "$FAKE/printed/1.raw"

printf '%%PDF-1.4\nfake\n' >"$work/label.pdf"
send "$work/label.pdf"
expect 2 done
check "a PDF goes through the printer driver" grep -qx no "$FAKE/printed/2.raw"

touch "$FAKE/hold"
send "$work/label.ezpl"
expect 3 printing
send "$work/label.ezpl"
send "$work/label.ezpl"
expect 5 queued
check "only one job is in CUPS at a time" [ "$(wc -l <"$FAKE/pending")" = 1 ]
run cancel 4 >/dev/null
expect 4 canceled
run cancel 3 >/dev/null
expect 3 canceled
expect 5 printing

stop
start
expect 5 printing
check "a restart does not send the job again" [ "$(cat "$FAKE/count")" = 4 ]
rm "$FAKE/hold"
expect 5 done

run pause >/dev/null
send "$work/label.ezpl"
sleep 2
expect 6 queued
run resume >/dev/null
expect 6 done

run retry 4 >/dev/null
expect 4 done

head -c 2000000 /dev/zero >"$work/big"
send "$work/big" 2>/dev/null
: >"$work/empty"
send "$work/empty"
sleep 1
check "too large and empty jobs are not queued" [ -z "$(state 7)" ]

run print "$work/label.pdf" >/dev/null
expect 7 done

touch "$FAKE/block"
run retry 4 >/dev/null
expect 4 printing
for _ in $(seq 50); do
    [ -e "$FAKE/blocked" ] && break
    sleep 0.1
done
kill -9 "$server" 2>/dev/null
wait "$server" 2>/dev/null
rm "$FAKE/block"
sleep 1
start
expect 4 attention

touch "$FAKE/hold" "$FAKE/stuck"
: >"$FAKE/cancels"
send "$work/label.ezpl"
expect 8 printing
run cancel 8 >/dev/null
sleep 4
check "a failing cancel is retried slowly" [ "$(wc -l <"$FAKE/cancels")" -le 4 ]
rm "$FAKE/stuck"
expect 8 canceled
rm "$FAKE/hold"

exec 4<>"/dev/tcp/127.0.0.1/$port"
printf 'half a label' >&4
sleep 5
exec 4>&-
check "a stalled job is not printed" [ -z "$(state 9)" ]

touch "$FAKE/down"
send "$work/label.ezpl"
sleep 4
expect 9 queued
rm "$FAKE/down"
expect 9 done

api() { curl -s -m 5 -u admin:pw "$@"; }
code() { curl -s -m 5 -o /dev/null -w '%{http_code}' "$@"; }

check "the dashboard needs the password" [ "$(code "http://127.0.0.1:$web/api/state")" = 401 ]
check "a wrong password is refused" [ "$(code -u admin:no "http://127.0.0.1:$web/api/state")" = 401 ]
check "a cross-site post is refused" [ "$(code -u admin:pw -X POST "http://127.0.0.1:$web/api/pause")" = 403 ]
api -H 'X-Spq: 1' -X POST "http://127.0.0.1:$web/api/pause" >/dev/null
check "the queue is paused from the web" grep -q '"paused":true' <(api "http://127.0.0.1:$web/api/state")
api -H 'X-Spq: 1' -F "file=@$work/label.pdf" "http://127.0.0.1:$web/api/upload" >/dev/null
expect 10 queued
api -H 'X-Spq: 1' -X POST "http://127.0.0.1:$web/api/cancel/10" >/dev/null
expect 10 canceled
api -H 'X-Spq: 1' -X POST "http://127.0.0.1:$web/api/retry/10" >/dev/null
api -H 'X-Spq: 1' -X POST "http://127.0.0.1:$web/api/resume" >/dev/null
expect 10 done
check "the uploaded file reaches the printer unchanged" cmp -s "$work/label.pdf" "$FAKE/printed/$(cat "$FAKE/count")"

check "the client reaches the server" "$client" test 127.0.0.1 --port "$port"
"$client" send 127.0.0.1 "$work/label.pdf" --port "$port" >/dev/null
expect 11 done
check "the client file reaches the printer unchanged" cmp -s "$work/label.pdf" "$FAKE/printed/$(cat "$FAKE/count")"
"$client" add print-server --port "$port" >/dev/null
check "the client adds a printer with the G500 model" grep -qx -- "-p LabelQueue -E -v socket://print-server:$port -m godex/G500.ppd" "$FAKE/admin"
"$client" remove >/dev/null
check "the client removes the printer" grep -qx -- "-x LabelQueue" "$FAKE/admin"
check "the client refuses a strange server name" bash -c '! "$1" add "x;id" >/dev/null 2>&1' _ "$client"

ipp_client() { python3 -I "$here/ipp.py" "$ipp" "$1" "$work/label.pdf"; }
check "IPP describes the printer and its labels" ipp_client attributes
job=$(ipp_client print)
expect "$job" done
last=$(cat "$FAKE/count")
check "the IPP file reaches the printer unchanged" cmp -s "$work/label.pdf" "$FAKE/printed/$last"
check "copies and label size reach CUPS" grep -q "copies=2 media=Custom.100x50mm" "$FAKE/printed/$last.options"
job=$(ipp_client create-send)
expect "$job" done
check "IPP refuses a format it cannot print" ipp_client refused

newest() { run jobs | awk '$1 ~ /^[0-9]+$/ { print $1; exit }'; }
run pause >/dev/null
before=$(newest)
python3 -I "$here/ipp.py" "$ipp" burst "$work/label.pdf" "$port"
sleep 2
check "no job is lost when thirty arrive at once" [ "$(($(newest) - before))" = 30 ]

stop
[ "$failed" = 0 ] || cat "$work/server.log"
rm -rf "$work"
exit "$failed"
