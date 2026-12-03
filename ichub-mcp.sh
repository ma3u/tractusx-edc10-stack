#!/usr/bin/env bash
# Talk to the Industry Core Hub MCP add-on without an AI client: checks that the endpoint answers, lists its tools,
# calls one. The same calls Claude Code makes once ichub-local is connected (docs/ichub-mcp-claude-code.md).
#
#   ./ichub-mcp.sh                      # same as: tools
#   ./ichub-mcp.sh tools                # the 19 tools, read-only ones marked
#   ./ichub-mcp.sh call list_known_partners
#   ./ichub-mcp.sh call list_my_catalog_parts
#   ./ichub-mcp.sh call get_twin_details '{"global_id": "urn:uuid:..."}'
#
# ICHUB_MCP_URL  default http://127.0.0.1:19800/addons/mcp-addon/mcp (the backend of ./ichub.sh up)
# ICHUB_API_KEY  sent as "Authorization: Bearer ..." when set (only needed when ICHub runs with authorization.enabled)
set -euo pipefail

URL="${ICHUB_MCP_URL:-http://127.0.0.1:19800/addons/mcp-addon/mcp}"
CMD="${1:-tools}"

hdr=(-H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream')
[ -n "${ICHUB_API_KEY:-}" ] && hdr+=(-H "Authorization: Bearer ${ICHUB_API_KEY}")

# The answers come as server-sent events: keep the JSON of the "data:" lines.
rpc() { curl -sS "${hdr[@]}" ${SID:+-H "mcp-session-id: $SID"} "$URL" -d "$1" | sed -n 's/^data: //p'; }

headers=$(mktemp); trap 'rm -f "$headers"' EXIT
init='{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"ichub-mcp.sh","version":"1"}}}'
if ! server=$(curl -sS -D "$headers" "${hdr[@]}" "$URL" -d "$init" | sed -n 's/^data: //p') || [ -z "$server" ]; then
  echo "No MCP answer from $URL. Is ICHub running (./ichub.sh up)?" >&2; exit 1
fi
SID=$(awk 'tolower($1)=="mcp-session-id:" {print $2}' "$headers" | tr -d '\r')
curl -sS "${hdr[@]}" -H "mcp-session-id: $SID" "$URL" -d '{"jsonrpc":"2.0","method":"notifications/initialized"}' >/dev/null

case "$CMD" in
  tools)
    echo "$server" | python3 -c 'import json,sys; s=json.load(sys.stdin)["result"]["serverInfo"]; print(s["name"], s.get("version",""))'
    rpc '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' | python3 -c '
import json, sys
tools = json.load(sys.stdin)["result"]["tools"]
ro = lambda t: (t.get("annotations") or {}).get("readOnlyHint")
print(len(tools), "tools,", sum(1 for t in tools if ro(t)), "read-only")
for t in tools:
    first = ((t.get("description") or "").strip().splitlines() or [""])[0][:80]
    print("  %-5s  %-28s %s" % ("read" if ro(t) else "write", t["name"], first))'
    ;;
  call)
    name="${2:?usage: ./ichub-mcp.sh call <tool> [json-arguments]}"
    args="${3:-}"; [ -n "$args" ] || args='{}'
    rpc "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"tools/call\",\"params\":{\"name\":\"$name\",\"arguments\":$args}}" | python3 -c '
import json, sys
r = json.load(sys.stdin)
if "error" in r: sys.exit("error: " + json.dumps(r["error"]))
res = r["result"]
texts = [c["text"] for c in res.get("content", []) if c.get("type") == "text"]
if not texts:  # FastMCP sends an empty list as structuredContent only
    texts = [json.dumps(res.get("structuredContent", {}).get("result", res.get("structuredContent")))]
for t in texts:
    try: print(json.dumps(json.loads(t), indent=2))
    except ValueError: print(t)
if res.get("isError"): sys.exit(1)'
    ;;
  *) sed -n '2,12p' "$0"; exit 2 ;;
esac
