"""Local phone dashboard for the simulated UART elevator. Python 3.8+."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlsplit

BASE = Path(__file__).resolve().parent
PAGE = (BASE / "dashboard.html").read_bytes()
STATE_NAMES = ["Idle", "Start delay", "Moving", "Settling",
               "Door opening", "Door open", "Door closing"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--vsim", default="vsim", help="Path to vsim.exe if not on PATH")
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument("--headless", action="store_true", help="Run without the Questa GUI")
    args = parser.parse_args()
    vsim = shutil.which(args.vsim)
    if not vsim:
        raise SystemExit("Cannot find vsim. Open a QuestaSim command prompt or use --vsim with its full path.")
    sessions = BASE / "sessions"
    sessions.mkdir(exist_ok=True)
    session = Path(tempfile.mkdtemp(prefix="session_", dir=str(sessions)))
    (session / "inbox").mkdir()
    (session / "inbox" / "commands.txt").touch()
    shutil.copyfile(BASE / ("run.do" if args.headless else "run_gui.do"), session / "run.do")
    lock = threading.Lock()
    next_command = 1

    class Handler(BaseHTTPRequestHandler):
        def reply(self, code, body, content_type="application/json"):
            if not isinstance(body, bytes):
                body = json.dumps(body).encode("utf-8")
            self.send_response(code)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            self.wfile.write(body)

        def do_GET(self):
            path = urlsplit(self.path).path
            if path == "/":
                return self.reply(200, PAGE, "text/html; charset=utf-8")
            if path == "/api/status":
                try:
                    values = (session / "status.txt").read_text().split()
                    if len(values) != 3:
                        raise ValueError("incomplete")
                    floor, state, flags = map(int, values)
                    if not (0 <= floor <= 9 and 0 <= state < len(STATE_NAMES)):
                        raise ValueError("invalid")
                    return self.reply(200, {
                        "ready": True, "floor": floor, "state": STATE_NAMES[state],
                        "moving": bool(flags & 1), "up": bool(flags & 2),
                        "door_open": bool(flags & 4)
                    })
                except (OSError, ValueError):
                    return self.reply(200, {"ready": False})
            return self.reply(404, {"error": "Not found"})

        def do_POST(self):
            nonlocal next_command
            if urlsplit(self.path).path != "/api/command":
                return self.reply(404, {"error": "Not found"})
            try:
                size = int(self.headers.get("Content-Length", "0"))
                if not 0 < size <= 1024:
                    raise ValueError("Invalid request size")
                data = json.loads(self.rfile.read(size))
                floor = data["floor"]
                if type(floor) is not int or not 0 <= floor <= 9:
                    raise ValueError("Invalid floor")
            except (ValueError, KeyError, TypeError):
                return self.reply(400, {"error": "Choose a floor from 0 to 9"})
            with lock:
                with (session / "inbox" / "commands.txt").open("a", encoding="ascii") as queue:
                    queue.write(str(floor) + "\n")
                next_command += 1
            return self.reply(200, {"queued": floor})

        def log_message(self, format, *args):
            pass

    server = ThreadingHTTPServer(("0.0.0.0", args.port), Handler)
    env = os.environ.copy()
    env["ELEVATOR_SOURCE"] = (BASE / "elevator_live.v").as_posix()
    env["ELEVATOR_TESTBENCH"] = (BASE / "tb_phone_bridge.v").as_posix()
    try:
        process = subprocess.Popen([vsim, "-c" if args.headless else "-gui", "-do", "run.do"], cwd=str(session), env=env)
    except OSError as exc:
        server.server_close()
        raise SystemExit("Could not start QuestaSim: %s" % exc)
    print("\nDashboard on this PC: http://localhost:%d" % args.port, flush=True)
    print("On your phone, open http://<PC-LAN-IP>:%d on the same Wi-Fi." % args.port, flush=True)
    print("Use Ctrl+C to stop. Session files: %s\n" % session, flush=True)

    def watch_simulator():
        code = process.wait()
        print("\nQuestaSim exited (code %s). Check its messages above." % code, flush=True)
        server.shutdown()

    threading.Thread(target=watch_simulator, daemon=True).start()
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nStopping demo.", flush=True)
    finally:
        server.server_close()
        if process.poll() is None:
            process.terminate()
            try:
                process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()


if __name__ == "__main__":
    main()
