# AdminPanel Mobile 0.63.0

## Time limit and retries (needs panel 7.9.37)
A container on a schedule now shows its **time limit and retries** (the web's Time limit and retries, panel 7.9.34) in its Schedule section:
- **Time limit:** how long a run may take, such as 30 min, or none.
- **Retries:** how many tries after a failed run, and how far apart.
- **Next try:** when a retry is booked.
- **Timed out:** when the last run was stopped because it took too long, the Schedule section says so, and so does that run in **Runs** ("Timed out (stopped: it took too long)" instead of "Failed").

An administrator on a full phone has a **Time limit and retries** button with the web's choices:
- **Time limit:** none, 5 min to 1 day.
- **Retries:** none, 1, 2 or 3.
- **Wait between tries:** 1 min to 2 h.

The phone asks first and says what will change. A run going on now keeps the limit it started with. With an older panel the section is as before.

## Fixed
- A refused **Recreate** showed its reason twice: once in red, then again in its log. The log now leaves out the line that only repeats it. (The refusal itself, "because it has ulimits", is fixed on the panel in 7.9.37: ulimits are carried over.)

## Under the hood
- `lib/containers.dart`: `ContainerSchedule` reads `timeout`, `retries`, `retry_wait`, `timed_out` and `retry_at` (`timeoutWords`, `retriesWords`); `JobRun.timedOut`; `minutesWords`, `jobTimeouts`, `jobRetryWaits`.
- `lib/api.dart`: `containerJobLimits` (`POST /api/mobile/v1/containers/{id}/joblimits`, Idempotency-Key).
- Shown only with `features.container_joblimits` and the `container_schedule` capability.
- `RecreateJob.logLines`: its log without the line that repeats its error.
- Test `test/container_limits_test.dart` with 4 new fixtures recorded from the panel.
