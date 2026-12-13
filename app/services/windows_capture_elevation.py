"""Start a short-lived elevated backend for Windows packet capture."""

import base64
import os
import socket
import subprocess
import sys
import time
from pathlib import Path
from urllib.error import URLError
from urllib.request import urlopen


class CaptureElevationError(RuntimeError):
    pass


def _ps_quote(value: str) -> str:
    return "'" + value.replace("'", "''") + "'"


def _unused_loopback_port() -> int:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as listener:
        listener.bind(("127.0.0.1", 0))
        return int(listener.getsockname()[1])


def _elevated_server_script(port: int, parent_pid: int) -> str:
    executable = sys.executable
    working_directory = str(Path.cwd())
    if getattr(sys, "frozen", False):
        arguments = ["--host", "127.0.0.1", "--port", str(port)]
    else:
        arguments = [
            "-m",
            "uvicorn",
            "app.main:app",
            "--host",
            "127.0.0.1",
            "--port",
            str(port),
        ]

    ps_arguments = ", ".join(_ps_quote(arg) for arg in arguments)
    local_token = os.environ.get("CYBERSENTINEL_LOCAL_TOKEN", "")
    return "\n".join(
        [
            "$ErrorActionPreference = 'Stop'",
            f"$env:CYBERSENTINEL_PARENT_PID = '{parent_pid}'",
            f"$env:CYBERSENTINEL_LOCAL_TOKEN = {_ps_quote(local_token)}",
            f"$arguments = @({ps_arguments})",
            "try {",
            f"  Start-Process -FilePath {_ps_quote(executable)} "
            f"-ArgumentList $arguments -WorkingDirectory {_ps_quote(working_directory)} "
            "-Verb RunAs -WindowStyle Hidden",
            "  exit 0",
            "} catch {",
            "  exit 1223",
            "}",
        ]
    )


def _wait_for_server(port: int, timeout_seconds: float = 90.0) -> bool:
    deadline = time.monotonic() + timeout_seconds
    health_url = f"http://127.0.0.1:{port}/health"
    while time.monotonic() < deadline:
        try:
            with urlopen(health_url, timeout=0.5) as response:
                if response.status == 200:
                    return True
        except (OSError, URLError):
            time.sleep(0.25)
    return False


def start_elevated_capture_backend(parent_pid: int) -> str:
    if sys.platform != "win32":
        raise CaptureElevationError("Windows elevation is only available on Windows.")
    if parent_pid <= 0:
        raise CaptureElevationError("The desktop application process could not be identified.")
    try:
        os.kill(parent_pid, 0)
    except OSError as exc:
        raise CaptureElevationError("The desktop application is no longer running.") from exc

    port = _unused_loopback_port()
    script = _elevated_server_script(port, parent_pid)
    encoded_script = base64.b64encode(script.encode("utf-16le")).decode("ascii")
    try:
        completed = subprocess.run(
            [
                "powershell.exe",
                "-NoProfile",
                "-NonInteractive",
                "-EncodedCommand",
                encoded_script,
            ],
            capture_output=True,
            timeout=180,
            creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise CaptureElevationError("Could not open the Windows permission prompt.") from exc

    if completed.returncode != 0:
        raise CaptureElevationError("Windows administrator permission was not granted.")
    if not _wait_for_server(port):
        raise CaptureElevationError("The elevated capture backend did not start.")
    return f"http://127.0.0.1:{port}"
