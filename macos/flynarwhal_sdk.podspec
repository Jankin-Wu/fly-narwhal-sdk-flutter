Pod::Spec.new do |s|
  s.name             = 'flynarwhal_sdk'
  s.version          = '0.1.0'
  s.summary          = 'FlyNarwhal client SDK native white-box packaging.'
  s.description      = 'Bundles the FlyNarwhal white-box library for the macOS build.'
  s.homepage         = 'https://github.com/Jankin-Wu/fly-narwhal-sdk-flutter'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Jankin-Wu' => 'noreply@example.com' }
  s.source           = { :path => '.' }

  unless system('/bin/bash', File.join(__dir__, 'prepare_whitebox.sh'))
    raise 'Failed to prepare the FlyNarwhal white-box framework.'
  end

  s.source_files = 'Classes/**/*'
  s.dependency 'FlutterMacOS'

  s.vendored_frameworks = 'Frameworks/fnwb.framework'
  s.preserve_paths = 'Frameworks/**/*'

  # Flutter macOS apps are universal by default, but thin builds (for example
  # ARCHS=arm64) should only carry the matching white-box slice.
  s.script_phase = {
    :name => 'Prepare FlyNarwhal white-box',
    :script => <<-'SCRIPT',
      set -e
      if [ -z "${FLY_SDK_WB_ARCH:-}" ]; then
        case "${ARCHS:-}" in
          *arm64*x86_64*|*x86_64*arm64*) FLY_SDK_WB_ARCH="" ;;
          *arm64*) FLY_SDK_WB_ARCH="arm64" ;;
          *x86_64*) FLY_SDK_WB_ARCH="x64" ;;
          *) FLY_SDK_WB_ARCH="" ;;
        esac
      fi
      export FLY_SDK_WB_ARCH
      /bin/bash "${PODS_TARGET_SRCROOT:-$SRCROOT}/prepare_whitebox.sh"
    SCRIPT
    :execution_position => :after_compile,
    :always_out_of_date => '1'
  }

  s.platform = :osx, '10.14'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
  s.user_target_xcconfig = {
    'LD_RUNPATH_SEARCH_PATHS' =>
      '$(inherited) @executable_path/../Frameworks/fnwb.framework/Versions/A',
  }
  s.swift_version = '5.0'
end
