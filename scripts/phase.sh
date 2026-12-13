#!/bin/zsh
set -u
cd "$(dirname "$0")/.." || exit 1
export PATH="$PATH:$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
PHASE="$1"
export RECRUITER_UNATTENDED=1
export RECRUITER_PHASE="$PHASE"
VAULT=$(python3 -c "import sys; sys.path.insert(0, 'scripts'); import me; print(me.VAULT)")
G1="mcp__claude_ai_Gmail__"
G2="mcp__claude_ai_Gmail_$(python3 -c "import sys; sys.path.insert(0, 'scripts'); import me; print(me.CONNECTOR)")__"
SCREEN=("mcp__chrome-devtools" "mcp__claude-in-chrome" "mcp__playwright" "mcp__computer-use")
READ_BOTH=("${G1}search_threads" "${G1}get_thread" "${G1}get_message" "${G2}search_threads" "${G2}get_thread" "${G2}get_message" "${G2}list_drafts" "${G2}get_draft")
case "$PHASE" in
  draft)
    BUDGET=$(python3 -c "import sys; sys.path.insert(0, 'scripts'); import settings; print(settings.get('draft_budget_usd'))")
    TOOLS=("Read" "Glob" "Grep" "Skill" "ToolSearch" "WebSearch" "WebFetch"
      "Edit(./data/**)" "Edit(${VAULT}/**)"
      "Bash(python3 run.py:*)" "Bash(ls:*)" "Bash(cat:*)"
      "${READ_BOTH[@]}" "${G2}create_draft" "${G2}send_message"
      "${G1}create_draft" "${G1}update_draft" "${G1}list_drafts"
      "mcp__claude_ai_Google_Calendar__create_event" "mcp__claude_ai_Google_Calendar__list_events"
      "mcp__claude_ai_Apollo_io__apollo_mixed_people_api_search" "mcp__claude_ai_Apollo_io__apollo_users_api_profile"
      "mcp__claude_ai_Apollo_io__apollo_people_bulk_match" "mcp__claude_ai_Apollo_io__apollo_email_validation_validate"
      "mcp__claude_ai_Apollo_io__apollo_webhook_result_show"
      "mcp__firecrawl__firecrawl_scrape" "mcp__firecrawl__firecrawl_search" "mcp__firecrawl__firecrawl_credit_usage"
      "${SCREEN[@]}") ;;
  alumni)
    BUDGET=30
    TOOLS=("Read" "ToolSearch" "Edit(./data/alumni_candidates.json)" "Edit(${VAULT}/Companies/**)" "Bash(python3 run.py:*)"
      "mcp__claude_ai_Apollo_io__apollo_mixed_people_api_search" "${SCREEN[@]}") ;;
  digest)
    BUDGET=30
    TOOLS=("Read" "ToolSearch" "Edit(./data/**)" "Bash(python3 run.py digest)" "Bash(python3 run.py vault)"
      "Bash(python3 run.py digest-sent)" "Bash(python3 run.py note:*)" "${G2}list_drafts" "${G2}send_message") ;;
  probe)
    BUDGET=30
    TOOLS=("Read" "Skill" "ToolSearch" "${G1}search_threads" "${G2}list_drafts"
      "mcp__claude_ai_Google_Calendar__list_events" "mcp__claude_ai_Apollo_io__apollo_users_api_profile"
      "mcp__firecrawl__firecrawl_scrape" "mcp__firecrawl__firecrawl_credit_usage") ;;
  *) echo "unknown phase $PHASE"; exit 2 ;;
esac
BIN=$(/bin/zsh scripts/pickclaude.sh "$PHASE")
OUT=$(mktemp -t "phase-$PHASE")
for SESSION in 1 2; do
{ echo "PHASE: $PHASE"; echo "TODAY: $(date '+%A %Y-%m-%d %H:%M %Z')"; [ "$SESSION" = 2 ] && echo "RESUME: the previous session for this phase stopped on a plan rate limit. Re-read State.md and today's run note, skip steps already done (follow-ups drafted and queued, contacts found, drafts created), and continue from where it stopped."; [ -e data/draft_test ] && echo "TEST MODE: follow the TEST MODE paragraph at the end of this prompt."; [ -n "${ALUMNI_COMPANIES:-}" ] && echo "ALUMNI SEARCH: search only these companies, ignoring the usual selection: $ALUMNI_COMPANIES"; echo; cat prompts/daily_run.md; } | \
  "$BIN" -p --chrome --permission-mode dontAsk --max-budget-usd "$BUDGET" --allowedTools "${TOOLS[@]}" 2>&1 | tee "$OUT"
CODE=${pipestatus[2]}
if grep -q "Exceeded USD budget" "$OUT"; then
  python3 scripts/runguard.py budget-hit "$PHASE" "$BUDGET"
fi
if [ "$PHASE" = draft ] && [ "$SESSION" = 1 ] && grep -qiE "rate.?limit|usage limit|limit reached|429" "$OUT"; then
  python3 scripts/runguard.py alert "Plan rate limit hit in the draft run at $(date '+%H:%M'); resumed in a fresh session"
  rm -f "$OUT"
  OUT=$(mktemp -t "phase-$PHASE")
  continue
fi
break
done
rm -f "$OUT"
mkdir -p logs; python3 scripts/sync_graph.py >> logs/sync_graph.log 2>&1 || echo "$(date '+%F %T') sync_graph.py failed with exit $?" >> logs/sync_graph.log
exit $CODE
