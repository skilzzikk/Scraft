#!/usr/bin/env bash
set -euo pipefail
# Usage: ./build-signed.sh /path/to/cert.p12 "p12-password" /path/to/profile.mobileprovision TEAM_ID
P12="$1"
P12_PASS="$2"
PROFILE="$3"
TEAM_ID="$4"
BUNDLE_ID="app.fig8994.tourmaline9948"
SCHEME="Scraft"
PROJECT="Scraft.xcodeproj"

KEYCHAIN="build.keychain"
KEYCHAIN_PASS="temp-password"
security create-keychain -p "$KEYCHAIN_PASS" "$KEYCHAIN" || true
security default-keychain -s "$KEYCHAIN"
security unlock-keychain -p "$KEYCHAIN_PASS" "$KEYCHAIN"
security import "$P12" -k "$KEYCHAIN" -P "$P12_PASS" -T /usr/bin/codesign -T /usr/bin/security
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$KEYCHAIN_PASS" "$KEYCHAIN"

mkdir -p ~/Library/MobileDevice/"Provisioning Profiles"
PROFILE_NAME=$(security cms -D -i "$PROFILE" | /usr/libexec/PlistBuddy -c 'Print :Name' /dev/stdin)
cp "$PROFILE" ~/Library/MobileDevice/"Provisioning Profiles"/"$PROFILE_NAME".mobileprovision

xcodebuild -project "$PROJECT" -scheme "$SCHEME" -configuration Release \
  -destination 'generic/platform=iOS' -archivePath build/Scraft.xcarchive \
  CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM="$TEAM_ID" \
  PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE_ID" \
  PROVISIONING_PROFILE_SPECIFIER="$PROFILE_NAME" archive

cat > build/ExportOptions.plist <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>development</string>
  <key>signingStyle</key><string>manual</string>
  <key>teamID</key><string>$TEAM_ID</string>
  <key>provisioningProfiles</key><dict><key>$BUNDLE_ID</key><string>$PROFILE_NAME</string></dict>
</dict></plist>
EOF

xcodebuild -exportArchive -archivePath build/Scraft.xcarchive -exportPath build/output -exportOptionsPlist build/ExportOptions.plist
echo "IPA: $(ls build/output/*.ipa)"
