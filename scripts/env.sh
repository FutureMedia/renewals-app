# The macOS 27 SDK implements @State as a macro whose plugin ships only with Xcode.
# With just the Command Line Tools, build against the macOS 26 SDK instead.
if [[ "$(xcode-select -p)" == *CommandLineTools* ]]; then
  sdk=/Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk
  [[ -d "$sdk" ]] && export SDKROOT="$sdk"
  # Swift Testing's macro plugin lives in a folder SwiftPM doesn't search here.
  test_flags=(-Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing)
fi
