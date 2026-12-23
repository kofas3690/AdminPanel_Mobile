# AdminPanel Mobile 0.76.7

## An alert opens its service
An alert about one service, such as a failed service or one using too much memory, now opens straight into that service's sheet. **Restart**, its recent log lines and its memory chart are right there. Before, it opened only a list filtered to that name, and you had to tap the service again.

- Close the sheet and the filtered list is behind it, as before.
- If the service is no longer there (renamed or removed), nothing opens and the list says so.
- Opening Services from its tab is unchanged.
- Works with any panel version.

## Under the hood
- `ServicesPage.openUnit`: the sheet opens once, after the list has loaded. The service sheet's log now also shows a message when the server can't be reached.
- New `test/services_open_test.dart`.
