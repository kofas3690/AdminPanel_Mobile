# AdminPanel Mobile 0.76.5

## Service memory on the Services screen
Needs panel 7.9.88.

- Each service of 32 MB or more shows its memory under its name, such as "Memory 1.0 GB (13%), growing". It is in the warning color when the service holds a quarter of the memory or more, or keeps growing.
- **Biggest memory first** sorts the list.
- A service's sheet shows **Memory, last 24 hours**: a small chart and what it holds now. When it grows like a leak, it also shows the rise. **Restart** is right above it.

## Under the hood
- New `lib/service_memory.dart`: `ServiceMemory`, `ServiceMemoryHistory` and `ServiceMemoryCard` (it reuses the containers' `HistoryPainter`). `lib/api.dart`: `serviceMemory()` and `serviceMemoryHistory()`. Feature `service_memory`.
- `test/service_memory_view_test.dart`, with real answers from the panel (`service_memory_788`, `service_memory_history_788`).
