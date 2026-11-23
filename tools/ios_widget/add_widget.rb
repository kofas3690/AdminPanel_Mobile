#!/usr/bin/env ruby
# Adds the home-screen widget (a WidgetKit extension) to the Flutter-generated ios/ project, and the App Group that
# lets the app and the widget share numbers. Run from the project folder, on a Mac, by tools/ios_setup.sh.
# Safe to run again. If anything goes wrong nothing is saved, and the app builds without widgets.
require 'xcodeproj'
require 'fileutils'

NAME = 'AdminPanelWidget'
ROOT = File.expand_path('../..', __dir__)
IOS = File.join(ROOT, 'ios')
project = Xcodeproj::Project.open(File.join(IOS, 'Runner.xcodeproj'))

if project.targets.any? { |t| t.name == NAME }
  puts 'Widget already added.'
  exit 0
end

runner = project.targets.find { |t| t.name == 'Runner' } or abort('No Runner target found.')
bundle_id = runner.build_configurations.first.build_settings['PRODUCT_BUNDLE_IDENTIFIER'].to_s
abort("Unexpected bundle id #{bundle_id.inspect}; lib/home_widget_sync.dart expects gh.adminpanel.adminpanelMobile.") unless bundle_id == 'gh.adminpanel.adminpanelMobile'
group_id = "group.#{bundle_id}"
pub = File.read(File.join(ROOT, 'pubspec.yaml'))[/^version:\s*([0-9.]+)\+?(\d*)/, 0].to_s
version = pub[/([0-9]+\.[0-9]+\.[0-9]+)/, 1] || '1.0.0'
build = pub[/\+(\d+)/, 1] || '1'

# The files: templates in tools/ios_widget with the group name filled in.
tpl = File.join(ROOT, 'tools', 'ios_widget')
wdir = File.join(IOS, NAME)
FileUtils.mkdir_p(wdir)
fill = ->(from, to) { File.write(to, File.read(from).gsub('__GROUP__', group_id)) }
fill.call(File.join(tpl, 'AdminPanelWidget.swift'), File.join(wdir, "#{NAME}.swift"))
FileUtils.cp(File.join(tpl, 'Info.plist'), File.join(wdir, 'Info.plist'))
fill.call(File.join(tpl, 'entitlements.plist'), File.join(wdir, "#{NAME}.entitlements"))
fill.call(File.join(tpl, 'entitlements.plist'), File.join(IOS, 'Runner', 'Runner.entitlements'))

# The extension target.
widget = project.new_target(:app_extension, NAME, :ios, '15.5')
grp = project.main_group.new_group(NAME, NAME)
swift = grp.new_file("#{NAME}.swift")
grp.new_file('Info.plist')
grp.new_file("#{NAME}.entitlements")
widget.add_file_references([swift])
widget.build_configurations.each do |c|
  s = c.build_settings
  s['PRODUCT_BUNDLE_IDENTIFIER'] = "#{bundle_id}.#{NAME}"
  s['PRODUCT_NAME'] = '$(TARGET_NAME)'
  s['INFOPLIST_FILE'] = "#{NAME}/Info.plist"
  s['CODE_SIGN_ENTITLEMENTS'] = "#{NAME}/#{NAME}.entitlements"
  s['SWIFT_VERSION'] = '5.0'
  s['TARGETED_DEVICE_FAMILY'] = '1,2'
  s['IPHONEOS_DEPLOYMENT_TARGET'] = '15.5'
  s['MARKETING_VERSION'] = version
  s['CURRENT_PROJECT_VERSION'] = build
  s['SKIP_INSTALL'] = 'YES'
  s['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/Frameworks', '@executable_path/../../Frameworks']
end

# The app: shares the group, and carries the widget inside it.
rg = project.main_group['Runner'] or abort('No Runner group found.')
rg.new_file('Runner.entitlements')
runner.build_configurations.each { |c| c.build_settings['CODE_SIGN_ENTITLEMENTS'] = 'Runner/Runner.entitlements' }
runner.add_dependency(widget)
embed = runner.new_copy_files_build_phase('Embed Foundation Extensions')
embed.symbol_dst_subfolder_spec = :plug_ins
bf = embed.add_file_reference(widget.product_reference, true)
bf.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
# Flutter's "Thin Binary" step must come after the embedding, or Xcode reports a build cycle.
thin = runner.build_phases.find { |p| p.respond_to?(:name) && p.name.to_s.include?('Thin Binary') }
if thin
  phases = runner.build_phases
  # Plain Array calls on purpose: the project's own delete/insert would also forget or re-register the phase.
  Array.instance_method(:delete).bind(phases).call(embed)
  Array.instance_method(:insert).bind(phases).call(phases.index(thin), embed)
end

project.save
puts "Widget added (#{group_id})."
