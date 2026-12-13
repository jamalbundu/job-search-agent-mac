#!/bin/zsh
set -u
cd "$(dirname "$0")/.." || exit 1
export PATH="$PATH:$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
mkdir -p logs
TRIGGER="${1:-launchd}"
python3 scripts/runguard.py watch >> logs/guard.log 2>&1
python3 -c "import sys; sys.path.insert(0, 'scripts'); import vault; vault.sync_missed()" >> logs/guard.log 2>&1
GATE=$(python3 scripts/runguard.py start "$TRIGGER")
if [ $? -ne 0 ]; then
  echo "$(date '+%F %T') skip: $GATE" >> logs/guard.log
  exit 0
fi
LOG="logs/run-$(date +%Y%m%d-%H%M%S).log"
AUTH="interactive claude.ai sign-in (connectors need it; the setup-token has no Gmail/Calendar/Apollo access)"
SCREEN=$(ioreg -n Root -d1 -a 2>/dev/null | grep -c "CGSSessionScreenIsLocked" )
{
  echo "=== job-search-agent daily run $(date) | $GATE | auth: $AUTH | screen locked: $([ "$SCREEN" -gt 0 ] && echo yes || echo no) ==="
  python3 scripts/closed.py 20 &
  C=$!
  /usr/bin/caffeinate -i -m -s /bin/zsh scripts/phase.sh draft &
  P=$!
  python3 scripts/runguard.py watchdog $P 180 draft &
  W=$!
  wait $P
  CODE=$?
  kill $W $C 2>/dev/null
  echo "=== exit $CODE at $(date) ==="
  if [ -e data/draft_timeout ]; then
    echo "TIMEOUT: $(cat data/draft_timeout)"
    rm -f data/draft_timeout
    /usr/bin/caffeinate -i -m -s /bin/zsh scripts/phase.sh digest &
    P=$!
    python3 scripts/runguard.py watchdog $P 20 digest &
    W=$!
    wait $P
    kill $W 2>/dev/null
    rm -f data/digest_timeout
  fi
} >> "$LOG" 2>&1
CODE=$(grep -E "^=== exit [0-9]+" "$LOG" | tail -1 | sed -E 's/^=== exit ([0-9]+).*/\1/')
RES=$(python3 scripts/runguard.py finish "${CODE:-1}" "$LOG" 2>&1)
echo "$RES" >> "$LOG"
if [[ "$RES" == *"digest was not sent"* ]]; then
  echo "=== digest retry $(date) ===" >> "$LOG"
  date +%Y-%m-%dT%H:%M:%S > data/run.lock
  /usr/bin/caffeinate -i -m -s /bin/zsh scripts/phase.sh digest >> "$LOG" 2>&1 &
  P=$!
  python3 scripts/runguard.py watchdog $P 20 digest >> "$LOG" 2>&1 &
  W=$!
  wait $P
  kill $W 2>/dev/null
  RES=$(python3 scripts/runguard.py finish "${CODE:-1}" "$LOG" 2>&1)
  echo "$RES" >> "$LOG"
  if [[ "$RES" == FAILED* ]]; then
    osascript -e "display notification \"The job digest did not send after a retry. See $LOG\" with title \"Job search agent: digest failed\" sound name \"Basso\"" >/dev/null 2>&1
  fi
fi
python3 scripts/queue_all.py >> logs/queue_all.log 2>&1 || echo "$(date '+%F %T') queue_all.py failed with exit $?" >> logs/queue_all.log
python3 scripts/action_label.py full >> logs/action_label.log 2>&1 || echo "$(date '+%F %T') action_label.py failed with exit $?" >> logs/action_label.log
mkdir -p logs; python3 scripts/sync_graph.py >> logs/sync_graph.log 2>&1 || echo "$(date '+%F %T') sync_graph.py failed with exit $?" >> logs/sync_graph.log
python3 run.py vault-check >> logs/sync_graph.log 2>&1 || echo "$(date '+%F %T') vault-check found problems (see above)" >> logs/sync_graph.log
