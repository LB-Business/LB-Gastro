#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [ "$(uname)" != Darwin ]; then echo "Requiere macOS y Xcode"; exit 1; fi
if [ ! -d ios ]; then
  stage="$(mktemp -d)"
  trap 'rm -rf "$stage"' EXIT
  flutter create --platforms=ios --org com.lbcodeworks --project-name lb_gastro_admin --no-pub "$stage/lb_gastro_admin"
  cp -r "$stage/lb_gastro_admin/ios" .
  if [ ! -f .metadata ]; then cp "$stage/lb_gastro_admin/.metadata" .; fi
fi
mkdir -p ios/Runner/Assets.xcassets/AppIcon.appiconset
cp -f branding/ios/AppIcon.appiconset/* ios/Runner/Assets.xcassets/AppIcon.appiconset/
/usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName LB Gastro" ios/Runner/Info.plist || /usr/libexec/PlistBuddy -c "Add :CFBundleDisplayName string LB Gastro" ios/Runner/Info.plist
/usr/libexec/PlistBuddy -c "Set :NSFaceIDUsageDescription Usamos Face ID para desbloquear tu cuenta de LB Gastro." ios/Runner/Info.plist || /usr/libexec/PlistBuddy -c "Add :NSFaceIDUsageDescription string Usamos Face ID para desbloquear tu cuenta de LB Gastro." ios/Runner/Info.plist
flutter pub get
echo 'Abrí ios/Runner.xcworkspace en Xcode, definí Signing & Capabilities.'
