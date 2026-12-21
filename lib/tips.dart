import 'package:material_ui/material_ui.dart';
import 'tips_store.dart';
import 'ui.dart';

export 'tips_store.dart';

// The widgets of the tips (app 0.72.0): the screens' tip card, the welcome slides and More, Tips and setup list.

/// A tip card for the top of a screen, shown the first time that screen is opened, until "Got it" (or Skip).
class ScreenTip extends StatefulWidget {
  final String screen;
  const ScreenTip(this.screen, {super.key});
  @override
  State<ScreenTip> createState() => _ScreenTipState();
}

class _ScreenTipState extends State<ScreenTip> {
  int i = 0;

  @override
  void initState() {
    super.initState();
    Tips.instance.addListener(_changed);
  }

  @override
  void dispose() {
    Tips.instance.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final t = Tips.instance;
    if (!t.shows(widget.screen)) return const SizedBox.shrink();
    final list = screenTips[widget.screen]!;
    final c = context.c;
    final (title, text) = list[i < list.length ? i : list.length - 1];
    final last = i >= list.length - 1;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.brand.withAlpha(150))),
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.lightbulb_outline_rounded, size: 18, color: c.brand),
            const SizedBox(width: 8),
            Expanded(child: Text(title, style: TextStyle(color: c.ink, fontSize: 15, fontWeight: FontWeight.w700))),
            if (list.length > 1) Padding(padding: const EdgeInsets.only(right: 6), child: Text('${i + 1} of ${list.length}', style: TextStyle(color: c.muted, fontSize: 12))),
          ]),
          const SizedBox(height: 6),
          Text(text, style: TextStyle(color: c.ink, fontSize: 13.5, height: 1.35)),
          Row(children: [
            TextButton(
              onPressed: () => t.setOn(false),
              child: Text('Turn off tips', style: TextStyle(color: c.muted, fontSize: 12.5)),
            ),
            const Spacer(),
            if (!last) TextButton(onPressed: () => t.markSeen(widget.screen), child: const Text('Skip')),
            TextButton(
              onPressed: () {
                if (last) {
                  t.markSeen(widget.screen);
                } else {
                  setState(() => i++);
                }
              },
              child: Text(last ? 'Got it' : 'Next'),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// Three slides the very first time the app opens, before a server is paired.
class WelcomePage extends StatefulWidget {
  final VoidCallback onDone;
  const WelcomePage({super.key, required this.onDone});
  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> {
  final pages = PageController();
  int at = 0;

  static const slides = [
    (Icons.dns_rounded, 'Your servers in your pocket', 'See how your Linux servers are doing, get their alerts, and fix things from anywhere, with the AdminPanel on each server.'),
    (Icons.qr_code_scanner_rounded, 'Pair once', 'On the server\'s web panel, open Accounts, then Panel access, then Phones, and scan the code it shows. The phone then talks only to that server, over its own certificate.'),
    (Icons.verified_user_rounded, 'Safe by design', 'Risky actions ask you to confirm, and can ask for your fingerprint or PIN too. Each server decides what your account may do, and keeps a record of it.'),
  ];

  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  void _next() {
    if (at >= slides.length - 1) {
      widget.onDone();
    } else {
      pages.nextPage(duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Align(alignment: Alignment.centerRight, child: TextButton(onPressed: widget.onDone, child: const Text('Skip'))),
          Expanded(
            child: PageView(
              controller: pages,
              onPageChanged: (v) => setState(() => at = v),
              children: [
                for (final (icon, title, text) in slides)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      IconBadge(icon, c.brand, size: 84),
                      const SizedBox(height: 28),
                      Text(title, textAlign: TextAlign.center, style: TextStyle(color: c.ink, fontSize: 24, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 12),
                      Text(text, textAlign: TextAlign.center, style: TextStyle(color: c.muted, fontSize: 15, height: 1.4)),
                    ]),
                  ),
              ],
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var k = 0; k < slides.length; k++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 4),
                width: k == at ? 20 : 8,
                height: 8,
                decoration: BoxDecoration(color: k == at ? c.brand : c.border, borderRadius: BorderRadius.circular(4)),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
            child: SizedBox(width: double.infinity, child: FilledButton(onPressed: _next, child: Text(at >= slides.length - 1 ? 'Get started' : 'Next'))),
          ),
        ]),
      ),
    );
  }
}

/// More, Tips and setup list: the switch, and show everything again.
class TipsPage extends StatefulWidget {
  const TipsPage({super.key});
  @override
  State<TipsPage> createState() => _TipsPageState();
}

class _TipsPageState extends State<TipsPage> {
  String? done;

  @override
  Widget build(BuildContext context) {
    final t = Tips.instance;
    final c = context.c;
    return Scaffold(
      appBar: plainBar(),
      body: ListenableBuilder(
        listenable: t,
        builder: (context, _) => ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
          const PageHeading('Tips and setup list'),
          Panel(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: SwitchListTile(
              value: t.on,
              onChanged: (v) => t.setOn(v),
              title: Text('Show tips', style: TextStyle(color: c.ink, fontWeight: FontWeight.w600)),
              subtitle: Text('A short tip the first time you open a screen, and the "Set up this server" list on the home screen.',
                  style: TextStyle(color: c.muted, fontSize: 12.5)),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              await t.reset();
              if (mounted) setState(() => done = 'Every tip will show again, and the setup list is back.');
            },
            icon: const Icon(Icons.replay_rounded),
            label: const Text('Show all tips again'),
          ),
          if (done != null) Padding(padding: const EdgeInsets.only(top: 12), child: Notice(done!, color: c.ok)),
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text('Kept on this phone. The web panel has its own tours, turned on or off in its Session menu.', style: TextStyle(color: c.muted, fontSize: 12.5)),
          ),
        ]),
      ),
    );
  }
}
