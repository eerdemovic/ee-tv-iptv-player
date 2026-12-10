#!/bin/bash
set -e
# EE TV Android proje dosyalarini olusturur (index.html ile ayni klasorde calistirilir)
mkdir -p app/src/main/assets app/src/main/java/com/eetv/app app/src/main/res/drawable app/src/main/res/values
cat > settings.gradle <<'EEOF'
pluginManagement {
    repositories { google(); mavenCentral(); gradlePluginPortal() }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories { google(); mavenCentral() }
}
rootProject.name = 'EE TV'
include ':app'
EEOF
cat > build.gradle <<'EEOF'
plugins {
    id 'com.android.application' version '8.5.2' apply false
}
EEOF
cat > gradle.properties <<'EEOF'
org.gradle.jvmargs=-Xmx2048m -Dfile.encoding=UTF-8
android.nonTransitiveRClass=true
EEOF
cat > app/build.gradle <<'EEOF'
plugins {
    id 'com.android.application'
}
android {
    namespace 'com.eetv.app'
    compileSdk 34
    defaultConfig {
        applicationId 'com.eetv.app'
        minSdk 26          // Android 8.0 ve üzeri
        targetSdk 33
        versionCode 1
        versionName '1.0'
    }
    buildTypes {
        release { minifyEnabled false }
    }
    lint {
        abortOnError false
        checkReleaseBuilds false
    }
}
EEOF
cat > app/src/main/AndroidManifest.xml <<'EEOF'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>
    <uses-permission android:name="android.permission.WAKE_LOCK"/>
    <uses-feature android:name="android.hardware.touchscreen" android:required="false"/>
    <uses-feature android:name="android.software.leanback" android:required="false"/>

    <application
        android:label="@string/app_name"
        android:icon="@drawable/ic_launcher"
        android:banner="@drawable/banner"
        android:theme="@style/AppTheme"
        android:usesCleartextTraffic="true"
        android:hardwareAccelerated="true"
        android:allowBackup="true">
        <activity
            android:name=".MainActivity"
            android:exported="true"
            android:launchMode="singleTask"
            android:supportsPictureInPicture="true"
            android:configChanges="orientation|screenSize|smallestScreenSize|screenLayout|keyboard|keyboardHidden|navigation|uiMode"
            android:windowSoftInputMode="adjustResize">
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
            </intent-filter>
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LEANBACK_LAUNCHER"/>
            </intent-filter>
        </activity>
    </application>
</manifest>
EEOF
cat > app/src/main/res/values/strings.xml <<'EEOF'
<resources>
    <string name="app_name">EE TV</string>
</resources>
EEOF
cat > app/src/main/res/values/styles.xml <<'EEOF'
<resources>
    <style name="AppTheme" parent="@android:style/Theme.DeviceDefault.NoActionBar">
        <item name="android:windowBackground">#FF0C0F16</item>
        <item name="android:statusBarColor">#FF0C0F16</item>
        <item name="android:navigationBarColor">#FF0C0F16</item>
    </style>
</resources>
EEOF
cat > app/src/main/res/drawable/ic_launcher.xml <<'EEOF'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp" android:height="108dp" android:viewportWidth="108" android:viewportHeight="108">
    <path android:fillColor="#0C0F16" android:pathData="M0,0h108v108h-108z"/>
    <path android:fillColor="#F0B44A" android:pathData="M42,30L80,54L42,78z"/>
</vector>
EEOF
cat > app/src/main/res/drawable/banner.xml <<'EEOF'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="320dp" android:height="180dp" android:viewportWidth="320" android:viewportHeight="180">
    <path android:fillColor="#0C0F16" android:pathData="M0,0h320v180h-320z"/>
    <path android:fillColor="#F0B44A" android:pathData="M135,55L195,90L135,125z"/>
    <path android:fillColor="#F0B44A" android:pathData="M110,140h100v6h-100z"/>
</vector>
EEOF
cat > app/src/main/java/com/eetv/app/MainActivity.java <<'EEOF'
package com.eetv.app;

import android.app.Activity;
import android.app.PictureInPictureParams;
import android.app.UiModeManager;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.content.res.Configuration;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.util.Rational;
import android.view.View;
import android.view.WindowManager;
import android.webkit.JavascriptInterface;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;

public class MainActivity extends Activity {
    private WebView w;
    private ValueCallback<Uri[]> fileCb;
    private static final int REQ = 7;
    private volatile boolean canPip = false;
    private volatile int lastW = 0, lastH = 0;

    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        w = new WebView(this);
        w.setBackgroundColor(0xFF0C0F16);
        w.setOverScrollMode(View.OVER_SCROLL_NEVER);
        setContentView(w);
        WebSettings s = w.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setDatabaseEnabled(true);
        s.setMediaPlaybackRequiresUserGesture(false);
        s.setAllowFileAccess(true);
        s.setAllowFileAccessFromFileURLs(true);
        s.setAllowUniversalAccessFromFileURLs(true); // IPTV sunucularına CORS engeli olmadan erişim
        s.setMixedContentMode(WebSettings.MIXED_CONTENT_ALWAYS_ALLOW);
        s.setSupportZoom(false);
        w.addJavascriptInterface(new Bridge(), "AndroidBridge");
        w.setWebViewClient(new WebViewClient());
        w.setWebChromeClient(new WebChromeClient() {
            @Override
            public boolean onShowFileChooser(WebView v, ValueCallback<Uri[]> cb, FileChooserParams p) {
                if (fileCb != null) fileCb.onReceiveValue(null);
                fileCb = cb;
                Intent i = new Intent(Intent.ACTION_GET_CONTENT);
                i.addCategory(Intent.CATEGORY_OPENABLE);
                i.setType("*/*");
                try {
                    startActivityForResult(Intent.createChooser(i, "Dosya seç"), REQ);
                } catch (Exception e) {
                    fileCb = null;
                    return false;
                }
                return true;
            }
        });
        w.loadUrl("file:///android_asset/index.html");
    }

    @Override
    protected void onActivityResult(int rq, int rc, Intent d) {
        if (rq == REQ && fileCb != null) {
            fileCb.onReceiveValue(WebChromeClient.FileChooserParams.parseResult(rc, d));
            fileCb = null;
        } else {
            super.onActivityResult(rq, rc, d);
        }
    }

    @Override
    public void onBackPressed() {
        w.evaluateJavascript("(window.onBack?window.onBack():false)", new ValueCallback<String>() {
            @Override
            public void onReceiveValue(String v) {
                if (!"true".equals(v)) finish();
            }
        });
    }

    private boolean tvMode() {
        UiModeManager um = (UiModeManager) getSystemService(UI_MODE_SERVICE);
        boolean tv = um != null && um.getCurrentModeType() == Configuration.UI_MODE_TYPE_TELEVISION;
        return tv || getPackageManager().hasSystemFeature(PackageManager.FEATURE_LEANBACK);
    }

    private PictureInPictureParams pipParams(int vw, int vh, boolean auto) {
        int a = 16, b = 9;
        if (vw > 0 && vh > 0) { a = vw; b = vh; }
        float r = (float) a / b;
        if (r > 2.39f) { a = 239; b = 100; }
        else if (r < 0.42f) { a = 42; b = 100; }
        PictureInPictureParams.Builder p = new PictureInPictureParams.Builder().setAspectRatio(new Rational(a, b));
        if (Build.VERSION.SDK_INT >= 31) p.setAutoEnterEnabled(auto);
        return p.build();
    }

    // Android 8-11: Ana ekran tuşuna basınca küçük pencereye geç (Android 12+ otomatik geçer)
    @Override
    protected void onUserLeaveHint() {
        super.onUserLeaveHint();
        if (canPip && Build.VERSION.SDK_INT < 31) {
            try { enterPictureInPictureMode(pipParams(lastW, lastH, false)); } catch (Exception e) { }
        }
    }

    @Override
    public void onPictureInPictureModeChanged(boolean in, Configuration c) {
        super.onPictureInPictureModeChanged(in, c);
        w.evaluateJavascript("window.onPip&&window.onPip(" + in + ")", null);
    }

    @Override
    protected void onStop() {
        super.onStop();
        // Küçük pencerede değilsek (ekran kapandı, başka uygulama, küçük pencere kapatıldı) yayını duraklat
        if (!isInPictureInPictureMode()) w.evaluateJavascript("window.onBg&&window.onBg()", null);
    }

    @Override
    protected void onResume() {
        super.onResume();
        w.evaluateJavascript("window.onFg&&window.onFg()", null);
    }

    @Override
    protected void onDestroy() {
        w.destroy();
        super.onDestroy();
    }

    class Bridge {
        @JavascriptInterface
        public boolean isTv() { return tvMode(); }

        @JavascriptInterface
        public void pip(final boolean playing, final int vw, final int vh) {
            canPip = playing && !tvMode();
            lastW = vw; lastH = vh;
            runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    try { setPictureInPictureParams(pipParams(vw, vh, canPip)); } catch (Exception e) { }
                }
            });
        }

        @JavascriptInterface
        public void immersive(final boolean on) {
            runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    int f = View.SYSTEM_UI_FLAG_VISIBLE;
                    if (on) {
                        f = View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                                | View.SYSTEM_UI_FLAG_FULLSCREEN | View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                                | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN;
                    }
                    getWindow().getDecorView().setSystemUiVisibility(f);
                }
            });
        }
    }
}
EEOF
cp index.html app/src/main/assets/index.html
curl -fsSL https://cdnjs.cloudflare.com/ajax/libs/hls.js/1.5.17/hls.min.js -o app/src/main/assets/hls.min.js || echo "hls.js indirilemedi, internetten yuklenecek"
