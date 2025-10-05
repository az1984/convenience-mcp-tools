# Portable MCP Stack v2 (Independent services + Prepare script)

- MCPO hub + 5 MCP servers, each with its own launcher and env.
- `prepare.sh` pre-installs Python deps, optional MCPO venv, and prewarms Node MCPs.
- `toolchain.env` pins per-app Python/pip/npx tools without editing scripts.

## One-time prep
```bash
cd portable_mcp_stack_v2
chmod +x prepare.sh control.sh mcpo/mcpoctl.sh services/*/appctl.sh
# Adjust tool paths in toolchain.env if needed
./prepare.sh
```

## Run
```bash
./control.sh start
./control.sh status
./control.sh logs
open http://127.0.0.1:${PORT_MCPO:-8000}/docs
```

## Config files
- `stack.env` — ports, FS paths, and MCPO config mode (**default: sse**).
- `toolchain.env` — per-app toolchain (Python, pip, npx), prep toggles.
- `services/<name>/app.env` — per-app runtime (venv dir, req files, run mode).
