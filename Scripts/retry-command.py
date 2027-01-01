"""Retry a bounded CI command, stopping its child processes on timeout."""
import os
import signal
import subprocess
import sys
import time


def run(command, timeout, attempts):
    for attempt in range(1, attempts + 1):
        print(f"Attempt {attempt}/{attempts}: {command[0]} {command[1] if len(command) > 1 else ''} (limit {timeout}s)", flush=True)
        process = subprocess.Popen(command, start_new_session=True)
        try:
            status = process.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            print(f"::warning::{command[0]} exceeded {timeout}s", flush=True)
            try:
                os.killpg(process.pid, signal.SIGTERM)
                time.sleep(2)
                os.killpg(process.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            process.wait()
            status = 124
        if status == 0:
            return 0
        print(f"Command failed with status {status}", flush=True)
        if attempt < attempts:
            time.sleep(attempt * 5)
    return status


if __name__ == "__main__":
    sys.exit(run(sys.argv[3:], int(sys.argv[1]), int(sys.argv[2])))
