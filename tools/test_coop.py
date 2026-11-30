"""Start isolated host and guest processes for the shared mountain-pass scenario."""
import argparse
from contextlib import ExitStack
import os
from pathlib import Path
import socket
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--pack", type=Path, help="Local playable PCK or exported executable")
    parser.add_argument("--project", type=Path, default=ROOT / "GodotPrototype")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="hobbit-coop-test-") as folder, ExitStack() as stack:
        state = Path(folder)
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
            probe.bind(("127.0.0.1", 0))
            port = probe.getsockname()[1]
        workers = {}
        try:
            for role in ("host", "guest"):
                profile = state / role
                profile.mkdir()
                env = dict(os.environ, APPDATA=str(profile), XDG_DATA_HOME=str(profile), XDG_CONFIG_HOME=str(profile))
                command = [args.godot, "--headless", "--audio-driver", "Dummy"]
                if args.pack:
                    command += ["--main-pack", str(args.pack.resolve(strict=True))]
                else:
                    command += ["--path", str(args.project.resolve(strict=True))]
                command += ["--script", str(ROOT / "tests/mountain_party.gd"), "--", role, str(state), str(port)]
                log = stack.enter_context((state / (role + ".log")).open("wb"))
                workers[role] = subprocess.Popen(command, env=env, stdout=log, stderr=subprocess.STDOUT)
            deadline = time.monotonic() + 210
            while time.monotonic() < deadline and any(p.poll() is None for p in workers.values()):
                if any(p.poll() not in (0, None) for p in workers.values()):
                    break
                time.sleep(.25)
        finally:
            for proc in workers.values():
                if proc.poll() is None:
                    proc.kill()
                proc.wait()
        passed = True
        for role, process in workers.items():
            output = (state / (role + ".log")).read_text(encoding="utf8", errors="replace")
            print(output.rstrip())
            passed &= process.returncode == 0 and f"CH04 NET {role} errors 0" in output
        return 0 if passed else 1


if __name__ == "__main__":
    raise SystemExit(main())
