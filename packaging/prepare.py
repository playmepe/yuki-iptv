"""Personnalise les dossiers générés par `flutter create`.

Usage : python3 packaging/prepare.py android|windows|linux
"""
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BRANDING = ROOT / "branding"


def edit(path, *changes):
    """Applique des remplacements ; échoue si le modèle de Flutter a changé."""
    path = ROOT / path
    text = path.read_text(encoding="utf8")
    for old, new in changes:
        if old not in text:
            raise SystemExit(f"Introuvable dans {path} : {old}")
        text = text.replace(old, new)
    path.write_text(text, encoding="utf8")


def android():
    launcher = '<category android:name="android.intent.category.LAUNCHER"/>'
    edit(
        "android/app/src/main/AndroidManifest.xml",
        ('android:label="ratel"', 'android:label="RATEL"'),
        # Android TV.
        (
            launcher,
            launcher
            + """
                <category android:name="android.intent.category.LEANBACK_LAUNCHER"/>""",
        ),
        # Lecture de la musique en arrière-plan (audio_service).
        (
            'android:name=".MainActivity"',
            'android:name="com.ryanheise.audioservice.AudioServiceActivity"',
        ),
        (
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
        ),
        (
            "<application",
            """<uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.WAKE_LOCK"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK"/>
    <uses-feature android:name="android.software.leanback" android:required="false"/>
    <uses-feature android:name="android.hardware.touchscreen" android:required="false"/>
    <application
        android:usesCleartextTraffic="true"
        android:banner="@drawable/banner\"""",
        ),
    )
    shutil.copytree(
        BRANDING / "android", ROOT / "android/app/src/main/res", dirs_exist_ok=True
    )


def windows():
    edit("windows/runner/main.cpp", ('L"ratel"', 'L"RATEL"'))
    shutil.copy(BRANDING / "icon.ico", ROOT / "windows/runner/resources/app_icon.ico")


def linux():
    edit("linux/runner/my_application.cc", ('"ratel"', '"RATEL"'))


if __name__ == "__main__":
    {"android": android, "windows": windows, "linux": linux}[sys.argv[1]]()
