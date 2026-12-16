# AdminPanel Mobile 0.64.0

## Recreate says what blocks it (needs panel 7.9.38)
Before, a container's screen offered **Recreate with the newer image**, and only after you pressed it (and confirmed) said that it could not be recreated from the panel. That is how code-server on testserver1 showed "because it has ulimits".

Now the panel runs the same check when the screen opens. When something cannot be carried over (such as devices, or the host's processes), the screen says so in place of the Recreate button: "It cannot be recreated from the panel, because it has devices. Recreate it on the command line (or with Compose) instead." The newer-image note above it points there too.

Ulimits no longer block it at all since panel 7.9.37. With an older panel the screen is as before.

## Under the hood
- `lib/containers.dart`: `ContainerDetail.recreateBlocked` (`recreate_blocked`, up to 10 reasons), `recreateBlockedWords`; `updateHint(blocked:)`.
- Test `test/recreate_blocked_test.dart` with a fixture recorded from the panel.
