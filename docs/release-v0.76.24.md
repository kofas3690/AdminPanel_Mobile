# AdminPanel Mobile 0.76.24

## Installed apps in the app store
With panel 7.9.108, the **App store** has a third tab, **Installed**, beside Templates and Docker Hub.

- Every container on the server, matched to the store by its image, so apps installed before are shown too: a panel or LinuxServer.io template's name, a Docker Hub image's name, or the image as it is.
- Each one shows **Running**, **Stopped** or **Unhealthy**, **New version** or **Update available** when there is one, and **Open** buttons for its web ports.
- Apps first, then each stack's containers. Search it, or show only running, stopped, or those with an update.
- Tap one for its container page: logs, settings, Recreate, Change version and Remove.
- For administrators on a full phone, as the app store. With an older panel the tab is not shown.
- New test: test/installed_test.dart, with the panel's own answer as a fixture.
