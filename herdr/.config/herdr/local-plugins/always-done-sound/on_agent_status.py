#!/usr/bin/env python3
import fcntl
import json
import os
import shutil
import socket
import subprocess
import tomllib
from pathlib import Path

DEFAULT_DONE_SOUNDS = [
    "/usr/share/sounds/freedesktop/stereo/complete.oga",
    "/usr/share/sounds/freedesktop/stereo/message.oga",
    "/usr/share/sounds/freedesktop/stereo/bell.oga",
]

DEFAULT_REQUEST_SOUNDS = [
    "/usr/share/sounds/freedesktop/stereo/message-new-instant.oga",
    "/usr/share/sounds/freedesktop/stereo/dialog-information.oga",
    "/usr/share/sounds/freedesktop/stereo/bell.oga",
]


def load_sound_config() -> tuple[dict, Path]:
    cfg_path = Path(
        os.environ.get("HERDR_CONFIG_PATH")
        or os.path.expanduser("~/.config/herdr/config.toml")
    )
    try:
        with cfg_path.open("rb") as f:
            data = tomllib.load(f)
        sound = data.get("ui", {}).get("sound", {})
        return (sound if isinstance(sound, dict) else {}), cfg_path.parent
    except Exception:
        return {}, cfg_path.parent


def is_agent_muted(agent: str | None, sound_cfg: dict) -> bool:
    if not agent:
        return False
    key = agent.strip().lower()
    agents_cfg = sound_cfg.get("agents", {})
    if isinstance(agents_cfg, dict) and key in agents_cfg:
        val = str(agents_cfg[key]).strip().lower()
        if val == "off":
            return True
        if val == "on":
            return False
    # Match Herdr default: droid is muted unless explicitly turned on.
    return key == "droid"


def resolve_sound_file(kind: str, sound_cfg: dict, cfg_dir: Path) -> str | None:
    keys = ("done_path", "path") if kind == "done" else ("request_path", "path")
    for k in keys:
        raw = sound_cfg.get(k)
        if isinstance(raw, str) and raw.strip():
            p = Path(os.path.expanduser(raw.strip()))
            if not p.is_absolute():
                p = cfg_dir / p
            if p.is_file():
                return str(p)

    fallbacks = DEFAULT_DONE_SOUNDS if kind == "done" else DEFAULT_REQUEST_SOUNDS
    for path in fallbacks:
        if os.path.isfile(path):
            return path
    return None


def is_pane_focused(pane_id: str, workspace_id: str) -> bool:
    sock_path = os.environ.get("HERDR_SOCKET_PATH")
    if not sock_path:
        return False
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
            s.settimeout(1.0)
            s.connect(sock_path)
            s.sendall(
                (json.dumps({"id": "snd:ws", "method": "workspace.list", "params": {}}) + "\n").encode()
            )
            ws_resp = json.loads(s.makefile("r", encoding="utf-8").readline())
        workspaces = ws_resp.get("result", {}).get("workspaces", [])
        focused_ws = next((w for w in workspaces if w.get("focused")), None)
        if not focused_ws or focused_ws.get("workspace_id") != workspace_id:
            return False

        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
            s.settimeout(1.0)
            s.connect(sock_path)
            s.sendall(
                (json.dumps({"id": "snd:p", "method": "pane.current", "params": {}}) + "\n").encode()
            )
            p_resp = json.loads(s.makefile("r", encoding="utf-8").readline())
        cur = p_resp.get("result", {}).get("pane", {})
        return cur.get("pane_id") == pane_id
    except Exception:
        return False


def play_sound(path: str) -> None:
    if os.environ.get("HERDR_DISABLE_SOUND"):
        return

    env = os.environ.copy()
    env.setdefault("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")

    candidates = [
        ("pw-play", [path]),
        ("paplay", [path]),
        ("ffplay", ["-nodisp", "-autoexit", "-loglevel", "quiet", path]),
        ("mpv", ["--no-video", "--really-quiet", path]),
        ("mpg123", ["-q", path]),
    ]
    for binary, args in candidates:
        exe = shutil.which(binary)
        if exe:
            subprocess.Popen(
                [exe, *args],
                env=env,
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
            return


def update_and_get_prev_status(state_dir: Path, pane_id: str, new_status: str) -> str | None:
    state_dir.mkdir(parents=True, exist_ok=True)
    lock_path = state_dir / "state.lock"
    state_path = state_dir / "state.json"

    with lock_path.open("a+") as lock_file:
        fcntl.flock(lock_file.fileno(), fcntl.LOCK_EX)
        try:
            state = {}
            if state_path.is_file():
                try:
                    state = json.loads(state_path.read_text(encoding="utf-8"))
                    if not isinstance(state, dict):
                        state = {}
                except Exception:
                    state = {}
            prev = state.get(pane_id)
            state[pane_id] = new_status
            tmp_path = state_dir / f"state.json.{os.getpid()}.tmp"
            tmp_path.write_text(json.dumps(state), encoding="utf-8")
            os.replace(tmp_path, state_path)
            return prev if isinstance(prev, str) else None
        finally:
            fcntl.flock(lock_file.fileno(), fcntl.LOCK_UN)


def main() -> int:
    raw_event = os.environ.get("HERDR_PLUGIN_EVENT_JSON", "")
    if not raw_event:
        return 0
    try:
        event = json.loads(raw_event)
    except Exception:
        return 0

    data = event.get("data", {})
    if data.get("type") != "pane_agent_status_changed":
        return 0

    pane_id = data.get("pane_id")
    workspace_id = data.get("workspace_id", "")
    new_status = data.get("agent_status")
    agent = data.get("agent")
    if not pane_id or not new_status:
        return 0

    state_dir = Path(
        os.environ.get("HERDR_PLUGIN_STATE_DIR")
        or os.path.expanduser("~/.local/state/herdr/plugins/always-done-sound")
    )
    prev_status = update_and_get_prev_status(state_dir, pane_id, new_status)

    sound_cfg, cfg_dir = load_sound_config()
    if is_agent_muted(agent, sound_cfg):
        return 0

    # Agent finished working: play ALWAYS, regardless of focus.
    finished = (
        (prev_status == "working" and new_status in ("idle", "done"))
        or (new_status == "done" and prev_status != "done")
    )
    if finished:
        sound_file = resolve_sound_file("done", sound_cfg, cfg_dir)
        if sound_file:
            play_sound(sound_file)
        return 0

    # Preserve request/blocked sound for unfocused panes (since built-in ui.sound is disabled to avoid double done sounds).
    if new_status == "blocked" and prev_status != "blocked":
        if not is_pane_focused(pane_id, workspace_id):
            sound_file = resolve_sound_file("request", sound_cfg, cfg_dir)
            if sound_file:
                play_sound(sound_file)

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
