#!/usr/bin/env python3
"""clock-drift: events from two door sensors are ordered by when the server received them, not by each device's own clock; a device whose clock is more than 2 s off is flagged."""
import os
import sys
import time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "tools"))
from appplayer import AppPlayer  # noqa: E402
from mcpclient import Server  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
SERVER = os.path.join(HERE, "drift_server")
CAP = os.path.join(HERE, "captures")
SERVER_ID = "com.makemind.sample.clock_drift"


def until(s, test, tries=60):
    for _ in range(tries):
        st = s.call("door.state")
        if test(st):
            return st
        time.sleep(0.1)
    raise AssertionError(st)


# The rule, over MCP.
with Server(["dart", "run", "bin/server.dart"], cwd=SERVER) as s:
    st = until(s, lambda st: len(st["clocks"]) == 2)
    bay, office = (c for c in st["clocks"])
    assert not bay["off"] and bay["line"].startswith("loading-bay door clock "), bay
    assert office["off"] and office["line"].endswith(" · OFF BY MORE THAN 2 s"), office
    s.call("door.walk")
    st = until(s, lambda st: len(st["log"]) == 2)
    first, second = (l["line"] for l in st["log"])
    assert " office door opened" in first and " loading-bay door opened" in second, st["log"]
    assert st["naive"] == "ordered by the devices' own clocks: loading-bay door → office door", st

# The same on the screen, which is told at every report.
ap = AppPlayer()
ap.register_server(SERVER_ID, "Clock Drift", server_dir=SERVER)
ap.restart()
ap.open_server(SERVER_ID)
ap.wait_text("DEPOT 3 · DOOR LOG")
ap.wait_text("OFF BY MORE THAN 2 s", timeout=20)
ap.shot(f"{CAP}/01_office_clock_flagged.png")
ap.tap("Stand-in: someone walks office → loading bay")
ap.wait_text("ordered by the devices' own clocks: loading-bay door → office door", timeout=10)
ap.expect_text("in the order the server received them:")
ap.shot(f"{CAP}/02_received_order_kept.png")
print("clock-drift: the office sensor's clock was flagged 5 s fast; the walk was logged office then loading bay as received, where the devices' own stamps would have reversed it")
