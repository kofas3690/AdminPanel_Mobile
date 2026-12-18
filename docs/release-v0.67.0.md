# AdminPanel Mobile 0.67.0

## Logs (needs panel 7.9.46)
The web panel's Logs explorer (7.9.44) is on the phone, under **More, Logs**: the server's system journal, read only.

**The chart:** how many entries match over time, errors, warnings and the rest stacked in their colours, with the totals. A burst of errors stands out at a glance. **Tap a bar** to see just that time; a bar shows the window, with **Zoom out** and **Back**.

**Filters:** 1 hour, 6 hours, 24 hours, 7 days or this boot; errors, warnings and worse, info and worse, or everything; one source (pick from the list, searchable); and a search of the messages.

**The entries:** the newest 200 (or 500), newest first, errors in red. New entries arrive every 10 seconds unless you switch **Live** off or are zoomed in. When there are more than shown, tap a bar for older ones.

**An entry:** tap it for its full message and details (unit, source, process, user, host, container, code location), then:
- **Everything around this time:** five minutes either side, from every source, at every priority.
- **Only** its source.
- **Copy** the line.

The command line and environment of a process are never shown, as they can hold passwords.

**From Uptime:** a monitor's screen has **Logs around the last failure**, which opens the logs five minutes either side of its newest failed check.

With an older panel there is no Logs item.

## Under the hood
- `lib/journal.dart`: `JournalEntry`, `JournalList`, `JournalVolume` (buckets `[t, errors, warnings, other]`), `JournalDetail`, `parseSources`, `prioLevel`, `fieldWords`.
- `lib/journal_page.dart`: `JournalPage` (the chart, the filters, the live tail, the entry sheet).
- `lib/api.dart`: `journal` (with `after` for new entries, or `start` and `end`), `journalVolume`, `journalEntry`, `journalSources`.
- `lib/uptime_page.dart`: Logs around the last failure. Shown with `features.journal`.
- Test `test/journal_test.dart` with 4 fixtures recorded from the panel.
