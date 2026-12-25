# AdminPanel Mobile 0.76.21

## The app store
With panel 7.9.105, More, **App store** (it was App templates) has two tabs: **Templates** (the panel's own and LinuxServer.io, as before) and **Docker Hub**.

- **Docker Hub before you search:** the most pulled images of Docker and well-known publishers. Chips show Most pulled, Official or Other publishers, and you can pick one category or one publisher. Each image shows who made it, its stars, downloads and when it was updated, with a **Get** button.
- **Search** any public image on Docker Hub.
- **An image's page:** its numbers, a link to its page on Docker Hub, **Get latest**, and its **Versions** with their size and the processors each is built for. A version this server cannot run is shown but cannot be chosen. Images not made by Docker say who made them.
- **Get:** downloads that version (followed live), then reads the ports and folders the image declares and fills in a short form: the name, each port's number and who can reach it (all addresses, this server only, or VPN only), which folders to keep under /srv/apps/NAME, and any variables. **Start** asks first (with your fingerprint when that is on), and is followed live, with **Open the container** at the end.
- With an older panel the screen stays App templates, as before.
- New test: test/hub_test.dart, with the panel's own answers as fixtures.
