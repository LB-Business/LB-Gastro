#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [ ! -d android ]; then
  stage="$(mktemp -d)"
  trap 'rm -rf "$stage"' EXIT
  flutter create --platforms=android --org com.lbcodeworks --project-name lb_gastro_admin --no-pub "$stage/lb_gastro_admin"
  cp -r "$stage/lb_gastro_admin/android" .
  cp "$stage/lb_gastro_admin/.metadata" .
fi
python3 - <<'PY'
from pathlib import Path
import shutil,re
shutil.copytree("branding/android/res","android/app/src/main/res",dirs_exist_ok=True)
p=Path('android/app/src/main/AndroidManifest.xml')
s=p.read_text()
if 'android.permission.INTERNET' not in s:
    s=s.replace('<application','<uses-permission android:name="android.permission.INTERNET" />\n    <application',1)
s=re.sub(r'android:label="[^"]*"','android:label="LB Gastro"',s,count=1)
for attribute, value in [('icon','@mipmap/ic_launcher'),('roundIcon','@mipmap/ic_launcher_round')]:
    pattern=f'android:{attribute}="[^"]*"'
    if re.search(pattern,s):
        s=re.sub(pattern,f'android:{attribute}="{value}"',s)
    else:
        s=s.replace('<application',f'<application android:{attribute}="{value}"',1)
if 'android.permission.USE_BIOMETRIC' not in s:
    s=s.replace('<application','<uses-permission android:name="android.permission.USE_BIOMETRIC" />\n    <application',1)
if 'android:allowBackup=' in s:
    s=re.sub(r'android:allowBackup="[^"]*"','android:allowBackup="false"',s)
else:
    s=s.replace('<application','<application android:allowBackup="false"',1)
s=s.replace('io.flutter.embedding.android.FlutterActivity','io.flutter.embedding.android.FlutterFragmentActivity')
p.write_text(s)
for activity in Path('android/app/src/main').rglob('MainActivity.*'):
    if activity.suffix in ('.kt','.java'):
        activity.write_text(re.sub(r'\bFlutterActivity\b','FlutterFragmentActivity',activity.read_text()))
for styles in Path('android/app/src/main/res').rglob('styles.xml'):
    styles.write_text(re.sub(r'(name="(?:LaunchTheme|NormalTheme)"\s+parent=")[^"]*"',r'\g<1>Theme.AppCompat.DayNight.NoActionBar"',styles.read_text()))
PY
flutter pub get
