import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/models.dart';
import 'package:adminpanel_mobile/ui.dart';
import 'package:adminpanel_mobile/vpn.dart';
import 'package:adminpanel_mobile/vpn_page.dart';

/// An answer produced by the panel's own 6.39.0 route code (test/fixtures/README.md).
Object? body(String name) => (jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map)['body'];
Map<String, dynamic> env(Map<String, dynamic> data) => {'ok': true, 'data': data};
VpnStatus fixture(String name) => VpnStatus.tryParse(body(name))!;

/// Shows the cards on a screen of the given width (a real window size, so the layout really is that narrow) and text scale.
Future<void> showCards(WidgetTester t, VpnStatus d, {double width = 360, double scale = 1.0, void Function(String)? onCopy, Brightness b = Brightness.light, String tool = 'apt'}) async {
  t.view.physicalSize = Size(width, 1600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(b == Brightness.light ? AppColors.light : AppColors.dark, b),
    builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
    home: Scaffold(body: ListView(padding: const EdgeInsets.all(16), children: [VpnView(data: d, onCopy: onCopy, tool: tool)])),
  ));
  await t.pump();
}

void main() {
  group('parsing', () {
    test('a hub from a real panel', () {
      final v = fixture('vpn_hub_639');
      expect(v.state, 'hub');
      expect(v.isOn, isTrue);
      expect(v.up, isTrue);
      expect(v.address, '10.77.0.1');
      expect(v.subnet, '10.77.0.0/24');
      expect(v.port, 51819);
      expect(v.panelUrl, 'https://10.77.0.1:8443/');
      expect(v.viaVpn, isTrue);
      expect(v.devices.map((p) => p.name).toList(), ["Kofi's phone", 'My-Laptop', 'device']);
      expect(v.devices[0].thisPhone, isTrue);
      expect(v.devices[0].status, 'connected');
      expect(v.devices[1].status, 'last seen ${formatAge(4000)}');
      expect(v.devices[2].seenAgo, isNull);
      expect(v.devices[2].status, 'never connected');
      expect(v.devices.every((p) => p.panelUrl == null), isTrue);
      expect(v.servers.single.panelUrl, 'https://10.77.0.129:8443/');
      expect(v.devicesOnline, 1);
      expect(v.serversOnline, 1);
      expect(v.maxDevices, 120);
      expect(v.problems, isEmpty);
      expect(v.hub, isNull);
      expect(v.summary, '1 of 3 devices connected, 1 of 1 servers');
      expect(v.panelAccess!.vpnOnly, isTrue); // 6.44.0
      expect(v.panelAccess!.port, 8443);
      expect(v.panelAccess!.title, 'Only through the VPN');
    });
    test('panel access: open, unknown, waiting, and older panels', () {
      final o = fixture('vpn_open_644').panelAccess!;
      expect(o.vpnOnly, isFalse);
      expect(o.title, 'Open to everyone');
      expect(o.detail, contains('port 8443'));
      expect(fixture('vpn_member_639').panelAccess!.vpnOnly, isNull);
      expect(fixture('vpn_member_639').panelAccess!.title, 'Not known');
      expect(fixture('vpn_off_639').panelAccess, isNull);
      expect(VpnStatus.tryParse(env({'state': 'hub'}))!.panelAccess, isNull); // a 6.39 to 6.43 panel sends none
      final w = VpnPanelAccess.tryParse({'vpn_only': true, 'pending': true, 'port': 99999})!;
      expect(w.title, 'A change is waiting');
      expect(w.port, isNull);
      expect(VpnPanelAccess.tryParse('x'), isNull);
    });
    test('a joined server, an off VPN and the warnings', () {
      final m = fixture('vpn_member_639');
      expect(m.state, 'member');
      expect(m.hub!.endpoint, '16.192.106.140:51819');
      expect(m.hub!.online, isTrue);
      expect(m.hub!.seenAgo, 40);
      expect(m.devices, isEmpty);
      expect(m.port, isNull);
      expect(m.summary, 'Joined, connected');
      final off = fixture('vpn_off_639');
      expect(off.state, 'off');
      expect(off.isOn, isFalse);
      expect(off.address, isNull);
      expect(off.panelUrl, isNull);
      expect(off.summary, 'Off');
      final p = fixture('vpn_problems_639');
      expect(p.problems.map((x) => x.id).toList(),
          ['pending', 'tunnel_down', 'udp_closed', 'rules_missing', 'forwarding_off', 'relay_rule_missing', 'signin_blocks']);
      expect(p.problems.every((x) => x.text.isNotEmpty && x.where.isNotEmpty), isTrue);
      expect(p.up, isFalse);
      expect(p.summary, 'Set up, tunnel not running');
    });
    test('an odd answer is tolerated, not invented', () {
      expect(VpnStatus.tryParse('nonsense'), isNull);
      expect(VpnStatus.tryParse(env({})), isNull); // no state
      expect(VpnStatus.tryParse(env({'state': 'exploded'})), isNull); // a state this app does not know
      expect(VpnStatus.tryParse({'ok': false, 'error': {'code': 'forbidden'}}), isNull);
      final v = VpnStatus.tryParse(env({
        'state': 'hub', 'up': 'yes', 'port': 99999, 'address': 5, 'kernel': 'maybe',
        'devices': [
          {'name': '', 'online': 'yes', 'seen_ago': -4, 'rx': 'lots'}, // wrong types
          'junk', // dropped
          {'name': 'ok', 'online': true, 'seen_ago': 3.5, 'this_phone': true},
        ],
        'servers': 'none', 'problems': [{'id': 'x'}, {'id': 'y', 'text': 'Fix y'}], 'counts': 'many', 'where': '',
      }))!;
      expect(v.up, isFalse);
      expect(v.port, isNull);
      expect(v.address, isNull);
      expect(v.kernel, isNull);
      expect(v.devices.length, 2);
      expect(v.devices.first.name, 'device'); // an empty name gets a word
      expect(v.devices.first.online, isFalse);
      expect(v.devices.first.seenAgo, isNull);
      expect(v.devices.first.rx, 0);
      expect(v.devices.last.seenAgo, 3);
      expect(v.servers, isEmpty);
      expect(v.problems.single.id, 'y'); // a problem without words is dropped
      expect(v.maxDevices, 0);
      expect(v.where, 'Networking, Configuration, VPN');
    });
    test('a misbehaving server cannot make the list endless', () {
      final v = VpnStatus.tryParse(env({'state': 'hub', 'devices': [for (var i = 0; i < 400; i++) {'name': 'd$i'}]}))!;
      expect(v.devices.length, vpnMaxList);
    });
    test('the feature flag in the capabilities', () {
      final c = Capabilities.tryParse({'ok': true, 'data': {'api_version': 1, 'capabilities': {'view': true}, 'features': {'vpn': true}}})!;
      expect(c.feature('vpn'), isTrue);
      final old = Capabilities.tryParse({'ok': true, 'data': {'api_version': 1, 'capabilities': {'view': true}, 'features': {}}})!;
      expect(old.feature('vpn'), isFalse);
    });
  });

  group('the cards', () {
    testWidgets('a hub shows its devices, servers and addresses', (t) async {
      await showCards(t, fixture('vpn_hub_639'));
      expect(find.text('The VPN is on'), findsOneWidget);
      expect(find.text('1 of 3 devices connected, 1 of 1 servers'), findsOneWidget);
      expect(find.text('You are on the VPN'), findsOneWidget);
      expect(find.text('Devices (3 of 120)'), findsOneWidget);
      expect(find.text('Servers (1)'), findsOneWidget);
      expect(find.text("Kofi's phone"), findsOneWidget);
      expect(find.text('This phone'), findsOneWidget);
      expect(find.textContaining('10.77.0.4 · last seen'), findsOneWidget);
      expect(find.textContaining('10.77.0.5 · never connected'), findsOneWidget);
      expect(find.byType(SelectableText), findsNWidgets(2)); // this panel, and the joined server's panel
      expect(find.text('Changes are made on the web panel'), findsOneWidget);
      expect(find.textContaining('things to fix'), findsNothing);
      expect(t.takeException(), isNull);
    });
    testWidgets('the copy button hands over the address', (t) async {
      final copied = <String>[];
      await showCards(t, fixture('vpn_hub_639'), onCopy: copied.add);
      await t.tap(find.byTooltip('Copy').first);
      expect(copied, ['https://10.77.0.1:8443/']);
    });
    testWidgets('every warning is shown with where to fix it', (t) async {
      await showCards(t, fixture('vpn_problems_639'));
      expect(find.text('The VPN is set up but not running'), findsOneWidget);
      expect(find.text('7 things to fix'), findsOneWidget);
      expect(find.textContaining('On the web panel: Networking, Configuration, VPN.'), findsNWidgets(7));
      expect(find.textContaining('UDP port 51819'), findsWidgets);
      expect(t.takeException(), isNull);
    });
    testWidgets('panel access is shown, open or closed', (t) async {
      await showCards(t, fixture('vpn_hub_639'));
      expect(find.text('Panel access'), findsOneWidget);
      expect(find.text('Only through the VPN'), findsOneWidget);
      await showCards(t, fixture('vpn_open_644'));
      expect(find.text('Open to everyone'), findsOneWidget);
      expect(find.textContaining('Allow only the VPN'), findsOneWidget);
      await showCards(t, fixture('vpn_off_639'));
      expect(find.text('Panel access'), findsNothing);
      expect(t.takeException(), isNull);
    });
    testWidgets('a joined server shows its link and no device lists', (t) async {
      await showCards(t, fixture('vpn_member_639'));
      expect(find.text('Joined a VPN'), findsOneWidget);
      expect(find.textContaining('run by the server at 16.192.106.140:51819'), findsOneWidget);
      expect(find.textContaining('Link: connected.'), findsOneWidget);
      expect(find.textContaining('Devices ('), findsNothing);
      expect(t.takeException(), isNull);
    });
    testWidgets('an off VPN says how to turn it on, and nothing else', (t) async {
      await showCards(t, fixture('vpn_off_639'), b: Brightness.dark);
      expect(find.text('The VPN is off'), findsOneWidget);
      expect(find.textContaining('Turn it on in the web panel'), findsOneWidget);
      expect(find.byType(SelectableText), findsNothing);
      expect(find.byTooltip('Copy'), findsNothing);
      expect(t.takeException(), isNull);
    });
    testWidgets('no WireGuard on the server', (t) async {
      await showCards(t, const VpnStatus(state: 'unavailable', kernel: false, where: 'Networking, Configuration, VPN'));
      expect(find.text('WireGuard is not installed'), findsOneWidget);
      expect(find.textContaining('wireguard-tools'), findsOneWidget);
      expect(find.textContaining('kernel may not support'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
    testWidgets('no WireGuard on a Fedora server: the dnf command (app 0.56.0)', (t) async {
      await showCards(t, const VpnStatus(state: 'unavailable', kernel: true, where: 'Networking, Configuration, VPN'), tool: 'dnf');
      expect(find.textContaining('sudo dnf install -y wireguard-tools'), findsOneWidget);
      expect(find.textContaining('sudo apt'), findsNothing);
      expect(t.takeException(), isNull);
    });
    testWidgets('a hub with nothing added yet', (t) async {
      await showCards(t, const VpnStatus(state: 'hub', up: true, address: '10.77.0.1', subnet: '10.77.0.0/24', port: 51819, where: 'Networking, Configuration, VPN'));
      expect(find.textContaining('No devices yet'), findsOneWidget);
      expect(find.textContaining('No other servers have joined'), findsOneWidget);
      expect(find.text('0 of 0 devices connected'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
    for (final w in [320.0, 360.0, 800.0]) {
      for (final s in [1.0, 1.4]) {
        testWidgets('fit a ${w.toInt()} dp wide screen at ${s}x text without overflow', (t) async {
          final long = VpnStatus.tryParse(env({
            'state': 'hub', 'up': true, 'address': '10.77.0.1', 'subnet': '10.77.0.0/24', 'port': 51819, 'panel_url': 'https://10.77.0.1:8443/',
            'devices': [{'name': 'A very long device name that goes on and on and on', 'address': '10.77.0.2', 'online': true, 'this_phone': true, 'rx': 123456789, 'tx': 987654321}],
            'servers': [{'name': 'srv', 'address': '10.77.0.129', 'online': false, 'seen_ago': 90000, 'panel_url': 'https://10.77.0.129:8443/'}],
          }))!;
          await showCards(t, long, width: w, scale: s);
          expect(t.takeException(), isNull);
          await showCards(t, fixture('vpn_problems_639'), width: w, scale: s);
          expect(t.takeException(), isNull);
          await showCards(t, fixture('vpn_open_644'), width: w, scale: s);
          expect(t.takeException(), isNull);
        });
      }
    }
  });
}
