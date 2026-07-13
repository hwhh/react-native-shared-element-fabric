require 'json'

Pod::Spec.new do |s|

  # NPM package specification
  package = JSON.parse(File.read(File.join(File.dirname(__FILE__), "package.json")))

  s.name         = "RNSharedElement"
  s.version      = package['version']
  s.summary      = package['description']
  s.description  = package['description']
  s.license      = package['license']

  s.authors      = package['author']
  s.homepage     = package['homepage']
  s.platforms    = { :ios => "16.4" }

  s.source       = { :git => "https://github.com/hwhh/react-native-shared-element-fabric.git", :tag => "v#{s.version}" }
  # Include .mm for the Fabric component view + TurboModule (new arch).
  s.source_files = "ios/**/*.{h,m,mm}"
  s.requires_arc = true

  # C++20 is required by the React renderer headers pulled in on new arch.
  s.pod_target_xcconfig = {
    "CLANG_CXX_LANGUAGE_STANDARD" => "c++20"
  }

  # React Native 0.86's helper wires React-RCTFabric, ReactCommon, codegen,
  # folly, and the New-Architecture compiler definitions. Paper and older
  # React Native releases are deliberately outside this package boundary.
  install_modules_dependencies(s)
end
