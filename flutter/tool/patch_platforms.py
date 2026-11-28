"""Ergänzt den von `flutter create` erzeugten Android-Ordner von MeshTAK-Sens:
Rechte (Bluetooth, NFC, Kamera für den Kopplungs-QR-Code, Vibration), App-Name, Töne/Vibration (Kanal „sens/signal“), feste Signatur.
Vorbild: tool/patch_platforms.py in MeshTAK."""
import glob, os, re

# ---------- Manifest ----------
mf = 'android/app/src/main/AndroidManifest.xml'
m = open(mf, encoding='utf-8').read()
perms = '''
    <uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30" />
    <uses-permission android:name="android.permission.BLUETOOTH_ADMIN" android:maxSdkVersion="30" />
    <uses-permission android:name="android.permission.BLUETOOTH_SCAN" />
    <uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />
    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
    <uses-permission android:name="android.permission.NFC" />
    <uses-permission android:name="android.permission.CAMERA" />
    <uses-permission android:name="android.permission.VIBRATE" />
    <uses-permission android:name="android.permission.WAKE_LOCK" />
    <uses-feature android:name="android.hardware.bluetooth_le" android:required="false" />
    <uses-feature android:name="android.hardware.nfc" android:required="false" />
    <uses-feature android:name="android.hardware.camera" android:required="false" />
'''
if 'BLUETOOTH_CONNECT' not in m:
    m = re.sub(r'(<manifest[^>]*>)', r'\1' + perms, m, count=1)
# Zweige außer main: eigener Name und eigene App-Kennung – so laufen beide Versionen nebeneinander
branch = os.environ.get('GITHUB_REF_NAME', 'main')
suffix = '' if branch == 'main' else '.' + (re.sub(r'[^a-z0-9]', '', branch.lower()) or 'test')
label = 'MeshTAK-Sens' if branch == 'main' else f'Sens {branch.split("/")[-1]}'[:30]
m = re.sub(r'android:label="[^"]*"', f'android:label="{label}"', m, count=1)
open(mf, 'w', encoding='utf-8').write(m)

# ---------- Töne und Vibration ----------
acts = glob.glob('android/app/src/main/kotlin/**/MainActivity.kt', recursive=True)
assert acts, 'MainActivity.kt nicht gefunden'
act = acts[0]
pkg = re.search(r'^package\s+([\w.]+)', open(act, encoding='utf-8').read(), re.M).group(1)
open(act, 'w', encoding='utf-8').write(f'''package {pkg}

import android.media.AudioManager
import android.media.ToneGenerator
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {{
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {{
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sens/signal").setMethodCallHandler {{ call, result ->
            try {{
                // restdruck: hoher Warnton wie die Pfeife am Pressluftatmer; verbindung: drei tiefe Pieptöne;
                // rueckzug: Alarmton (Rückzug von der Überwachung befohlen); funk: zwei Fehlertöne (Funkgerät getrennt)
                val art = call.argument<String>("art") ?: "restdruck"
                val tg = ToneGenerator(AudioManager.STREAM_ALARM, 100)
                val h = Handler(Looper.getMainLooper())
                when (art) {{
                    "verbindung" -> for (i in 0..2) h.postDelayed({{ tg.startTone(ToneGenerator.TONE_CDMA_LOW_L, 250) }}, i * 400L)
                    "rueckzug" -> tg.startTone(ToneGenerator.TONE_CDMA_EMERGENCY_RINGBACK, 2500)
                    "funk" -> for (i in 0..1) h.postDelayed({{ tg.startTone(ToneGenerator.TONE_SUP_ERROR, 600) }}, i * 900L)
                    else -> tg.startTone(ToneGenerator.TONE_CDMA_HIGH_L, 1500)
                }}
                h.postDelayed({{ tg.release() }}, 3000)
                val pattern = when (art) {{
                    "verbindung" -> longArrayOf(0, 200, 200, 200, 200, 200)
                    "rueckzug" -> longArrayOf(0, 700, 200, 700, 200, 700)
                    "funk" -> longArrayOf(0, 500, 400, 500)
                    else -> longArrayOf(0, 1200)
                }}
                val vib: Vibrator = if (Build.VERSION.SDK_INT >= 31) getSystemService(VibratorManager::class.java).defaultVibrator
                    else @Suppress("DEPRECATION") (getSystemService(VIBRATOR_SERVICE) as Vibrator)
                if (Build.VERSION.SDK_INT >= 26) vib.vibrate(VibrationEffect.createWaveform(pattern, -1)) else @Suppress("DEPRECATION") vib.vibrate(pattern, -1)
                result.success(true)
            }} catch (e: Exception) {{
                result.error("signal", e.toString(), null)
            }}
        }}
    }}
}}
''')
print('Töne/Vibration:', act)

# ---------- Gradle: App-Kennung je Zweig, Lint aus, feste Signatur ----------
ks = os.path.abspath('../keystore/sens-debug.keystore')
for g in ['android/app/build.gradle.kts', 'android/app/build.gradle']:
    if not os.path.exists(g):
        continue
    s = open(g, encoding='utf-8').read()
    kts = g.endswith('.kts')
    if suffix and 'applicationIdSuffix' not in s:
        s += (f'\nandroid {{\n    defaultConfig {{\n        applicationIdSuffix = "{suffix}"\n    }}\n}}\n' if kts
              else f'\nandroid {{\n    defaultConfig {{\n        applicationIdSuffix "{suffix}"\n    }}\n}}\n')
    if 'checkReleaseBuilds' not in s:
        s += ('\nandroid {\n    lint {\n        checkReleaseBuilds = false\n        abortOnError = false\n    }\n}\n' if kts
              else '\nandroid {\n    lintOptions {\n        checkReleaseBuilds false\n        abortOnError false\n    }\n}\n')
    if 'sens-debug.keystore' not in s and os.path.exists(ks):
        s += (f'''
// MeshTAK-Sens: feste Signatur aus dem Repository (nur für Tests) – Updates ohne Neuinstallation
android {{
    signingConfigs {{
        getByName("debug") {{
            storeFile = file("{ks}")
            storePassword = "android"
            keyAlias = "androiddebugkey"
            keyPassword = "android"
        }}
    }}
}}
''' if kts else f'''
android {{
    signingConfigs {{
        debug {{
            storeFile file("{ks}")
            storePassword "android"
            keyAlias "androiddebugkey"
            keyPassword "android"
        }}
    }}
}}
''')
    open(g, 'w', encoding='utf-8').write(s)
    print('Gradle angepasst:', g)
print('Plattform angepasst')
