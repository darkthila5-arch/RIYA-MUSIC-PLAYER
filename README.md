# Raga

## Setup
1. `flutter create raga`
2. මේ `pubspec.yaml` සහ `lib/` folder එක ඒ project එකට copy කරන්න (තියෙන ඒවා replace කරන්න). `test/` folder එක delete කරන්න.
3. `android/app/src/main/AndroidManifest.xml`

`<manifest ...>` tag එකට `xmlns:tools="http://schemas.android.com/tools"` එකතු කරන්න. `<application>` එකට උඩින්:

```xml
<uses-permission android:name="android.permission.INTERNET"/>
<uses-permission android:name="android.permission.WAKE_LOCK"/>
<uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>
<uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK"/>
```

`<application>` ඇතුළට:

```xml
<service android:name="com.ryanheise.audioservice.AudioService"
    android:foregroundServiceType="mediaPlayback"
    android:exported="true" tools:ignore="Instantiatable">
  <intent-filter><action android:name="android.media.browse.MediaBrowserService"/></intent-filter>
</service>
<receiver android:name="com.ryanheise.audioservice.MediaButtonReceiver"
    android:exported="true" tools:ignore="Instantiatable">
  <intent-filter><action android:name="android.intent.action.MEDIA_BUTTON"/></intent-filter>
</receiver>
```

4. `MainActivity.kt` (උඩ තියෙන `package` line එක එහෙමම තියන්න):

```kotlin
import com.ryanheise.audioservice.AudioServiceActivity

class MainActivity : AudioServiceActivity()
```

5. `flutter pub get` ඊටපස්සේ `flutter run`

iOS: `Info.plist` එකේ `UIBackgroundModes` යටතේ `audio` එකතු කරන්න.
