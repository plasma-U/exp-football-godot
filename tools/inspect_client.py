"""Stdlib-only Python client & CLI for Godot InspectionAPIServer."""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from typing import Any, Dict, List, Optional

DEFAULT_GODOT_BIN = r"C:\Users\kelsa\Desktop\godot\Godot_v4.8-stable_win64_console.exe"


class GodotInspectClient:
    """HTTP loopback client supporting hybrid attach-or-launch control of Godot 4.x."""

    def __init__(
        self,
        host: str = "127.0.0.1",
        port: int = 19870,
        godot_bin: str = DEFAULT_GODOT_BIN,
        project_dir: Optional[str] = None,
    ) -> None:
        self.host = host
        self.port = port
        self.base_url = f"http://{host}:{port}"
        self.godot_bin = godot_bin
        self.project_dir = project_dir or os.path.abspath(
            os.path.join(os.path.dirname(__file__), "..")
        )
        self.launched_proc: Optional[subprocess.Popen[bytes]] = None
        self.attached: bool = False

    def _request(
        self,
        method: str,
        path: str,
        payload: Optional[Dict[str, Any]] = None,
        timeout: float = 60.0,
    ) -> Dict[str, Any]:
        url = f"{self.base_url}{path}"
        data = None
        headers = {"Connection": "close"}
        if payload is not None:
            data = json.dumps(payload).encode("utf-8")
            headers["Content-Type"] = "application/json"
            headers["Content-Length"] = str(len(data))
        req = urllib.request.Request(url, data=data, headers=headers, method=method)
        try:
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                raw = resp.read().decode("utf-8")
                return json.loads(raw) if raw else {}
        except urllib.error.HTTPError as exc:
            raw = exc.read().decode("utf-8", errors="replace")
            try:
                err_body = json.loads(raw)
            except json.JSONDecodeError:
                err_body = {"error": raw}
            raise RuntimeError(f"HTTP {exc.code} on {method} {path}: {err_body}") from exc

    def health(self, timeout: float = 2.0) -> Dict[str, Any]:
        return self._request("GET", "/health", timeout=timeout)

    def connect_or_launch(
        self,
        scene: str = "res://tests/test_11v11.tscn",
        resolution: str = "1280x720",
        timeout: float = 25.0,
    ) -> Dict[str, Any]:
        try:
            info = self.health(timeout=1.5)
            self.attached = True
            return {"mode": "attached", "health": info}
        except (urllib.error.URLError, TimeoutError, OSError, RuntimeError):
            pass

        cmd = [
            self.godot_bin,
            "--path",
            self.project_dir,
            "--resolution",
            resolution,
            scene,
            "--",
            "--inspect-api",
            f"--inspect-port={self.port}",
        ]
        self.launched_proc = subprocess.Popen(
            cmd,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        self.attached = False

        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            if self.launched_proc.poll() is not None:
                raise RuntimeError(
                    f"Godot exited prematurely with code {self.launched_proc.returncode}"
                )
            try:
                info = self.health(timeout=1.5)
                return {"mode": "launched", "health": info}
            except (urllib.error.URLError, TimeoutError, OSError, RuntimeError):
                time.sleep(0.25)

        self.close()
        raise TimeoutError(f"Timed out waiting for InspectionAPI on {self.base_url}")

    def close(self) -> None:
        if self.launched_proc is not None and self.launched_proc.poll() is None:
            try:
                self.quit()
            except Exception:
                pass
            try:
                self.launched_proc.wait(timeout=5.0)
            except subprocess.TimeoutExpired:
                self.launched_proc.terminate()
        self.launched_proc = None

    def state(self, actor: str = "", include_bones: bool = True) -> Dict[str, Any]:
        params = {"include_bones": "1" if include_bones else "0"}
        if actor:
            params["actor"] = actor
        qs = urllib.parse.urlencode(params)
        return self._request("GET", f"/state?{qs}")

    def load_scene(self, scene: str, start_paused: bool = True) -> Dict[str, Any]:
        return self._request("POST", "/scene/load", {"scene": scene, "start_paused": start_paused})

    def setup_state(self, **kwargs: Any) -> Dict[str, Any]:
        return self._request("POST", "/state/setup", kwargs)

    def set_input(self, **kwargs: Any) -> Dict[str, Any]:
        return self._request("POST", "/input/set", kwargs)

    def clear_input(self) -> Dict[str, Any]:
        return self._request("POST", "/input/clear", {})

    def pause(self) -> Dict[str, Any]:
        return self._request("POST", "/sim/pause", {})

    def resume(self) -> Dict[str, Any]:
        return self._request("POST", "/sim/resume", {})

    def time_scale(self, scale: float) -> Dict[str, Any]:
        return self._request("POST", "/sim/time_scale", {"scale": scale})

    def step(self, **kwargs: Any) -> Dict[str, Any]:
        return self._request("POST", "/sim/step", kwargs, timeout=180.0)

    def sequence(self, **kwargs: Any) -> Dict[str, Any]:
        return self._request("POST", "/sim/sequence", kwargs, timeout=240.0)

    def camera_inspect(self, **kwargs: Any) -> Dict[str, Any]:
        return self._request("POST", "/camera/inspect", kwargs)

    def camera_mode(self, mode: Any) -> Dict[str, Any]:
        return self._request("POST", "/camera/mode", {"mode": mode})

    def release_camera(self) -> Dict[str, Any]:
        return self._request("POST", "/camera/release", {})

    def capture_frame(
        self,
        session: str = "default",
        tag: str = "frame",
        focus_actor: str = "",
    ) -> Dict[str, Any]:
        return self._request(
            "POST",
            "/capture/frame",
            {"session": session, "tag": tag, "focus_actor": focus_actor},
        )

    def quit(self) -> Dict[str, Any]:
        return self._request("POST", "/quit", {}, timeout=5.0)


def _parse_json_arg(raw: str) -> Dict[str, Any]:
    val = json.loads(raw)
    if not isinstance(val, dict):
        raise ValueError("Expected JSON object")
    return val


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="CLI for Godot InspectionAPIServer")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=19870)
    sub = parser.add_subparsers(dest="cmd", required=True)

    sub.add_parser("health")

    p_launch = sub.add_parser("launch")
    p_launch.add_argument("--scene", default="res://tests/test_11v11.tscn")
    p_launch.add_argument("--resolution", default="1280x720")

    p_scene = sub.add_parser("scene")
    p_scene.add_argument("name")
    p_scene.add_argument("--running", action="store_true")

    p_setup = sub.add_parser("setup")
    p_setup.add_argument("json_body")

    p_state = sub.add_parser("state")
    p_state.add_argument("--actor", default="")
    p_state.add_argument("--no-bones", action="store_true")

    p_cam = sub.add_parser("camera")
    p_cam.add_argument("json_body")

    sub.add_parser("release-camera")

    p_input = sub.add_parser("input")
    p_input.add_argument("json_body")

    sub.add_parser("clear-input")

    p_step = sub.add_parser("step")
    p_step.add_argument("json_body")

    p_seq = sub.add_parser("sequence")
    p_seq.add_argument("json_body")

    p_cap = sub.add_parser("capture")
    p_cap.add_argument("--session", default="default")
    p_cap.add_argument("--tag", default="frame")
    p_cap.add_argument("--focus", default="")

    sub.add_parser("quit")

    args = parser.parse_args(argv)
    client = GodotInspectClient(host=args.host, port=args.port)

    if args.cmd == "health":
        res = client.health()
    elif args.cmd == "launch":
        res = client.connect_or_launch(scene=args.scene, resolution=args.resolution)
    elif args.cmd == "scene":
        res = client.load_scene(args.name, start_paused=not args.running)
    elif args.cmd == "setup":
        res = client.setup_state(**_parse_json_arg(args.json_body))
    elif args.cmd == "state":
        res = client.state(actor=args.actor, include_bones=not args.no_bones)
    elif args.cmd == "camera":
        res = client.camera_inspect(**_parse_json_arg(args.json_body))
    elif args.cmd == "release-camera":
        res = client.release_camera()
    elif args.cmd == "input":
        res = client.set_input(**_parse_json_arg(args.json_body))
    elif args.cmd == "clear-input":
        res = client.clear_input()
    elif args.cmd == "step":
        res = client.step(**_parse_json_arg(args.json_body))
    elif args.cmd == "sequence":
        res = client.sequence(**_parse_json_arg(args.json_body))
    elif args.cmd == "capture":
        res = client.capture_frame(session=args.session, tag=args.tag, focus_actor=args.focus)
    elif args.cmd == "quit":
        res = client.quit()
    else:
        raise ValueError(f"Unknown command: {args.cmd}")

    print(json.dumps(res, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
