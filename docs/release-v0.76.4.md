# AdminPanel Mobile 0.76.4

## A service using too much memory
Needs panel 7.9.87. The phone is told when one system service holds a large share of the memory (a quarter, or half: critical) or keeps growing as with a leak. On one server polkitd grew to 6 GB over 11 days.

- The alert names the service and opens it, where **Restart** frees the memory.
- When it clears, usually after a restart, a calm "back to a normal size" follows.

## Under the hood
- `isServiceMemoryEvent()` in `lib/models.dart`; the alert list shows these events with the memory icon.
- `test/service_memory_test.dart`, with real events from the panel (`service_memory_events_787`).
