#!/bin/zsh
PHASE="${1:-run}"
VAULT_DIR=$(python3 -c "import sys; sys.path.insert(0, 'scripts'); import me; print(me.VAULT)")
CUR=$(readlink -f "$(command -v claude)")
OK=$(cat data/claude_ok 2>/dev/null)
if [ "$CUR" = "$OK" ]; then
  echo "$CUR"
  exit 0
fi
if echo "Use the Read tool on ${VAULT_DIR}/Agent/State.md, then reply with only the word VAULT_OK." | \
  perl -e '$t = shift; $p = fork; if (!$p) { setpgrp(0, 0); exec @ARGV; exit 127 } $SIG{ALRM} = sub { kill "KILL", -$p; exit 142 }; alarm $t; waitpid($p, 0); exit($? >> 8)' "${PROBE_SECONDS:-180}" "$CUR" -p --model haiku --max-budget-usd 30 --strict-mcp-config \
  --permission-mode dontAsk --allowedTools "Read(/${VAULT_DIR}/Agent/**)" 2>/dev/null | grep -q VAULT_OK; then
  echo "$CUR" > data/claude_ok
  echo "$CUR"
elif [ -n "$OK" ] && [ -x "$OK" ]; then
  python3 run.py note "Claude Code ${CUR:t} could not read the vault within ${PROBE_SECONDS:-180} seconds (macOS may be showing a file-access prompt: click Allow); the $PHASE phase ran with the last working version, ${OK:t}" >/dev/null 2>&1
  echo "$OK"
else
  python3 run.py note "Claude Code ${CUR:t} could not read the vault within ${PROBE_SECONDS:-180} seconds (macOS may be showing a file-access prompt: click Allow) and no earlier working version exists; the $PHASE phase may stall until access is allowed" >/dev/null 2>&1
  echo "$CUR"
fi
