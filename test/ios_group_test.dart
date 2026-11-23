import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:adminpanel_mobile/ios_group.dart';

// A provisioning profile is a signed blob with a readable XML property list in the middle.
List<int> profile(List<String> groups) {
  final xml = '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict>\n<key>Name</key><string>iOS Team Provisioning Profile</string>\n'
      '<key>Entitlements</key><dict>\n<key>application-identifier</key><string>ABCDE12345.gh.adminpanel.adminpanelMobile</string>\n'
      '${groups.isEmpty ? '' : '<key>com.apple.security.application-groups</key>\n<array>\n${groups.map((g) => '<string>$g</string>').join('\n')}\n</array>\n'}'
      '</dict></dict></plist>';
  return [0x30, 0x82, 0xff, 0x00, 0x80, ...latin1.encode(xml), 0x00, 0xfe, 0x81];
}

void main() {
  test('groups are read out of the signed blob', () {
    expect(groupsFromProfile(profile(['group.gh.adminpanel.adminpanelMobile.ABCDE12345'])), ['group.gh.adminpanel.adminpanelMobile.ABCDE12345']);
    expect(groupsFromProfile(profile(['group.a', 'group.b'])), ['group.a', 'group.b']);
  });
  test('no groups, or no readable profile, means an empty list', () {
    expect(groupsFromProfile(profile([])), isEmpty);
    expect(groupsFromProfile(<int>[1, 2, 3]), isEmpty);
    expect(groupsFromProfile(<int>[]), isEmpty);
  });
  test('the group both sides use', () {
    const d = 'group.gh.adminpanel.adminpanelMobile';
    expect(pickGroup([d], d), d);
    expect(pickGroup(['group.other', d], d), d);
    expect(pickGroup(['group.x', 'group.gh.adminpanel.adminpanelMobile.ABCDE'], d), 'group.gh.adminpanel.adminpanelMobile.ABCDE');
    expect(pickGroup(['group.first', 'group.second'], d), 'group.first');
    expect(pickGroup([], d), d);
  });
}
