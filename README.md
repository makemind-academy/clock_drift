# clock-drift

Each door sensor stamps its events with its own clock, and a board whose clock was never set right can be seconds off. Ordered by those stamps, a person seems to come through the loading bay before the office door they walked through first. So the log is ordered by the time the server received each event, with the device's own stamp kept beside it. Every sensor's clock is compared with the server's at each heartbeat, and a sensor more than 2 s off is flagged on screen. The screen subscribes to `building://doors` once and is told at every report.

There is no hardware here: `doors/doors.c` is a C stand-in for two door sensors — the loading-bay door with a correct clock and the office door with a clock 5 s fast. The walk button stands in for a person going through the office door and, 1 s later, the loading-bay door, and is labelled as such. The screen says so.

| | Office door | Loading-bay door |
|---|---|---|
| sensor clock | +5.0 s · flagged | +0.0 s |
| person walks through | first | 1 s later |
| device stamp | 5 s after the real time | the real time |
| log (order received) | first | second |
| ordered by device stamps | second | first — wrong |

## What is here

- `doors/` — the C stand-in.
- `drift_server/` — Dart MCP server (`mcp_server` from pub.dev) that orders events by the time it received them, keeps the device stamp beside each, measures each sensor's clock against its own at every heartbeat and flags drift over 2 s, publishes the resource and notifies subscribers, and serves the app's page as a `ui://` resource.
- `clock_drift.mbd/` — the app as a folder of JSON. No build step.
- `captures/` — screenshots taken from AppPlayer by `verify.py`.
- `verify.py`, `verify.sh` — the check.

## Open it in AppPlayer

Build the sensors (`cc -O2 -o doors doors.c` in `doors/`), then add a server app with command `dart`, arguments `run <absolute path>/drift_server/bin/server.dart`. The server finds its own files from where it is, so no working folder is needed.

## Verify

```bash
bash verify.sh
```

Over MCP first, then on the screen, following the table above.
