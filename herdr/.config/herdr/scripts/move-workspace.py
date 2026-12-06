#!/usr/bin/env python3
import json
import os
import socket
import sys


def rpc(sock_path: str, req: dict) -> dict:
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
        s.settimeout(3.0)
        s.connect(sock_path)
        s.sendall((json.dumps(req) + "\n").encode("utf-8"))
        f = s.makefile("r", encoding="utf-8")
        line = f.readline()
        if not line:
            raise RuntimeError("Empty response from herdr server")
        return json.loads(line)


def main() -> int:
    if len(sys.argv) != 2 or sys.argv[1] not in ("up", "down"):
        sys.stderr.write("Usage: move-workspace.py <up|down>\n")
        return 2

    direction = sys.argv[1]
    sock_path = os.environ.get("HERDR_SOCKET_PATH") or os.path.expanduser(
        "~/.config/herdr/herdr.sock"
    )

    resp = rpc(sock_path, {"id": "move-ws:list", "method": "workspace.list", "params": {}})
    workspaces = resp.get("result", {}).get("workspaces", [])
    if len(workspaces) < 2:
        return 0

    workspaces.sort(key=lambda w: w.get("number", 0))

    active_id = os.environ.get("HERDR_ACTIVE_WORKSPACE_ID")
    idx = None
    if active_id:
        for i, w in enumerate(workspaces):
            if w.get("workspace_id") == active_id:
                idx = i
                break
    if idx is None:
        for i, w in enumerate(workspaces):
            if w.get("focused"):
                idx = i
                active_id = w.get("workspace_id")
                break

    if idx is None or not active_id:
        return 0

    if direction == "up":
        if idx <= 0:
            return 0
        before_id = workspaces[idx - 1]["workspace_id"]
    else:
        if idx >= len(workspaces) - 1:
            return 0
        before_id = workspaces[idx + 2]["workspace_id"] if idx + 2 < len(workspaces) else None

    move_resp = rpc(
        sock_path,
        {
            "id": "move-ws:move",
            "method": "workspace.move_block",
            "params": {
                "workspace_ids": [active_id],
                "before_workspace_id": before_id,
            },
        },
    )
    if "error" in move_resp:
        sys.stderr.write(json.dumps(move_resp["error"]) + "\n")
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
