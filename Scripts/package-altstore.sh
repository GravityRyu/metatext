#!/bin/sh
# Build from the repository root with Xcode selected:
#   xcodebuild -project Metatext.xcodeproj -scheme Metatext -configuration Release \
#     -destination 'generic/platform=iOS' -derivedDataPath build-altstore \
#     CODE_SIGNING_ALLOWED=NO CURRENT_PROJECT_VERSION=3 build
# Package the unsigned app for AltStore:
#   Scripts/package-altstore.sh build-altstore/Build/Products/Release-iphoneos/Metatext.app Metatext.ipa

set -eu

fail() {
    printf '%s\n' "$*" >&2
    exit 1
}

[ "$#" -eq 2 ] || fail "Usage: $0 path/to/Metatext.app path/to/Metatext.ipa"
case "$1" in
    /*) app_arg=$1 ;;
    *) app_arg=$PWD/$1 ;;
esac
case "$2" in
    /*) output_arg=$2 ;;
    *) output_arg=$PWD/$2 ;;
esac

app=$(cd "$app_arg" && pwd -P) || fail "Cannot open app bundle: $app_arg"
[ "${app##*/}" = Metatext.app ] || fail "Expected a Metatext.app bundle."
output_dir=$(cd "$(dirname "$output_arg")" && pwd -P) || fail "The output directory must exist."
output=$output_dir/${output_arg##*/}
case "$output" in
    "$app"/*) fail "The IPA destination must be outside the source app." ;;
    *.ipa) ;;
    *) fail "The output filename must end in .ipa." ;;
esac
[ ! -e "$output" ] && [ ! -L "$output" ] || fail "The destination already exists: $output"

info=$app/Info.plist
[ -f "$info" ] && [ ! -L "$info" ] || fail "The app must contain a regular Info.plist."
bundle_id=$(/usr/bin/plutil -extract CFBundleIdentifier raw -expect string "$info")
[ "$bundle_id" = com.metabolist.metatext ] || fail "Unexpected bundle identifier: $bundle_id"
executable=$(/usr/bin/plutil -extract CFBundleExecutable raw -expect string "$info")
case "$executable" in
    ''|.|..|*/*) fail "Invalid CFBundleExecutable." ;;
esac
binary=$app/$executable
[ -f "$binary" ] && [ ! -L "$binary" ] && [ -x "$binary" ] || fail "App executable is missing or invalid."
[ "$(/usr/bin/lipo -archs "$binary")" = arm64 ] || fail "Expected an arm64 executable."
header=$(/usr/bin/otool -hv "$binary")
printf '%s\n' "$header" | /usr/bin/awk '$5 == "EXECUTE" { found = 1 } END { exit !found }' ||
    fail "Expected a Mach-O executable."
build_info=$(/usr/bin/xcrun vtool -show-build "$binary")
printf '%s\n' "$build_info" | /usr/bin/awk '$1 == "platform" && $2 == "IOS" { found = 1 } END { exit !found }' ||
    fail "Expected an iPhoneOS executable."
build_version=$(/usr/bin/plutil -extract CFBundleVersion raw -expect string "$info") ||
    fail "The source app must define CFBundleVersion."
[ -n "$build_version" ] || fail "The source app has an empty CFBundleVersion."

signing_files=$(/usr/bin/find "$app" \( -name _CodeSignature -o -name CodeResources -o \
    -name '*.mobileprovision' -o -name '*.provisionprofile' -o -name '*.entitlements' \) -print)
[ -z "$signing_files" ] || fail "The source app contains signing files or profiles. Build it unsigned."

# Inspect embedded Mach-O files as well as the main executable.
signed_files=$(/usr/bin/find "$app" -type f \( -perm +111 -o -name '*.dylib' \) -exec /bin/sh -c '
    for candidate do
        if /usr/bin/codesign -d "$candidate" >/dev/null 2>&1; then
            printf "%s\n" "$candidate"
        fi
    done
' sh {} +)
[ -z "$signed_files" ] || fail "The source app contains signed code. Build it unsigned."

stage=$(/usr/bin/mktemp -d "$output_dir/.metatext-package.XXXXXXXX")
trap '/usr/bin/find "$stage" -depth -delete' EXIT
trap 'exit 1' HUP INT TERM

staged_app=$stage/Payload/Metatext.app
/usr/bin/ditto --norsrc --noextattr --noqtn --noacl "$app" "$staged_app"
if [ -L "$staged_app/PlugIns" ]; then
    fail "Unexpected symlink at PlugIns."
fi
if [ -d "$staged_app/PlugIns" ]; then
    /usr/bin/find "$staged_app/PlugIns" -depth -delete
fi
/usr/bin/plutil -replace MetatextStandalone -bool true "$staged_app/Info.plist"

archive=$stage/Metatext.ipa
/usr/bin/ditto -c -k --keepParent --norsrc --noextattr --noqtn --noacl "$stage/Payload" "$archive"
/usr/bin/unzip -tq "$archive"
/usr/bin/unzip -Z1 "$archive" > "$stage/entries.txt"
if /usr/bin/grep -Eq '(^__MACOSX/|/PlugIns(/|$)|\.appex(/|$)|/_CodeSignature(/|$)|\.(mobileprovision|provisionprofile|entitlements)$)' "$stage/entries.txt"; then
    fail "The archive contains an extension, signing material, or macOS metadata."
fi

/usr/bin/unzip -p "$archive" Payload/Metatext.app/Info.plist > "$stage/Info.plist"
[ "$(/usr/bin/plutil -extract MetatextStandalone raw -expect bool "$stage/Info.plist")" = true ] ||
    fail "The standalone flag is missing from the IPA."
[ "$(/usr/bin/plutil -extract CFBundleIdentifier raw "$stage/Info.plist")" = "$bundle_id" ] ||
    fail "The bundle identifier changed."
[ "$(/usr/bin/plutil -extract CFBundleVersion raw -expect string "$stage/Info.plist")" = "$build_version" ] ||
    fail "The bundle build version changed."
/usr/bin/unzip -p "$archive" "Payload/Metatext.app/$executable" > "$stage/executable"
/usr/bin/cmp -s "$binary" "$stage/executable" || fail "The IPA executable differs from the source."

# A same-filesystem link publishes the finished archive without replacing a file.
if [ -d "$output" ] || ! /bin/ln -h "$archive" "$output"; then
    fail "Could not create the IPA at $output."
fi
printf 'Created %s\n' "$output"
