#!/bin/zsh
set -euo pipefail

if (( $# != 4 )); then
    print -u2 "Usage: zsh build-bundle.zsh APP SDK_SOURCE_OR_MODULE_DIR SOURCE_DIR OUT_DIR"
    exit 64
fi

app=${1:A}
sdk=${2:A}
source=${3:A}
out=${4:A}
target=arm64-apple-macos14.0
framework_dir="$app/Contents/Frameworks"
framework="$framework_dir/TypeWhisperPluginSDK.framework/TypeWhisperPluginSDK"
test -f "$framework"
test -f "$source/Info.plist"
test -f "$source/manifest.json"
identifier=$(/usr/bin/plutil -extract CFBundleIdentifier raw "$source/Info.plist")
executable=$(/usr/bin/plutil -extract CFBundleExecutable raw "$source/Info.plist")
if [[ ! "$identifier" =~ '^[a-zA-Z0-9][a-zA-Z0-9.-]+$' || ! "$executable" =~ '^[a-zA-Z][a-zA-Z0-9_]+$' ]]; then
    print -u2 "Invalid bundle identity"
    exit 65
fi

mkdir -p "$out"
bundle="$out/$executable.bundle"
test ! -e "$bundle"
build=$(mktemp -d "$out/.typewhisper-build.XXXXXXXX")
trap 'rm -rf "$build"' EXIT

if [[ -f "$sdk/TypeWhisperPluginSDK.swiftmodule" ]]; then
    module_dir="$sdk"
else
    sdk_sources=("$sdk"/**/*.swift(N))
    if (( ${#sdk_sources} == 0 )); then
        print -u2 "Provide the contents of TypeWhisperPluginSDK/Sources/TypeWhisperPluginSDK"
        exit 66
    fi
    module_dir="$build"
    # 与直装包内随应用构建的 Swift SDK 保持相同的 ABI。
    xcrun swiftc -target "$target" -module-cache-path "$build/ModuleCache" -parse-as-library -emit-module \
        -module-name TypeWhisperPluginSDK -emit-module-path "$build/TypeWhisperPluginSDK.swiftmodule" \
        "${sdk_sources[@]}"
fi

plugin_sources=("$source"/*.swift(N))
test "${#plugin_sources}" -gt 0
staged="$build/$executable.bundle"
mkdir -p "$staged/Contents/MacOS" "$staged/Contents/Resources"
cp -X "$source/Info.plist" "$staged/Contents/Info.plist"
cp -X "$source/manifest.json" "$staged/Contents/Resources/manifest.json"
xcrun swiftc -target "$target" -module-cache-path "$build/ModuleCache" -parse-as-library -emit-library -module-name "$executable" \
    -I "$module_dir" -F "$framework_dir" -framework TypeWhisperPluginSDK \
    -module-link-name "$executable" -Xlinker -install_name -Xlinker "@rpath/$executable" \
    -o "$staged/Contents/MacOS/$executable" "${plugin_sources[@]}"
/usr/bin/xattr -cr "$staged"
/usr/bin/xattr -d com.apple.FinderInfo "$staged" 2>/dev/null || true
/usr/bin/xattr -d 'com.apple.fileprovider.fpfs#P' "$staged" 2>/dev/null || true
/usr/bin/codesign --force --sign - --identifier "$identifier" "$staged"
/usr/bin/codesign --verify --deep --strict "$staged"
mv -n "$staged" "$bundle"
test ! -e "$staged"
print -r -- "$bundle"
