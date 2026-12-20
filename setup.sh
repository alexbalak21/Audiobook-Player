#!/usr/bin/env bash
# Usage: bash setup.sh   (run from the folder containing main.dart; needs Flutter SDK)
set -e
HERE="$(pwd)"
flutter create --org com.example --platforms android audiobook_test_app
cp main.dart audiobook_test_app/lib/main.dart
cd audiobook_test_app
flutter pub add just_audio just_audio_background file_picker shared_preferences path collection
python3 - <<'PY'
import re
f = "android/app/src/main/AndroidManifest.xml"
s = open(f).read()
perms = '''<uses-permission android:name="android.permission.WAKE_LOCK"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK"/>
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    '''
s = s.replace("<application", perms + "<application", 1)
s = s.replace('android:name=".MainActivity"', 'android:name="com.ryanheise.audioservice.AudioServiceActivity"', 1)
svc = '''<service android:name="com.ryanheise.audioservice.AudioService"
            android:foregroundServiceType="mediaPlayback"
            android:exported="true" tools:ignore="Instantiatable">
            <intent-filter><action android:name="android.media.browse.MediaBrowserService"/></intent-filter>
        </service>
        <receiver android:name="com.ryanheise.audioservice.MediaButtonReceiver"
            android:exported="true" tools:ignore="Instantiatable">
            <intent-filter><action android:name="android.intent.action.MEDIA_BUTTON"/></intent-filter>
        </receiver>
    </application>'''
s = s.replace("</application>", svc, 1)
if "xmlns:tools" not in s:
    s = s.replace("<manifest ", '<manifest xmlns:tools="http://schemas.android.com/tools" ', 1)
open(f, "w").write(s)
PY
echo "Done. Connect a phone and run: cd audiobook_test_app && flutter run"
