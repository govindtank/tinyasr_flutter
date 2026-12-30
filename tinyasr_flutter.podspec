Pod::Spec.new do |s|
  s.name             = 'tinyasr_flutter'
  s.version          = '0.1.0'
  s.summary          = 'Offline on-device speech-to-text for Flutter using Telegram TinyASR.'
  s.description      = <<-DESC
  TinyASR Flutter plugin: offline speech recognition in 75+ languages.
  No API key, no network, no per-minute fees. Apache 2.0.
                        DESC
  s.homepage         = 'https://github.com/govindtank/tinyasr_flutter'
  s.license          = { :type => 'Apache 2.0', :file => '../LICENSE' }
  s.author           = { 'Govind Tank' => 'govindtank600@gmail.com' }
  s.source           = { :git => 'https://github.com/govindtank/tinyasr_flutter.git', :tag => s.version.to_s }
  s.ios.deployment_target = '12.0'
  s.macos.deployment_target = '10.14'

  s.source_files = 'ios/Classes/**/*'
  s.vendored_libraries = 'native-libs/ios/libtinyasr_flutter_native.a'
  s.library = 'c++'
  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386',
  }
  s.user_target_xcconfig = { 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
end
