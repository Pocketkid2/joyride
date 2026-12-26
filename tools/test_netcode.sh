#!/bin/sh
# Players that play by themselves against a real server, over a line as bad as you
# like. Prints what the server spent and what every client saw.
#   tools/test_netcode.sh [players] [seconds] [lag ms each way] [jitter ms] [loss 0..1]
#   tools/test_netcode.sh 8 60 50 15 0.02
#   MODE=shoot tools/test_netcode.sh 3 60 60       how many aimed shots land
#   MODE=shoot SERVER="--no-lagcomp" tools/test_netcode.sh 3 60 60     and without rewinding
. "$(dirname "$0")/_common.sh"
players=${1:-8}; seconds=${2:-60}; lag=${3:-0}; jitter=${4:-0}; loss=${5:-0}
port=$((28000 + $$ % 1500))
line="--net-lag=$lag --net-jitter=$jitter --net-loss=$loss"
case "${MODE:-run}" in
	shoot) line="$line --no-spread"; how="--autopilot=shoot"; rules="--no-police" ;;
	*) how="--autopilot"; rules="" ;;
esac
logs=$(mktemp -d)
"$GODOT" --headless --path . -- --server --port=$port --per-address=32 --max-players=32 --no-ledger --stats \
	--duration=$((seconds + 4)) $line $rules ${SERVER:-} > "$logs/server" 2>&1 &
sleep 2
n=1
while [ $n -le "$players" ]; do
	"$GODOT" --headless --path . -- --connect=127.0.0.1:$port --anonymous --name=Bot$n --duration=$seconds $how $line > "$logs/client$n" 2>&1 &
	n=$((n + 1))
done
wait
grep STATS "$logs/server" | tail -4 | head -3
grep -h "CLIENT_" "$logs"/client*
if grep -h "SCRIPT ERROR" "$logs"/*; then exit 1; fi
rm -r "$logs"
