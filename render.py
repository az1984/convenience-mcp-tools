#!/usr/bin/env python3
"""
Render mcpo.runtime.json with absolute paths for this machine.
Usage: FS_BASE=/path ./mcpo/render.py mcpo/run/mcpo.runtime.json
"""
import json, os, sys

out = sys.argv[1] if len(sys.argv) > 1 else "mcpo/run/mcpo.runtime.json"
root = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
fs   = os.environ.get("FS_BASE", os.path.join(os.path.expanduser("~"), "tools/GenAI_Filesystem"))

cfg = {
    "mcpServers": {
        "websearch": {
            "type": "stdio",
            "command": os.path.join(root, "services/websearch/.venv/bin/python"),
            "args":    [os.path.join(root, "services/python/websearch.py")],
        },
        "webfetch": {
            "type": "stdio",
            "command": os.path.join(root, "services/webfetch/.venv/bin/python"),
            "args":    [os.path.join(root, "services/python/webfetch.py")],
        },
        "filesystem": {
            "type": "stdio",
            "command": "npx",
            "args": ["-y", "@modelcontextprotocol/server-filesystem",
                     os.path.join(fs, "ro"),
                     os.path.join(fs, "staging"),
                     os.path.join(fs, "dropbox")],
        },
        "memory": {
            "type": "stdio",
            "command": "npx",
            "args": ["-y", "@modelcontextprotocol/server-memory"],
        }
    }
}

os.makedirs(os.path.dirname(out), exist_ok=True)
with open(out, "w") as f:
    json.dump(cfg, f, indent=2)
print(f"Wrote {out}")
