#!/usr/bin/env python3
"""The Claude Director over stdio, for clients that start their MCP servers themselves (Claude Desktop) and for those
who want Claude to be up before the match is.

It passes every message on to the mod in the running match, http://127.0.0.1:<port>/mcp. While no match is on it says
itself what the tools are (tools.json beside the mod) and that there is nothing to direct yet. Python 3.8, nothing to
install.

    python3 direction_down_mcp.py [--port 8747]
"""

import argparse
import json
import os
import sys
import threading
import urllib.error
import urllib.request

ABOUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "tools.json")
VERSIONS = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]
# `wait` keeps a request for up to 30 seconds.
TIMEOUT = 45
NO_MATCH = ("The game is not running, or the match has no Claude Director mod. Ask the player to switch the mod on, "
            "start a match and try again.")

# A proxy of the system has no business with this computer's own address.
OPENER = urllib.request.build_opener(urllib.request.ProxyHandler({}))
printing = threading.Lock()


def say(message):
    with printing:
        sys.stdout.write(json.dumps(message, ensure_ascii=False) + "\n")
        sys.stdout.flush()


def ask_match(url, message):
    """The match's answer, None if there is no match to ask."""
    request = urllib.request.Request(url, json.dumps(message).encode("utf-8"), {
        "Content-Type": "application/json", "Accept": "application/json, text/event-stream", "Connection": "close"})
    try:
        with OPENER.open(request, timeout=TIMEOUT) as answer:
            body = answer.read()
        return json.loads(body) if body else None
    except (OSError, ValueError, urllib.error.URLError):
        return None


def without_match(message, about):
    """What can be said without one."""
    method, params = message["method"], message.get("params") or {}
    result = None
    if method == "initialize":
        wanted = params.get("protocolVersion")
        result = {"protocolVersion": wanted if wanted in VERSIONS else VERSIONS[0],
                  "capabilities": {"tools": {}, "prompts": {}},
                  "serverInfo": {"name": "direction-down-director", "title": "Direction Down: director",
                                 "version": "1.1.0"},
                  "instructions": about["instructions"]}
    elif method == "ping":
        result = {}
    elif method == "tools/list":
        result = {"tools": about["tools"]}
    elif method == "tools/call":
        result = {"content": [{"type": "text", "text": NO_MATCH}], "isError": True}
    elif method == "prompts/list":
        result = {"prompts": [{key: about["prompt"][key] for key in ("name", "title", "description")}]}
    elif method == "prompts/get" and params.get("name") == about["prompt"]["name"]:
        result = {"description": about["prompt"]["description"], "messages": [
            {"role": "user", "content": {"type": "text", "text": about["prompt"]["text"]}}]}
    if result is None:
        return {"jsonrpc": "2.0", "id": message["id"], "error": {"code": -32601, "message": "no such thing: " + method}}
    return {"jsonrpc": "2.0", "id": message["id"], "result": result}


def serve(url, message, about):
    # Only what the tools do needs the match; the rest is the same without one, and there at once.
    answer = ask_match(url, message) if message["method"] == "tools/call" else None
    say(answer or without_match(message, about))


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--port", type=int, default=8747, help="the port of the mod's setting (8747)")
    url = "http://127.0.0.1:%d/mcp" % parser.parse_args().port
    with open(ABOUT, encoding="utf-8") as f:
        about = json.load(f)
    for stream in (sys.stdin, sys.stdout):
        stream.reconfigure(encoding="utf-8")
    running = []
    for line in sys.stdin:
        try:
            message = json.loads(line)
        except ValueError:
            continue
        # Notifications and answers want nothing back.
        if not isinstance(message, dict) or "id" not in message or not isinstance(message.get("method"), str):
            continue
        # A thread each: one that waits must not hold up the next.
        thread = threading.Thread(target=serve, args=(url, message, about), daemon=True)
        thread.start()
        running = [t for t in running if t.is_alive()] + [thread]
    for thread in running:
        thread.join(TIMEOUT)


if __name__ == "__main__":
    main()
