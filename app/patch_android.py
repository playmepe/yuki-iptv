"""Adapte le manifeste Android généré par `flutter create`."""
from pathlib import Path

path = Path(__file__).parent / "android/app/src/main/AndroidManifest.xml"
text = path.read_text(encoding="utf8")


def replace(old, new):
    global text
    if old not in text:
        raise SystemExit(f"Introuvable dans le manifeste : {old}")
    text = text.replace(old, new, 1)


if "LEANBACK_LAUNCHER" not in text:
    replace(
        "<application",
        """<uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.WAKE_LOCK"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK"/>
    <uses-feature android:name="android.software.leanback" android:required="false"/>
    <uses-feature android:name="android.hardware.touchscreen" android:required="false"/>
    <application
        android:usesCleartextTraffic="true"
        android:banner="@mipmap/ic_launcher\"""",
    )
    replace('android:label="yuki_player"', 'android:label="Yuki Player"')
    launcher = '<category android:name="android.intent.category.LAUNCHER"/>'
    replace(
        launcher,
        launcher
        + '\n                <category android:name="android.intent.category.LEANBACK_LAUNCHER"/>',
    )
    # Lecture de la musique en arrière-plan (audio_service).
    replace(
        'android:name=".MainActivity"',
        'android:name="com.ryanheise.audioservice.AudioServiceActivity"',
    )
    replace(
        "</application>",
        """    <service
            android:name="com.ryanheise.audioservice.AudioService"
            android:foregroundServiceType="mediaPlayback"
            android:exported="true">
            <intent-filter>
                <action android:name="android.media.browse.MediaBrowserService"/>
            </intent-filter>
        </service>
        <receiver
            android:name="com.ryanheise.audioservice.MediaButtonReceiver"
            android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MEDIA_BUTTON"/>
            </intent-filter>
        </receiver>
    </application>""",
    )
    path.write_text(text, encoding="utf8")
