MIN_DEPLOYMENT_TARGET = '11.0'
# Xcode 27 refuses targets below 12.0; builds on Xcode 26 and earlier keep 11.0.
XCODE_27_DEPLOYMENT_TARGET = '12.0'

platform :osx, MIN_DEPLOYMENT_TARGET

source 'https://github.com/MacDownApp/cocoapods-specs.git'  # Patched libraries.
source 'https://cdn.cocoapods.org/'

project 'MacDown 3000.xcodeproj'

inhibit_all_warnings!

target "MacDown" do
  pod 'handlebars-objc', '~> 1.4'
  pod 'hoedown', '~> 3.0.7', :inhibit_warnings => false
  pod 'JJPluralForm', '~> 2.1'
  pod 'LibYAML', '~> 0.1'
  pod 'M13OrderedDictionary', '~> 1.1'
  pod 'MASPreferences', '~> 1.4'
  pod 'Sparkle', '~> 2.9'

  pod 'PAPreferences', '~> 0.5'
end

target "MacDownTests" do
  pod 'PAPreferences', '~> 0.5'
  pod 'hoedown', '~> 3.0.7', :inhibit_warnings => false
end

target "macdown-cmd" do
  pod 'GBCli', '~> 1.1'
end

# Quick Look extension and shared framework for Issue #284
target "MacDownCore" do
  pod 'hoedown', '~> 3.0.7', :inhibit_warnings => false
  pod 'handlebars-objc', '~> 1.4'
end

target "MacDownQuickLook" do
  # Quick Look extension uses MacDownCore framework
  # No direct pods needed - dependencies come through the framework
end

post_install do |installer|
  installer.pods_project.targets.each do |target|
    target.build_configurations.each do |config|
      # Ensure all pods match the project's minimum deployment target
      if config.build_settings['MACOSX_DEPLOYMENT_TARGET'].to_f < MIN_DEPLOYMENT_TARGET.to_f
        config.build_settings['MACOSX_DEPLOYMENT_TARGET'] = MIN_DEPLOYMENT_TARGET
      end
      config.build_settings['MACOSX_DEPLOYMENT_TARGET[sdk=macosx27*]'] = XCODE_27_DEPLOYMENT_TARGET
    end
  end
end
