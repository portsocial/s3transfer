#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
# Run `pod lib lint s3_transfer_flutter.podspec` to validate before publishing.
#
Pod::Spec.new do |s|
  s.name             = 's3_transfer_flutter'
  s.version          = '0.1.0'
  s.summary          = 'Flutter integration for direct S3-compatible transfers with background support.'
  s.description      = <<-DESC
Flutter integration for direct S3-compatible transfers with background support.
                       DESC
  s.homepage         = 'https://github.com/portsocial/s3transfer'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'portsocial' => 'opensource@portsocial.dev' }
  s.source           = { :path => '.' }
  s.source_files = 's3_transfer_flutter/Sources/s3_transfer_flutter/**/*'
  s.dependency 'Flutter'
  s.platform = :ios, '15.0'

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.0'

  # If your plugin requires a privacy manifest, for example if it uses any
  # required reason APIs, update the PrivacyInfo.xcprivacy file to describe your
  # plugin's privacy impact, and then uncomment this line. For more information,
  # see https://developer.apple.com/documentation/bundleresources/privacy_manifest_files
  # s.resource_bundles = {'s3_transfer_flutter_privacy' => ['s3_transfer_flutter/Sources/s3_transfer_flutter/PrivacyInfo.xcprivacy']}
end
