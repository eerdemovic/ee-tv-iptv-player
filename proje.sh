#!/bin/bash
set -e
# EE TV: Android + Windows proje dosyalarini olusturur (index.html ile ayni klasorde calistirilir)
mkdir -p app/src/main/assets app/src/main/java/com/eetv/app app/src/main/res/drawable app/src/main/res/drawable-nodpi app/src/main/res/drawable-xhdpi app/src/main/res/mipmap-anydpi-v26 app/src/main/res/values app/src/main/res/xml desktop/build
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
android.useAndroidX=true
EEOF
cat > app/build.gradle <<'EEOF'
plugins {
    id 'com.android.application'
}

// Her derlemede sürüm numarası artar (GitHub çalışma numarası); güncelleme kontrolü buna bakar
def buildNo = (System.getenv('GITHUB_RUN_NUMBER') ?: '1').toInteger()
def ks = file('../eetv.jks')
def kp = System.getenv('KEY_PASSWORD')   // GitHub gizli anahtarindan gelir, depoda yazmaz

android {
    namespace 'com.eetv.app'
    compileSdk 34
    defaultConfig {
        applicationId 'com.eetv.app'
        minSdk 26          // Android 8.0 ve üzeri
        targetSdk 33
        versionCode buildNo
        versionName "1.${buildNo}"
    }
    signingConfigs {
        eetv {
            if (ks.exists() && kp) {
                storeFile ks
                storePassword kp
                keyAlias 'eetv'
                keyPassword kp
            }
        }
    }
    buildTypes {
        debug {
            if (ks.exists() && kp) signingConfig signingConfigs.eetv
        }
        release {
            minifyEnabled false
            if (ks.exists() && kp) signingConfig signingConfigs.eetv
        }
    }
    lint {
        abortOnError false
        checkReleaseBuilds false
    }
}

dependencies {
    implementation 'androidx.core:core:1.12.0'
}
EEOF
cat > app/src/main/AndroidManifest.xml <<'EEOF'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>
    <uses-permission android:name="android.permission.WAKE_LOCK"/>
    <uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES"/>
    <uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="28"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <queries>
        <intent>
            <action android:name="android.intent.action.VIEW"/>
            <data android:mimeType="video/*"/>
        </intent>
    </queries>
    <uses-feature android:name="android.hardware.touchscreen" android:required="false"/>
    <uses-feature android:name="android.software.leanback" android:required="false"/>

    <application
        android:label="@string/app_name"
        android:icon="@mipmap/ic_launcher"
        android:roundIcon="@mipmap/ic_launcher"
        android:banner="@drawable/banner"
        android:theme="@style/AppTheme"
        android:usesCleartextTraffic="true"
        android:hardwareAccelerated="true"
        android:allowBackup="false"
        android:fullBackupContent="false">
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
        <service android:name=".DlService" android:exported="false"/>
        <provider
            android:name="androidx.core.content.FileProvider"
            android:authorities="${applicationId}.fp"
            android:exported="false"
            android:grantUriPermissions="true">
            <meta-data
                android:name="android.support.FILE_PROVIDER_PATHS"
                android:resource="@xml/file_paths"/>
        </provider>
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
        <item name="android:windowBackground">#FF090B10</item>
        <item name="android:statusBarColor">#FF090B10</item>
        <item name="android:navigationBarColor">#FF090B10</item>
    </style>
</resources>
EEOF
cat > app/src/main/res/values/colors.xml <<'EEOF'
<resources>
    <color name="ic_bg">#0A0C12</color>
</resources>
EEOF
cat > app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml <<'EEOF'
<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_bg"/>
    <foreground android:drawable="@drawable/ic_fg"/>
</adaptive-icon>
EEOF
cat > app/src/main/res/xml/file_paths.xml <<'EEOF'
<?xml version="1.0" encoding="utf-8"?>
<paths>
    <cache-path name="update" path="."/>
</paths>
EEOF
cat > app/src/main/java/com/eetv/app/MainActivity.java <<'EEOF'
package com.eetv.app;

import android.app.Activity;
import android.app.PendingIntent;
import android.app.PictureInPictureParams;
import android.content.ActivityNotFoundException;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.pm.PackageInstaller;
import android.Manifest;
import android.app.DownloadManager;
import android.app.UiModeManager;
import android.database.Cursor;
import android.util.Base64;
import java.io.ByteArrayOutputStream;
import java.util.Iterator;
import org.json.JSONObject;
import android.content.ContentValues;
import android.os.Environment;
import android.os.Handler;
import android.provider.MediaStore;
import java.io.OutputStream;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.content.res.Configuration;
import android.net.Uri;
import android.provider.Settings;
import android.widget.Toast;
import androidx.core.content.FileProvider;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.security.MessageDigest;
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
    static volatile MainActivity inst;
    static final String ACT_INST = "com.eetv.app.INSTALLED";
    private volatile boolean pendingInstall = false;
    private WebView w;
    private ValueCallback<Uri[]> fileCb;
    private static final int REQ = 7;
    private volatile boolean canPip = false;
    private volatile int lastW = 0, lastH = 0;
    private volatile boolean downloading = false;
    private volatile String ua = "";

    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        w = new WebView(this);
        w.setBackgroundColor(0xFF090B10);
        w.setOverScrollMode(View.OVER_SCROLL_NEVER);
        setContentView(w);
        w.setRendererPriorityPolicy(WebView.RENDERER_PRIORITY_IMPORTANT, true);
        WebSettings s = w.getSettings();
        s.setJavaScriptEnabled(true);
        ua = s.getUserAgentString();
        DlService.webUa = ua;
        inst = this;
        s.setDomStorageEnabled(true);
        s.setDatabaseEnabled(true);
        s.setMediaPlaybackRequiresUserGesture(false);
        s.setTextZoom(100); // cihazın yazı boyutu/yazı tipi ayarı arayüzü bozmasın
        s.setAllowFileAccess(true);
        s.setAllowFileAccessFromFileURLs(true);
        s.setAllowUniversalAccessFromFileURLs(true); // IPTV sunucularına CORS engeli olmadan erişim
        s.setMixedContentMode(WebSettings.MIXED_CONTENT_ALWAYS_ALLOW);
        s.setSupportZoom(false);
        s.setGeolocationEnabled(false);
        s.setSaveFormData(false);
        WebView.setWebContentsDebuggingEnabled(false);
        w.addJavascriptInterface(new Bridge(), "AndroidBridge");
        w.setWebViewClient(new WebViewClient() {
            // Güvenlik: uygulama yalnızca kendi yerel sayfasını yükler; başka adrese gitmeye izin verilmez
            @Override
            public boolean shouldOverrideUrlLoading(WebView v, android.webkit.WebResourceRequest req) {
                return !req.getUrl().toString().startsWith("file:///android_asset/");
            }
            // WebView çökerse uygulama kapanmasın: sayfayı yeniden kur
            @Override
            public boolean onRenderProcessGone(WebView v, android.webkit.RenderProcessGoneDetail d) {
                if (v == w) {
                    try { ((android.view.ViewGroup) v.getParent()).removeView(v); v.destroy(); } catch (Exception e) {}
                    recreate();
                }
                return true;
            }
        });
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
        if (Build.VERSION.SDK_INT >= 31) {
            p.setAutoEnterEnabled(auto);
            p.setSeamlessResizeEnabled(false); // geçişte video kaybolmasın
        }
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
        if (in) { w.onResume(); w.resumeTimers(); } // küçük pencerede WebView durdurulmasın
        w.evaluateJavascript("window.onPip&&window.onPip(" + in + ")", null);
    }

    @Override
    protected void onStop() {
        super.onStop();
        // Geçiş sırasında onStop erken gelebilir: kısa süre sonra gerçekten küçük pencerede değilsek yayını duraklat
        new Handler().postDelayed(new Runnable() {
            @Override
            public void run() {
                if (!isInPictureInPictureMode() && !hasWindowFocus()) w.evaluateJavascript("window.onBg&&window.onBg()", null);
            }
        }, 450);
    }

    @Override
    protected void onResume() {
        super.onResume();
        w.evaluateJavascript("window.onFg&&window.onFg()", null);
        // izin ekranından dönüldü: izin verildiyse kurulumu kendiliğinden sürdür
        if (pendingInstall && Build.VERSION.SDK_INT >= 26 && getPackageManager().canRequestPackageInstalls()) {
            pendingInstall = false;
            doInstall(false);
        }
    }

    @Override
    protected void onDestroy() {
        if (inst == this) inst = null;
        w.destroy();
        super.onDestroy();
    }

    // Paket yükleyici oturumunun sonucu (özellikle Android TV'de kullanılan yöntem)
    @Override
    protected void onNewIntent(Intent i) {
        super.onNewIntent(i);
        if (i == null || !ACT_INST.equals(i.getAction())) return;
        int st = i.getIntExtra(PackageInstaller.EXTRA_STATUS, -999);
        if (st == PackageInstaller.STATUS_PENDING_USER_ACTION) {
            Intent c = i.getParcelableExtra(Intent.EXTRA_INTENT);
            if (c != null) {
                c.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                try { startActivity(c); return; } catch (Exception e) { }
            }
            installHelp();
        } else if (st != PackageInstaller.STATUS_SUCCESS && st != PackageInstaller.STATUS_FAILURE_ABORTED) {
            String m = i.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE);
            toastLong("Kurulum tamamlanamadı" + (m != null ? ": " + m : ""));
            installHelp();
        }
    }

    private void installHelp() { js("window.onInstallHelp&&window.onInstallHelp()"); }

    // Bilinmeyen kaynak izni ekranı: cihaza göre farklı ekranlar denenir (bazı TV'lerde uygulamaya özel ekran yoktur)
    private boolean openInstallSettings() {
        Intent[] L = new Intent[]{
            new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:" + getPackageName())),
            new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES),
            new Intent(Settings.ACTION_SECURITY_SETTINGS),
            new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:" + getPackageName())),
            new Intent(Settings.ACTION_SETTINGS)
        };
        for (Intent i : L) {
            try { i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK); startActivity(i); return true; }
            catch (ActivityNotFoundException e) { } catch (Exception e) { }
        }
        return false;
    }

    private boolean viewInstall(File f) {
        try {
            Uri u = FileProvider.getUriForFile(this, getPackageName() + ".fp", f);
            Intent i = new Intent(Intent.ACTION_VIEW);
            i.setDataAndType(u, "application/vnd.android.package-archive");
            i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_ACTIVITY_NEW_TASK);
            startActivity(i);
            return true;
        } catch (Exception e) { return false; }
    }

    // Oturumlu kurulum: sistemin kendi onay ve "bilinmeyen kaynak" sorusunu açar; ACTION_VIEW desteklemeyen TV'lerde de çalışır
    private void sessionInstall(final File f, final Runnable onFail) {
        new Thread(new Runnable() {
            @Override
            public void run() {
                PackageInstaller.Session ss = null;
                try {
                    PackageInstaller pi = getPackageManager().getPackageInstaller();
                    PackageInstaller.SessionParams sp = new PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL);
                    sp.setAppPackageName(getPackageName());
                    sp.setSize(f.length());
                    int sid = pi.createSession(sp);
                    ss = pi.openSession(sid);
                    OutputStream o = ss.openWrite("base.apk", 0, f.length());
                    InputStream in = new java.io.FileInputStream(f);
                    byte[] b = new byte[131072]; int n;
                    while ((n = in.read(b)) > 0) o.write(b, 0, n);
                    in.close();
                    ss.fsync(o);
                    o.close();
                    Intent cb = new Intent(MainActivity.this, MainActivity.class).setAction(ACT_INST);
                    int fl = PendingIntent.FLAG_UPDATE_CURRENT | (Build.VERSION.SDK_INT >= 31 ? PendingIntent.FLAG_MUTABLE : 0);
                    PendingIntent p = PendingIntent.getActivity(MainActivity.this, sid, cb, fl);
                    ss.commit(p.getIntentSender());
                    ss.close();
                } catch (Exception e) {
                    if (ss != null) try { ss.abandon(); } catch (Exception e2) { }
                    runOnUiThread(onFail);
                }
            }
        }).start();
    }

    void doInstall(boolean askPerm) {
        final File f = new File(getCacheDir(), "update.apk");
        if (!f.exists()) { toastLong("Güncelleme dosyası bulunamadı, tekrar indirilecek"); js("window.onUpdFail&&window.onUpdFail()"); return; }
        final boolean tv = tvMode();
        if (Build.VERSION.SDK_INT >= 26 && !getPackageManager().canRequestPackageInstalls() && askPerm && !tv) {
            if (openInstallSettings()) {
                pendingInstall = true;
                toastLong("Açılan ekranda EE TV için \"Bu kaynaktan izin ver\" seçeneğini aç ve geri dön; kurulum kendiliğinden başlar");
                return;
            }
        }
        if (tv) {
            // TV: sistemin yükleyicisi izin sorusunu kendisi gösterir; olmazsa klasik yöntem, o da olmazsa ayarlar
            sessionInstall(f, new Runnable() {
                @Override
                public void run() {
                    if (viewInstall(f)) return;
                    if (Build.VERSION.SDK_INT >= 26 && !getPackageManager().canRequestPackageInstalls() && openInstallSettings()) {
                        pendingInstall = true;
                        toastLong("Bilinmeyen kaynaklar ayarından EE TV'ye izin ver ve geri dön");
                    }
                    installHelp();
                }
            });
        } else if (!viewInstall(f)) {
            sessionInstall(f, new Runnable() { @Override public void run() { toastLong("Yükleme başlatılamadı"); installHelp(); } });
        }
    }

    void js(final String code) {
        runOnUiThread(new Runnable() {
            @Override
            public void run() { w.evaluateJavascript(code, null); }
        });
    }

    private int myVersion() {
        try { return getPackageManager().getPackageInfo(getPackageName(), 0).versionCode; } catch (Exception e) { return 0; }
    }

    private void toastLong(final String m) {
        runOnUiThread(new Runnable() {
            @Override
            public void run() { Toast.makeText(MainActivity.this, m, Toast.LENGTH_LONG).show(); }
        });
    }


    @Override
    public void onTrimMemory(int l) {
        super.onTrimMemory(l);
        if (l >= TRIM_MEMORY_RUNNING_LOW && w != null) w.evaluateJavascript("window.onLowMem&&window.onLowMem()", null);
    }

    class Bridge {
        // ---- Güvenli saklama (Android Keystore, AES-256-GCM). Aşama A: şifreli kopya; düz metin uygulama tarafında şimdilik korunur
        private javax.crypto.SecretKey secKey() throws Exception {
            java.security.KeyStore ks = java.security.KeyStore.getInstance("AndroidKeyStore");
            ks.load(null);
            if (ks.containsAlias("eetv_sec")) return (javax.crypto.SecretKey) ks.getKey("eetv_sec", null);
            javax.crypto.KeyGenerator g = javax.crypto.KeyGenerator.getInstance(android.security.keystore.KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore");
            g.init(new android.security.keystore.KeyGenParameterSpec.Builder("eetv_sec",
                    android.security.keystore.KeyProperties.PURPOSE_ENCRYPT | android.security.keystore.KeyProperties.PURPOSE_DECRYPT)
                    .setBlockModes(android.security.keystore.KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(android.security.keystore.KeyProperties.ENCRYPTION_PADDING_NONE)
                    .setKeySize(256).build());
            return g.generateKey();
        }
        private boolean secKeyOk(String k) { return k != null && k.matches("[A-Za-z0-9_:.-]{1,80}"); }
        @JavascriptInterface
        public synchronized boolean secPut(String k, String v) {
            if (!secKeyOk(k) || v == null || v.length() > 8192) return false;
            try {
                javax.crypto.Cipher c = javax.crypto.Cipher.getInstance("AES/GCM/NoPadding");
                c.init(javax.crypto.Cipher.ENCRYPT_MODE, secKey());
                byte[] ct = c.doFinal(v.getBytes("UTF-8"));
                String s = Base64.encodeToString(c.getIV(), Base64.NO_WRAP) + ":" + Base64.encodeToString(ct, Base64.NO_WRAP);
                return getSharedPreferences("eetv_sec", 0).edit().putString(k, s).commit();
            } catch (Exception e) { return false; }
        }
        @JavascriptInterface
        public synchronized String secGet(String k) {
            if (!secKeyOk(k)) return null;
            try {
                String s = getSharedPreferences("eetv_sec", 0).getString(k, null);
                if (s == null) return null;
                int i = s.indexOf(':');
                byte[] iv = Base64.decode(s.substring(0, i), Base64.NO_WRAP), ct = Base64.decode(s.substring(i + 1), Base64.NO_WRAP);
                javax.crypto.Cipher c = javax.crypto.Cipher.getInstance("AES/GCM/NoPadding");
                c.init(javax.crypto.Cipher.DECRYPT_MODE, secKey(), new javax.crypto.spec.GCMParameterSpec(128, iv));
                return new String(c.doFinal(ct), "UTF-8");
            } catch (Exception e) { return null; }
        }
        @JavascriptInterface
        public synchronized void secDel(String k) {
            if (secKeyOk(k)) getSharedPreferences("eetv_sec", 0).edit().remove(k).commit();
        }
        // oynatma sırasında ekran açık kalsın; menülerde ekran koruyucu çalışabilsin (ses odağını WebView kendisi yönetir)
        @JavascriptInterface
        public void playing(final boolean on) {
            runOnUiThread(() -> {
                if (on) getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
                else getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
            });
        }
        @JavascriptInterface
        public int versionCode() { return myVersion(); }

        @JavascriptInterface
        public int pendingVersion() {
            File f = new File(getCacheDir(), "update.apk");
            int v = getSharedPreferences("eetv", 0).getInt("pend", 0);
            if (f.exists() && v <= myVersion()) { f.delete(); return 0; } // zaten kurulmuş
            return f.exists() ? v : 0;
        }

        @JavascriptInterface
        public void openUrl(final String u) {
            if (u == null) return;
            Uri pu = Uri.parse(u);
            String hh = pu.getHost();
            if (!"https".equals(pu.getScheme()) || hh == null || !(hh.equals("t.me") || hh.equals("telegram.me") || hh.equals("github.com"))) return;
            runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    try { startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(u))); } catch (Exception e) { }
                }
            });
        }

        @JavascriptInterface
        public void downloadUpdate(final String url, final int ver, final String sha) {
            if (downloading) return;
            // Güvenlik: yalnızca github.com release adresi ve geçerli SHA-256 özeti kabul edilir
            Uri du = Uri.parse(url == null ? "" : url);
            if (!"https".equals(du.getScheme()) || !"github.com".equals(du.getHost()) || url.indexOf("/releases/download/") < 0
                    || sha == null || !sha.matches("[0-9a-fA-F]{64}")) { js("window.onUpdFail&&window.onUpdFail()"); return; }
            downloading = true;
            new Thread(new Runnable() {
                @Override
                public void run() {
                    File tmp = new File(getCacheDir(), "update.tmp");
                    File out = new File(getCacheDir(), "update.apk");
                    boolean ok = false;
                    try {
                        HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
                        c.setConnectTimeout(15000);
                        c.setReadTimeout(30000);
                        c.setInstanceFollowRedirects(true);
                        InputStream in = c.getInputStream();
                        String fh = c.getURL().getHost();
                        if (!(fh.equals("github.com") || fh.endsWith(".githubusercontent.com"))) throw new Exception("host");
                        int total = c.getContentLength();
                        MessageDigest md = MessageDigest.getInstance("SHA-256");
                        FileOutputStream fo = new FileOutputStream(tmp);
                        byte[] buf = new byte[65536];
                        int n;
                        long done = 0;
                        int last = -10;
                        while ((n = in.read(buf)) > 0) {
                            fo.write(buf, 0, n);
                            md.update(buf, 0, n);
                            done += n;
                            if (total > 0) {
                                int p = (int) (done * 100 / total);
                                if (p >= last + 20) { last = p; js("window.onUpd&&window.onUpd(" + p + ")"); }
                            }
                        }
                        fo.close();
                        in.close();
                        StringBuilder hex = new StringBuilder();
                        for (byte x : md.digest()) hex.append(String.format("%02x", x));
                        if (tmp.length() > 500000 && hex.toString().equalsIgnoreCase(sha)) {
                            if (out.exists()) out.delete();
                            ok = tmp.renameTo(out);
                        }
                        if (!ok) tmp.delete();
                    } catch (Exception e) {
                        ok = false;
                    }
                    downloading = false;
                    if (ok) {
                        getSharedPreferences("eetv", 0).edit().putInt("pend", ver).commit();
                        js("window.onUpdReady&&window.onUpdReady(" + ver + ")");
                    } else {
                        js("window.onUpdFail&&window.onUpdFail()");
                    }
                }
            }).start();
        }

        @JavascriptInterface
        public void installUpdate() {
            runOnUiThread(new Runnable() { @Override public void run() { doInstall(true); } });
        }

        @JavascriptInterface
        public boolean openInstallPerm() {
            runOnUiThread(new Runnable() { @Override public void run() { if (openInstallSettings()) pendingInstall = true; } });
            return true;
        }

        @JavascriptInterface
        public boolean canInstall() {
            return Build.VERSION.SDK_INT < 26 || getPackageManager().canRequestPackageInstalls();
        }

        // ---- EE TV indirici (DlService)
        @JavascriptInterface
        public boolean dlStart(String tag0, String url, String name) {
            final String tag = tag0 == null ? "" : tag0.replaceAll("[^A-Za-z0-9_-]", "");
            if (url == null || tag.length() == 0) return false;
            Uri u = Uri.parse(url);
            if (!("http".equals(u.getScheme()) || "https".equals(u.getScheme()))) return false;
            if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
                    && !getSharedPreferences("eetv", 0).getBoolean("askedN", false)) {
                getSharedPreferences("eetv", 0).edit().putBoolean("askedN", true).apply();
                runOnUiThread(new Runnable() { @Override public void run() { requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, 11); } });
            }
            if (Build.VERSION.SDK_INT < 29 && checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED
                    && !getSharedPreferences("eetv", 0).getBoolean("askedS", false)) {
                getSharedPreferences("eetv", 0).edit().putBoolean("askedS", true).apply();
                runOnUiThread(new Runnable() { @Override public void run() { requestPermissions(new String[]{Manifest.permission.WRITE_EXTERNAL_STORAGE}, 9); } });
            }
            Intent i = new Intent(MainActivity.this, DlService.class).setAction("start")
                .putExtra("tag", tag).putExtra("url", url).putExtra("name", safe(name));
            try {
                if (Build.VERSION.SDK_INT >= 26) startForegroundService(i); else startService(i);
                return true;
            } catch (Exception e) { return false; }
        }

        @JavascriptInterface
        public void dlCancel(String tag) {
            DlService.Task t = DlService.TASKS.get(String.valueOf(tag));
            if (t != null) t.cancel = true;
        }

        @JavascriptInterface
        public String dlList() { return DlService.list(); }

        @JavascriptInterface
        public void openDownloads() {
            runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    try { startActivity(new Intent(DownloadManager.ACTION_VIEW_DOWNLOADS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); }
                    catch (Exception e) { toastLong("Dosyalar: İndirilenler / EE TV klasöründe"); }
                }
            });
        }

        // Harici uygulamayla aç / indir (VLC, MX Player, ADM, 1DM…)
        @JavascriptInterface
        public void openExternal(final String url, final String title) {
            if (url == null) return;
            final Uri u = Uri.parse(url);
            if (!("http".equals(u.getScheme()) || "https".equals(u.getScheme()))) return;
            runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    Intent i = new Intent(Intent.ACTION_VIEW);
                    i.setDataAndType(u, "video/*");
                    if (title != null) { i.putExtra("title", title); i.putExtra(Intent.EXTRA_TITLE, title); }
                    i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                    try { startActivity(Intent.createChooser(i, "Şununla aç").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); }
                    catch (Exception e) {
                        try { startActivity(new Intent(Intent.ACTION_VIEW, u).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); }
                        catch (Exception e2) { toastLong("Bu bağlantıyı açabilecek bir uygulama yok (VLC veya bir indirme yöneticisi kurabilirsin)"); }
                    }
                }
            });
        }

        @JavascriptInterface
        public void copy(final String text) {
            runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    try { ((ClipboardManager) getSystemService(CLIPBOARD_SERVICE)).setPrimaryClip(ClipData.newPlainText("EE TV", text)); } catch (Exception e) { }
                }
            });
        }

        @JavascriptInterface
        public boolean isTv() { return tvMode(); }

        @JavascriptInterface
        public void pip(final boolean active, final int vw, final int vh) {
            canPip = active && !tvMode();
            lastW = vw; lastH = vh;
            runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    try { setPictureInPictureParams(pipParams(vw, vh, canPip)); } catch (Exception e) { }
                }
            });
        }

        @JavascriptInterface
        public void enterPip() {
            if (tvMode()) return;
            runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    try { enterPictureInPictureMode(pipParams(lastW, lastH, false)); }
                    catch (Exception e) { toastLong("Bu cihazda küçük pencere desteklenmiyor veya ayarlardan kapalı"); }
                }
            });
        }

        private String safe(String n) {
            String x = n == null ? "" : n.replaceAll("[\\\\/:*?\"<>|\\p{Cntrl}]", " ").trim();
            if (x.length() > 120) x = x.substring(0, 120);
            return x.length() == 0 ? "EE-TV" : x;
        }

        private boolean storageOk() {
            if (Build.VERSION.SDK_INT >= 29) return true;
            if (checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) == PackageManager.PERMISSION_GRANTED) return true;
            requestPermissions(new String[]{Manifest.permission.WRITE_EXTERNAL_STORAGE}, 9);
            toastLong("Depolama izni ver, sonra indirmeyi tekrar başlat");
            return false;
        }

        // İçerik indirme: Android'in indirme yöneticisi + oynatıcıyla aynı tarayıcı kimliği (bazı sağlayıcılar başka kimlikleri reddeder)
        @JavascriptInterface
        public void download(final String url, final String name, final String tag0) {
            final String tag = tag0 == null ? "" : tag0.replaceAll("[^A-Za-z0-9_-]", "");
            if (url == null) return;
            Uri u = Uri.parse(url);
            if (!("http".equals(u.getScheme()) || "https".equals(u.getScheme()))) return;
            final String fn = safe(name);
            runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    try {
                        if (!storageOk()) { dlState(tag, "fail", 0, 9001, 0); return; }
                        DownloadManager dm = (DownloadManager) getSystemService(DOWNLOAD_SERVICE);
                        DownloadManager.Request r = new DownloadManager.Request(Uri.parse(url));
                        if (ua != null && ua.length() > 0) r.addRequestHeader("User-Agent", ua);
                        r.setTitle(fn);
                        r.setDescription("EE TV");
                        r.setAllowedOverMetered(true);
                        r.setAllowedOverRoaming(true);
                        r.setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED);
                        try { r.setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, "EE TV/" + fn); }
                        catch (Exception e1) { r.setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, fn); }
                        long id = dm.enqueue(r);
                        watchDl(dm, id, tag);
                    } catch (Exception e) {
                        dlState(tag, "fail", 0, 9002, 0);
                    }
                }
            });
        }

        private void dlState(String tag, String st, int pct, int reason, long bytes) {
            js("window.onDlState&&window.onDlState('" + tag + "','" + st + "'," + pct + "," + reason + "," + bytes + ")");
        }

        private void watchDl(final DownloadManager dm, final long id, final String tag) {
            new Thread(new Runnable() {
                @Override
                public void run() {
                    int last = -2; String lastSt = "";
                    for (int i = 0; i < 40000; i++) {
                        try { Thread.sleep(1500); } catch (Exception e) { return; }
                        Cursor c = null;
                        try {
                            c = dm.query(new DownloadManager.Query().setFilterById(id));
                            if (c == null || !c.moveToFirst()) { dlState(tag, "fail", 0, 9003, 0); return; }
                            int st = c.getInt(c.getColumnIndexOrThrow(DownloadManager.COLUMN_STATUS));
                            long so = c.getLong(c.getColumnIndexOrThrow(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR));
                            long tot = c.getLong(c.getColumnIndexOrThrow(DownloadManager.COLUMN_TOTAL_SIZE_BYTES));
                            int rs = c.getInt(c.getColumnIndexOrThrow(DownloadManager.COLUMN_REASON));
                            int pct = tot > 0 ? (int) (so * 100 / tot) : -1;
                            String s = st == DownloadManager.STATUS_SUCCESSFUL ? "done" : st == DownloadManager.STATUS_FAILED ? "fail"
                                : st == DownloadManager.STATUS_PAUSED ? "pause" : st == DownloadManager.STATUS_RUNNING ? "run" : "wait";
                            if (pct != last || !s.equals(lastSt)) { last = pct; lastSt = s; dlState(tag, s, pct, rs, so); }
                            if (st == DownloadManager.STATUS_SUCCESSFUL || st == DownloadManager.STATUS_FAILED) return;
                        } catch (Exception e) {
                            return;
                        } finally {
                            if (c != null) c.close();
                        }
                    }
                }
            }).start();
        }

        // Altyazı servisleri gibi tarayıcı kısıtına (CORS) takılan istekler için yerel HTTP
        @JavascriptInterface
        public void http(final String id0, final String url, final String method0, final String headers, final String body) {
            final String id = id0 == null ? "" : id0.replaceAll("[^A-Za-z0-9_]", "");
            new Thread(new Runnable() {
                @Override
                public void run() {
                    HttpURLConnection c = null;
                    try {
                        String cur = url, m = method0 == null || method0.length() == 0 ? "GET" : method0.toUpperCase();
                        int code = 0;
                        for (int i = 0; i < 7; i++) {
                            URL U = new URL(cur);
                            String pr = U.getProtocol();
                            if (!"http".equals(pr) && !"https".equals(pr)) throw new Exception("protokol");
                            c = (HttpURLConnection) U.openConnection();
                            c.setInstanceFollowRedirects(false);
                            c.setConnectTimeout(15000);
                            c.setReadTimeout(25000);
                            c.setRequestProperty("User-Agent", ua);
                            if (headers != null && headers.length() > 2) {
                                JSONObject h = new JSONObject(headers);
                                Iterator<String> it = h.keys();
                                while (it.hasNext()) { String k = it.next(); c.setRequestProperty(k, h.getString(k)); }
                            }
                            c.setRequestMethod("POST".equals(m) ? "POST" : "GET");
                            if ("POST".equals(m) && body != null) {
                                c.setDoOutput(true);
                                OutputStream os = c.getOutputStream();
                                os.write(body.getBytes("UTF-8"));
                                os.close();
                            }
                            code = c.getResponseCode();
                            String loc = c.getHeaderField("Location");
                            if (code >= 300 && code < 400 && loc != null) { cur = new URL(U, loc).toString(); c.disconnect(); m = "GET"; continue; }
                            break;
                        }
                        InputStream in = code >= 400 ? c.getErrorStream() : c.getInputStream();
                        ByteArrayOutputStream bo = new ByteArrayOutputStream();
                        if (in != null) {
                            byte[] buf = new byte[16384]; int n;
                            while ((n = in.read(buf)) > 0) { bo.write(buf, 0, n); if (bo.size() > 12 * 1024 * 1024) throw new Exception("yanıt çok büyük"); }
                            in.close();
                        }
                        js("window.__nh&&window.__nh('" + id + "'," + code + ",'" + Base64.encodeToString(bo.toByteArray(), Base64.NO_WRAP) + "','')");
                    } catch (Exception e) {
                        js("window.__nh&&window.__nh('" + id + "',0,''," + JSONObject.quote(String.valueOf(e.getMessage())) + ")");
                    } finally {
                        if (c != null) try { c.disconnect(); } catch (Exception e) {}
                    }
                }
            }).start();
        }

        @JavascriptInterface
        public void saveText(final String name, final String text) {
            if (text == null || text.length() > 8000000) return;
            final String fn = safe(name);
            new Thread(new Runnable() {
                @Override
                public void run() {
                    try {
                        OutputStream os;
                        if (Build.VERSION.SDK_INT >= 29) {
                            ContentValues cv = new ContentValues();
                            cv.put(MediaStore.Downloads.DISPLAY_NAME, fn);
                            cv.put(MediaStore.Downloads.MIME_TYPE, "text/plain");
                            cv.put(MediaStore.Downloads.RELATIVE_PATH, "Download/EE TV");
                            Uri out = getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, cv);
                            if (out == null) throw new Exception("uri");
                            os = getContentResolver().openOutputStream(out);
                        } else {
                            if (checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED) {
                                runOnUiThread(new Runnable() { @Override public void run() { storageOk(); } });
                                return;
                            }
                            File d = new File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), "EE TV");
                            d.mkdirs();
                            os = new FileOutputStream(new File(d, fn));
                        }
                        os.write(text.getBytes("UTF-8"));
                        os.close();
                    } catch (Exception e) {
                        toastLong("Dosya kaydedilemedi");
                    }
                }
            }).start();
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
cat > app/src/main/java/com/eetv/app/DlService.java <<'EEOF'
package com.eetv.app;

import android.Manifest;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.ContentValues;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.os.Environment;
import android.os.IBinder;
import android.provider.MediaStore;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.CookieHandler;
import java.net.CookieManager;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import javax.crypto.Cipher;
import javax.crypto.spec.IvParameterSpec;
import javax.crypto.spec.SecretKeySpec;
import org.json.JSONArray;
import org.json.JSONObject;

// EE TV indirici: sistem indirme yöneticisine bağlı kalmadan çalışır.
// Yönlendirmeleri (http <-> https) izler, kopan bağlantıyı kaldığı yerden sürdürür,
// sağlayıcı reddederse farklı oynatıcı kimlikleriyle yeniden dener, m3u8 (HLS) akışlarını tek dosyaya birleştirir.
public class DlService extends Service {
    static final String CH = "eetv_dl";
    static final int NID = 4100;
    static final ConcurrentHashMap<String, Task> TASKS = new ConcurrentHashMap<>();
    static final ExecutorService POOL = Executors.newFixedThreadPool(2);
    static volatile String webUa = "";
    private static boolean cookies = false;

    static class Task {
        String tag, url, name;
        volatile boolean cancel = false;
        volatile String st = "wait";
        volatile long done = 0, total = -1, speed = 0;
        volatile int pct = -1;
        volatile String reason = "";
        String where = "";
        Uri uri; File file; OutputStream os;
        long lastRep = 0, lastNote = 0;
    }

    // HLS gibi baştan tekrar denenemeyecek hatalar
    static class Fatal extends RuntimeException {
        final int code;
        Fatal(int c) { super("F" + c); code = c; }
    }

    static class HttpFail extends IOException {
        final int code;
        HttpFail(int c) { super("HTTP " + c); code = c; }
    }

    @Override
    public IBinder onBind(Intent i) { return null; }

    @Override
    public int onStartCommand(Intent i, int f, int id) {
        if (!cookies) { cookies = true; try { CookieHandler.setDefault(new CookieManager()); } catch (Exception e) { } }
        chan();
        try { startForeground(NID, note()); } catch (Exception e) { }
        String a = i == null ? null : i.getAction();
        if ("start".equals(a)) {
            final Task t = new Task();
            t.tag = i.getStringExtra("tag"); t.url = i.getStringExtra("url"); t.name = i.getStringExtra("name");
            if (t.tag != null && t.url != null && !TASKS.containsKey(t.tag)) {
                TASKS.put(t.tag, t);
                report(t);
                POOL.execute(new Runnable() { @Override public void run() { runTask(t); } });
            }
        } else if ("cancel".equals(a)) {
            Task t = TASKS.get(String.valueOf(i.getStringExtra("tag")));
            if (t != null) t.cancel = true;
        }
        checkIdle();
        return START_NOT_STICKY;
    }

    static String list() {
        JSONArray a = new JSONArray();
        for (Task t : TASKS.values()) {
            try {
                JSONObject o = new JSONObject();
                o.put("tag", t.tag); o.put("st", t.st); o.put("pct", t.pct); o.put("bytes", t.done); o.put("total", t.total);
                a.put(o);
            } catch (Exception e) { }
        }
        return a.toString();
    }

    private void chan() {
        if (Build.VERSION.SDK_INT >= 26) {
            NotificationManager nm = (NotificationManager) getSystemService(NOTIFICATION_SERVICE);
            if (nm != null && nm.getNotificationChannel(CH) == null)
                nm.createNotificationChannel(new NotificationChannel(CH, "İndirmeler", NotificationManager.IMPORTANCE_LOW));
        }
    }

    private Notification.Builder nb() {
        Notification.Builder b = Build.VERSION.SDK_INT >= 26 ? new Notification.Builder(this, CH) : new Notification.Builder(this);
        Intent o = new Intent(this, MainActivity.class);
        b.setContentIntent(PendingIntent.getActivity(this, 0, o, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE));
        return b;
    }

    private Notification note() {
        Task a = null; int n = 0;
        for (Task t : TASKS.values()) if (!t.st.equals("done") && !t.st.equals("fail")) { n++; if (a == null) a = t; }
        Notification.Builder b = nb().setSmallIcon(android.R.drawable.stat_sys_download).setOngoing(true).setOnlyAlertOnce(true);
        if (a == null) return b.setContentTitle("EE TV").setContentText("İndirmeler hazırlanıyor").build();
        b.setContentTitle(a.name + (n > 1 ? "  (+" + (n - 1) + ")" : ""));
        b.setContentText(a.pct >= 0 ? "%" + a.pct + (a.speed > 0 ? "  ·  " + mb(a.speed) + "/sn" : "") : mb(a.done) + " indirildi");
        b.setProgress(100, Math.max(0, a.pct), a.pct < 0);
        return b.build();
    }

    static String mb(long b) { return String.format(Locale.US, b >= 1073741824 ? "%.2f GB" : "%.1f MB", b >= 1073741824 ? b / 1073741824.0 : b / 1048576.0); }

    private void refreshNote() {
        try { ((NotificationManager) getSystemService(NOTIFICATION_SERVICE)).notify(NID, note()); } catch (Exception e) { }
    }

    private void finalNote(Task t) {
        try {
            Notification n = nb().setSmallIcon(t.st.equals("done") ? android.R.drawable.stat_sys_download_done : android.R.drawable.stat_notify_error)
                .setContentTitle(t.st.equals("done") ? "İndirildi" : "İndirilemedi").setContentText(t.name).setAutoCancel(true).build();
            ((NotificationManager) getSystemService(NOTIFICATION_SERVICE)).notify(NID + 1 + Math.abs(t.tag.hashCode() % 500), n);
        } catch (Exception e) { }
    }

    private void checkIdle() {
        boolean busy = false;
        for (Task t : TASKS.values()) if (!t.st.equals("done") && !t.st.equals("fail")) busy = true;
        if (!busy) {
            try { stopForeground(true); } catch (Exception e) { }
            stopSelf();
        } else refreshNote();
    }

    private static void report(Task t) {
        MainActivity m = MainActivity.inst;
        if (m != null) m.js("window.onDlState&&window.onDlState(" + JSONObject.quote(t.tag) + ",'" + t.st + "'," + t.pct + ","
            + JSONObject.quote(t.reason) + "," + t.done + "," + t.total + "," + t.speed + "," + JSONObject.quote(t.where) + ")");
    }

    // ---- ağ
    private String[] uas() {
        return new String[]{ webUa, "VLC/3.0.20 LibVLC/3.0.20", "Lavf/60.16.100", "okhttp/4.12.0", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36" };
    }

    // Yönlendirmeleri elle izler (HttpURLConnection http->https geçişini kendisi yapmaz)
    private HttpURLConnection open(String url, String ua, long from) throws IOException {
        String cur = url;
        for (int i = 0; i < 10; i++) {
            URL u = new URL(cur);
            String p = u.getProtocol();
            if (!"http".equals(p) && !"https".equals(p)) throw new IOException("protokol");
            HttpURLConnection c = (HttpURLConnection) u.openConnection();
            c.setInstanceFollowRedirects(false);
            c.setConnectTimeout(20000);
            c.setReadTimeout(45000);
            if (ua != null && ua.length() > 0) c.setRequestProperty("User-Agent", ua);
            c.setRequestProperty("Accept", "*/*");
            c.setRequestProperty("Accept-Encoding", "identity");
            c.setRequestProperty("Connection", "keep-alive");
            if (from > 0) c.setRequestProperty("Range", "bytes=" + from + "-");
            int code = c.getResponseCode();
            if (code >= 300 && code < 400) {
                String loc = c.getHeaderField("Location");
                c.disconnect();
                if (loc == null) throw new HttpFail(code);
                cur = new URL(u, loc).toString();
                continue;
            }
            if (code == 416 && from > 0) { c.disconnect(); throw new HttpFail(416); }
            if (code >= 400) { c.disconnect(); throw new HttpFail(code); }
            return c;
        }
        throw new HttpFail(1005);
    }

    private byte[] readAll(HttpURLConnection c, int max) throws IOException {
        InputStream in = c.getInputStream();
        ByteArrayOutputStream bo = new ByteArrayOutputStream();
        byte[] b = new byte[16384]; int n;
        while ((n = in.read(b)) > 0) { bo.write(b, 0, n); if (bo.size() > max) throw new IOException("büyük"); }
        in.close();
        return bo.toByteArray();
    }

    private static String mime(String n) {
        String x = n.toLowerCase(Locale.ROOT);
        if (x.endsWith(".mkv")) return "video/x-matroska";
        if (x.endsWith(".ts")) return "video/mp2t";
        if (x.endsWith(".avi")) return "video/x-msvideo";
        if (x.endsWith(".webm")) return "video/webm";
        if (x.endsWith(".mov")) return "video/quicktime";
        return "video/mp4";
    }

    // Çıktı dosyası yalnızca sunucu olumlu yanıt verince açılır (başarısız denemede boş dosya kalmaz)
    private OutputStream out(Task t, boolean truncate) throws IOException {
        if (t.os != null && !truncate) return t.os;
        if (t.os != null) { try { t.os.close(); } catch (Exception e) { } t.os = null; }
        if (t.uri != null) { t.os = getContentResolver().openOutputStream(t.uri, "wt"); return t.os; }
        if (t.file != null) { t.os = new FileOutputStream(t.file, false); return t.os; }
        if (Build.VERSION.SDK_INT >= 29) {
            ContentValues cv = new ContentValues();
            cv.put(MediaStore.Downloads.DISPLAY_NAME, t.name);
            cv.put(MediaStore.Downloads.MIME_TYPE, mime(t.name));
            cv.put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/EE TV");
            cv.put(MediaStore.Downloads.IS_PENDING, 1);
            t.uri = getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, cv);
            if (t.uri == null) throw new HttpFail(1007);
            t.os = getContentResolver().openOutputStream(t.uri, "w");
            t.where = "İndirilenler/EE TV";
        } else {
            File d;
            if (checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) == PackageManager.PERMISSION_GRANTED)
                d = new File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), "EE TV");
            else d = getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS);
            if (d == null) throw new HttpFail(1007);
            d.mkdirs();
            File f = new File(d, t.name);
            int k = 1; int dot = t.name.lastIndexOf('.');
            while (f.exists()) f = new File(d, (dot > 0 ? t.name.substring(0, dot) : t.name) + " (" + (k++) + ")" + (dot > 0 ? t.name.substring(dot) : ""));
            t.file = f;
            t.os = new FileOutputStream(f);
            t.where = f.getAbsolutePath();
        }
        if (t.os == null) throw new HttpFail(1001);
        return t.os;
    }

    private void finish(Task t, boolean ok) {
        try { if (t.os != null) t.os.close(); } catch (Exception e) { }
        t.os = null;
        try {
            if (t.uri != null) {
                if (ok) { ContentValues cv = new ContentValues(); cv.put(MediaStore.Downloads.IS_PENDING, 0); getContentResolver().update(t.uri, cv, null, null); }
                else getContentResolver().delete(t.uri, null, null);
            } else if (t.file != null && !ok) t.file.delete();
            else if (t.file != null) sendBroadcast(new Intent(Intent.ACTION_MEDIA_SCANNER_SCAN_FILE, Uri.fromFile(t.file)));
        } catch (Exception e) { }
    }

    private void tick(Task t, boolean force) {
        long now = System.currentTimeMillis();
        if (force || now - t.lastRep > 900) { t.lastRep = now; report(t); }
        if (force || now - t.lastNote > 2000) { t.lastNote = now; refreshNote(); }
    }

    private void runTask(Task t) {
        boolean ok = false;
        try {
            t.st = "run"; tick(t, true);
            String[] U = uas();
            int ui = 0, net = 0;
            while (true) {
                if (t.cancel) throw new HttpFail(9003);
                try {
                    HttpURLConnection c = open(t.url, U[ui], t.done);
                    String ct = String.valueOf(c.getContentType()).toLowerCase(Locale.ROOT);
                    String fu = c.getURL().toString().toLowerCase(Locale.ROOT);
                    if (ct.contains("mpegurl") || (fu.contains(".m3u8") && !ct.startsWith("video/"))) {
                        byte[] pl = readAll(c, 4 * 1024 * 1024);
                        c.disconnect();
                        try { hls(t, c.getURL(), new String(pl, "UTF-8"), U[ui]); }
                        catch (HttpFail h) { throw new Fatal(h.code); }
                        catch (Fatal f) { throw f; }
                        catch (Exception e) { throw new Fatal(1004); }
                        ok = true;
                        break;
                    }
                    boolean partial = c.getResponseCode() == 206;
                    if (t.done > 0 && !partial) { t.done = 0; out(t, true); } // sunucu devam etmeyi desteklemiyor: baştan
                    long len = c.getContentLengthLong();
                    if (!partial || t.total <= 0) t.total = len > 0 ? t.done + len : -1;
                    OutputStream os = out(t, false);
                    InputStream in = c.getInputStream();
                    byte[] buf = new byte[131072]; int n;
                    long sw = System.currentTimeMillis(), sb = t.done;
                    t.st = "run";
                    while ((n = in.read(buf)) > 0) {
                        if (t.cancel) { in.close(); c.disconnect(); throw new HttpFail(9003); }
                        os.write(buf, 0, n);
                        t.done += n;
                        net = 0;
                        long now = System.currentTimeMillis();
                        if (now - sw >= 1000) { t.speed = (t.done - sb) * 1000 / (now - sw); sw = now; sb = t.done; }
                        t.pct = t.total > 0 ? (int) Math.min(100, t.done * 100 / t.total) : -1;
                        tick(t, false);
                    }
                    in.close(); c.disconnect();
                    if (t.total > 0 && t.done < t.total) throw new IOException("eksik");
                    if (t.done < 1024) throw new HttpFail(1002);
                    ok = true;
                    break;
                } catch (HttpFail h) {
                    if (h.code == 9003 || h.code == 1007 || h.code == 1001) throw h;
                    if (h.code == 416 && t.total > 0 && t.done >= t.total) { ok = true; break; }
                    // sağlayıcı bu kimliği reddetti: başka oynatıcı kimliğiyle dene
                    if (ui < U.length - 1 && t.done == 0) { ui++; continue; }
                    if (++net > 4) throw h;
                    t.st = "pause"; t.reason = String.valueOf(h.code); tick(t, true);
                    sleep(3000L * net);
                } catch (IOException e) {
                    if (t.cancel) throw new HttpFail(9003);
                    if (++net > 8) throw e;
                    t.st = "pause"; t.reason = "kesildi"; tick(t, true);
                    sleep(Math.min(30000L, 2000L * net));
                }
            }
        } catch (HttpFail h) {
            t.reason = String.valueOf(h.code);
        } catch (Fatal f) {
            t.reason = String.valueOf(f.code);
        } catch (Throwable e) {
            t.reason = e instanceof IOException ? "kesildi" : String.valueOf(e.getMessage());
        }
        finish(t, ok);
        t.st = ok ? "done" : "fail";
        if (ok) { t.pct = 100; t.reason = ""; }
        if (t.cancel) t.reason = "9003";
        tick(t, true);
        if (!t.cancel) finalNote(t);
        TASKS.remove(t.tag);
        checkIdleUi();
    }

    private void checkIdleUi() {
        new android.os.Handler(getMainLooper()).post(new Runnable() { @Override public void run() { checkIdle(); } });
    }

    private static void sleep(long ms) { try { Thread.sleep(ms); } catch (Exception e) { } }

    private static String attr(String line, String k) {
        java.util.regex.Matcher m = java.util.regex.Pattern.compile(k + "=(\"[^\"]*\"|[^,]*)").matcher(line);
        if (!m.find()) return null;
        String v = m.group(1);
        return v.startsWith("\"") ? v.substring(1, v.length() - 1) : v;
    }

    private static byte[] hex(String s) {
        s = s.replaceFirst("^0[xX]", "");
        while (s.length() < 32) s = "0" + s;
        byte[] b = new byte[16];
        for (int i = 0; i < 16; i++) b[i] = (byte) Integer.parseInt(s.substring(s.length() - 32 + i * 2, s.length() - 30 + i * 2), 16);
        return b;
    }

    // HLS: en iyi kaliteyi seçer, parçaları sırayla indirip tek .ts dosyasında birleştirir (AES-128 destekli)
    private void hls(Task t, URL base, String pl, String ua) throws Exception {
        if (pl.contains("#EXT-X-STREAM-INF")) {
            String[] L = pl.split("\r?\n"); long bw = -1; String best = null;
            for (int i = 0; i < L.length; i++) {
                if (L[i].startsWith("#EXT-X-STREAM-INF")) {
                    String b = attr(L[i], "BANDWIDTH"); long v = 0;
                    try { v = Long.parseLong(b.trim()); } catch (Exception e) { }
                    for (int j = i + 1; j < L.length; j++) {
                        String s = L[j].trim();
                        if (s.length() > 0 && !s.startsWith("#")) { if (v > bw) { bw = v; best = s; } break; }
                    }
                }
            }
            if (best == null) throw new HttpFail(1002);
            URL nu = new URL(base, best);
            HttpURLConnection c = open(nu.toString(), ua, 0);
            pl = new String(readAll(c, 4 * 1024 * 1024), "UTF-8");
            base = c.getURL(); c.disconnect();
        }
        if (!pl.contains("#EXT-X-ENDLIST")) throw new HttpFail(1010); // canlı yayın indirilemez
        List<String> segs = new ArrayList<>(); List<String[]> keys = new ArrayList<>(); List<Long> seqs = new ArrayList<>();
        String[] key = null; String map = null; long seq = 0;
        for (String raw : pl.split("\r?\n")) {
            String s = raw.trim();
            if (s.startsWith("#EXT-X-MEDIA-SEQUENCE:")) { try { seq = Long.parseLong(s.substring(22).trim()); } catch (Exception e) { } }
            else if (s.startsWith("#EXT-X-KEY")) {
                String m = attr(s, "METHOD");
                if (m == null || m.equals("NONE")) key = null;
                else if (m.equals("AES-128")) key = new String[]{ new URL(base, attr(s, "URI")).toString(), attr(s, "IV") };
                else throw new HttpFail(1011); // DRM: indirilemez
            } else if (s.startsWith("#EXT-X-MAP")) { String m = attr(s, "URI"); if (m != null) map = new URL(base, m).toString(); }
            else if (s.length() > 0 && !s.startsWith("#")) { segs.add(new URL(base, s).toString()); keys.add(key); seqs.add(seq++); }
        }
        if (segs.isEmpty()) throw new HttpFail(1002);
        String nm = t.name.replaceAll("\\.[A-Za-z0-9]{2,4}$", "");
        t.name = nm + (map != null ? ".mp4" : ".ts");
        OutputStream os = out(t, false);
        if (map != null) os.write(fetch(map, ua, t));
        java.util.HashMap<String, byte[]> kc = new java.util.HashMap<>();
        long sw = System.currentTimeMillis(), sb = 0;
        for (int i = 0; i < segs.size(); i++) {
            if (t.cancel) throw new HttpFail(9003);
            byte[] d = fetch(segs.get(i), ua, t);
            String[] k = keys.get(i);
            if (k != null) {
                byte[] kb = kc.get(k[0]);
                if (kb == null) { kb = fetch(k[0], ua, t); kc.put(k[0], kb); }
                byte[] iv;
                if (k[1] != null) iv = hex(k[1]);
                else { iv = new byte[16]; long q = seqs.get(i); for (int j = 15; j >= 8; j--) { iv[j] = (byte) (q & 0xff); q >>= 8; } }
                Cipher ci = Cipher.getInstance("AES/CBC/PKCS5Padding");
                ci.init(Cipher.DECRYPT_MODE, new SecretKeySpec(kb, "AES"), new IvParameterSpec(iv));
                d = ci.doFinal(d);
            }
            os.write(d);
            t.done += d.length;
            t.pct = (int) ((i + 1) * 100L / segs.size());
            long now = System.currentTimeMillis();
            if (now - sw >= 1000) { t.speed = (t.done - sb) * 1000 / (now - sw); sw = now; sb = t.done; }
            t.st = "run";
            tick(t, false);
        }
    }

    private byte[] fetch(String u, String ua, Task t) throws Exception {
        for (int a = 0; ; a++) {
            if (t.cancel) throw new HttpFail(9003);
            try {
                HttpURLConnection c = open(u, ua, 0);
                byte[] b = readAll(c, 256 * 1024 * 1024);
                c.disconnect();
                return b;
            } catch (HttpFail h) {
                if (a >= 3 || (h.code >= 400 && h.code < 500 && h.code != 429)) throw h;
            } catch (IOException e) {
                if (a >= 6) throw e;
                t.st = "pause"; t.reason = "kesildi"; tick(t, true);
            }
            sleep(1500L * (a + 1));
        }
    }
}
EEOF
cat > desktop/package.json <<'EEOF'
{
  "name": "ee-tv",
  "version": "1.0.0",
  "description": "EE TV - IPTV oynatıcı",
  "main": "main.js",
  "author": "EE",
  "scripts": { "start": "electron .", "dist": "electron-builder --win portable nsis --publish never" },
  "devDependencies": { "electron": "^33.2.0", "electron-builder": "^25.1.8" },
  "build": {
    "appId": "com.eetv.app",
    "productName": "EE TV",
    "files": ["main.js", "preload.js", "index.html", "hls.min.js", "mpegts.js", "fonts/**", "build/icon.png"],
    "win": { "target": ["portable", "nsis"], "icon": "build/icon.png" },
    "portable": { "artifactName": "EE-TV.exe" },
    "nsis": { "oneClick": false, "allowToChangeInstallationDirectory": true, "artifactName": "EE-TV-Setup.exe" }
  }
}
EEOF
cat > desktop/main.js <<'EEOF'
const { app, BrowserWindow, Menu, shell, ipcMain, session, net } = require('electron');
const fs = require('fs'), path = require('path'), https = require('https'), http = require('http'), crypto = require('crypto');
const { spawn } = require('child_process');

app.commandLine.appendSwitch('enable-blink-features', 'AudioVideoTracks'); // dublaj (ses izi) seçimi
app.commandLine.appendSwitch('autoplay-policy', 'no-user-gesture-required');
// akıcılık: ekran kartı hızlandırma, arka planda yavaşlamayı kapat
app.commandLine.appendSwitch('ignore-gpu-blocklist');
app.commandLine.appendSwitch('enable-gpu-rasterization');
app.commandLine.appendSwitch('enable-zero-copy');
app.commandLine.appendSwitch('disable-renderer-backgrounding');
app.commandLine.appendSwitch('disable-background-timer-throttling');

if (!app.requestSingleInstanceLock()) { app.quit(); }

const OPEN_OK = /^https:\/\/(t\.me|telegram\.me|github\.com)\//;     // dışarı açılabilen adresler
const hostOk = (h) => h === 'github.com' || h.endsWith('.githubusercontent.com');
const tmpFile = () => path.join(app.getPath('temp'), process.env.PORTABLE_EXECUTABLE_FILE ? 'EE-TV-update.exe' : 'EE-TV-Setup-update.exe');
const metaFile = () => path.join(app.getPath('userData'), 'update.json');
const build = () => parseInt(app.getVersion().split('.')[1], 10) || 0;

function download(url, dest, onP, hops = 0) {
  return new Promise((resolve, reject) => {
    let u;
    try { u = new URL(url); } catch (e) { return reject(new Error('url')); }
    if (u.protocol !== 'https:' || !hostOk(u.hostname) || hops > 5) return reject(new Error('url'));
    https.get(u, (r) => {
      if (r.statusCode >= 300 && r.statusCode < 400 && r.headers.location) {
        r.resume();
        return download(new URL(r.headers.location, u).href, dest, onP, hops + 1).then(resolve, reject);
      }
      if (r.statusCode !== 200) { r.resume(); return reject(new Error('http')); }
      const total = +r.headers['content-length'] || 0, h = crypto.createHash('sha256');
      let done = 0, last = -20;
      const f = fs.createWriteStream(dest);
      r.on('data', (d) => {
        h.update(d); done += d.length;
        if (total) { const p = Math.floor(done * 100 / total); if (p >= last + 20) { last = p; onP(p); } }
      });
      r.pipe(f);
      f.on('finish', () => f.close(() => resolve(h.digest('hex'))));
      f.on('error', reject); r.on('error', reject);
    }).on('error', reject);
  });
}

ipcMain.on('get-build', (e) => { e.returnValue = build(); });
// Güvenli saklama (Windows: DPAPI üzerinden safeStorage). Aşama A: şifreli kopya, düz metin uygulamada şimdilik korunur
const SECF = () => path.join(app.getPath('userData'), 'sec.json');
const secRead = () => { try { return JSON.parse(fs.readFileSync(SECF(), 'utf8')) || {}; } catch (x) { return {}; } };
const secK = (k) => /^[A-Za-z0-9_:.-]{1,80}$/.test(String(k || ''));
ipcMain.on('sec-put', (e, k, v) => { try { const { safeStorage } = require('electron'); if (!secK(k) || typeof v != 'string' || v.length > 8192 || !safeStorage.isEncryptionAvailable()) { e.returnValue = false; return; } const o = secRead(); o[k] = safeStorage.encryptString(v).toString('base64'); fs.writeFileSync(SECF(), JSON.stringify(o)); e.returnValue = true; } catch (x) { e.returnValue = false; } });
ipcMain.on('sec-get', (e, k) => { try { const { safeStorage } = require('electron'); const o = secRead(); e.returnValue = secK(k) && o[k] ? safeStorage.decryptString(Buffer.from(o[k], 'base64')) : null; } catch (x) { e.returnValue = null; } });
ipcMain.on('sec-del', (e, k) => { try { const o = secRead(); if (secK(k) && o[k]) { delete o[k]; fs.writeFileSync(SECF(), JSON.stringify(o)); } } catch (x) {} e.returnValue = true; });
ipcMain.on('get-portable', (e) => { e.returnValue = !!process.env.PORTABLE_EXECUTABLE_FILE; });
let psb = -1;
ipcMain.on('playing', (e, on) => { const { powerSaveBlocker } = require('electron'); if (on && psb < 0) psb = powerSaveBlocker.start('prevent-display-sleep'); else if (!on && psb >= 0) { powerSaveBlocker.stop(psb); psb = -1; } });
ipcMain.handle('fs-toggle', (e) => { const w = BrowserWindow.fromWebContents(e.sender); if (w) w.setFullScreen(!w.isFullScreen()); return w ? w.isFullScreen() : false; });

// ---- içerik indirme (İndirilenler/EE TV)
const safeName = (n) => String(n || 'EE-TV').replace(/[\\/:*?"<>|\x00-\x1f]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, 120) || 'EE-TV';
const dlDir = () => { const d = path.join(app.getPath('downloads'), 'EE TV'); fs.mkdirSync(d, { recursive: true }); return d; };
const uniq = (dir, n) => {
  let p = path.join(dir, n), i = 1; const x = path.extname(n), b = path.basename(n, x);
  while (fs.existsSync(p)) p = path.join(dir, b + ' (' + (i++) + ')' + x);
  return p;
};
let pendingDl = [];
ipcMain.handle('save-url', (e, u, name, tag) => {
  try {
    const U = new URL(String(u));
    if (U.protocol !== 'http:' && U.protocol !== 'https:') return false;
    pendingDl.push({ n: safeName(name), tag: String(tag || '').replace(/[^\w-]/g, '') });
    e.sender.downloadURL(U.href);
    return true;
  } catch (x) { return false; }
});
// ---- EE TV indirici: yönlendirme izler, kopunca kaldığı yerden sürer, reddedilince farklı kimlikle dener, m3u8 akışını birleştirir
const UAS = () => [session.defaultSession.getUserAgent().replace(/\s*Electron\/\S+/, '').replace(/\s*ee-tv\/\S+/i, ''), 'VLC/3.0.20 LibVLC/3.0.20', 'Lavf/60.16.100', 'okhttp/4.12.0'];
const DLS = new Map();
class HttpErr extends Error { constructor(c) { super('HTTP ' + c); this.code = c; } }
function hget(url, ua, from, t, hops = 0) {
  return new Promise((resolve, reject) => {
    let u; try { u = new URL(url); } catch (e) { return reject(new HttpErr(1002)); }
    if (u.protocol !== 'http:' && u.protocol !== 'https:') return reject(new HttpErr(1002));
    if (hops > 10) return reject(new HttpErr(1005));
    const h = { 'User-Agent': ua, Accept: '*/*', 'Accept-Encoding': 'identity', Connection: 'keep-alive' };
    if (from > 0) h.Range = 'bytes=' + from + '-';
    const rq = (u.protocol === 'https:' ? https : http).get(u, { headers: h, timeout: 45000 }, (r) => {
      if (r.statusCode >= 300 && r.statusCode < 400 && r.headers.location) { r.resume(); return hget(new URL(r.headers.location, u).href, ua, from, t, hops + 1).then(resolve, reject); }
      if (r.statusCode >= 400) { r.resume(); return reject(new HttpErr(r.statusCode)); }
      r.finalUrl = u.href; resolve(r);
    });
    rq.on('timeout', () => rq.destroy(new Error('zaman aşımı')));
    rq.on('error', reject);
    if (t) t.req = rq;
  });
}
const readBody = (r, max) => new Promise((res, rej) => { const a = []; let n = 0; r.on('data', (d) => { n += d.length; if (n > max) { r.destroy(); rej(new HttpErr(1002)); } else a.push(d); }); r.on('end', () => res(Buffer.concat(a))); r.on('error', rej); });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
function dlSend(t) { try { if (!t.wc.isDestroyed()) t.wc.send('dl-progress', { tag: t.tag, st: t.st, pct: t.pct, reason: t.reason || '', bytes: t.done, total: t.total, speed: t.speed, path: t.final || '' }); } catch (x) {} }
function tick(t, force) { const now = Date.now(); if (force || now - (t.lr || 0) > 900) { t.lr = now; dlSend(t); } }
const attr = (l, k) => { const m = new RegExp(k + '=("[^"]*"|[^,]*)').exec(l); return m ? m[1].replace(/^"|"$/g, '') : null; };
async function fetchBuf(url, ua, t) {
  for (let a = 0; ; a++) {
    if (t.cancel) throw new HttpErr(9003);
    try { const r = await hget(url, ua, 0, t); return await readBody(r, 256 * 1024 * 1024); }
    catch (e) { const hc = typeof e.code === 'number' ? e.code : 0; if (t.cancel) throw new HttpErr(9003); if (hc >= 400 && hc < 500 && hc !== 429) throw e; if (a >= 6) throw e; t.st = 'pause'; t.reason = 'kesildi'; tick(t, true); await sleep(1500 * (a + 1)); }
  }
}
async function dlHls(t, base, pl, ua) {
  if (/#EXT-X-STREAM-INF/.test(pl)) {
    const L = pl.split(/\r?\n/); let bw = -1, best = null;
    L.forEach((l, i) => { if (l.startsWith('#EXT-X-STREAM-INF')) { const v = +attr(l, 'BANDWIDTH') || 0; for (let j = i + 1; j < L.length; j++) { const s = L[j].trim(); if (s && s[0] !== '#') { if (v > bw) { bw = v; best = s; } break; } } } });
    if (!best) throw new HttpErr(1002);
    const r = await hget(new URL(best, base).href, ua, 0, t); base = r.finalUrl; pl = (await readBody(r, 4194304)).toString('utf8');
  }
  if (!/#EXT-X-ENDLIST/.test(pl)) throw new HttpErr(1010);
  const segs = []; let key = null, map = null, seq = 0;
  for (const raw of pl.split(/\r?\n/)) {
    const s = raw.trim();
    if (s.startsWith('#EXT-X-MEDIA-SEQUENCE:')) seq = parseInt(s.slice(22), 10) || 0;
    else if (s.startsWith('#EXT-X-KEY')) { const m = attr(s, 'METHOD'); if (!m || m === 'NONE') key = null; else if (m === 'AES-128') key = { u: new URL(attr(s, 'URI'), base).href, iv: attr(s, 'IV') }; else throw new HttpErr(1011); }
    else if (s.startsWith('#EXT-X-MAP')) { const m = attr(s, 'URI'); if (m) map = new URL(m, base).href; }
    else if (s && s[0] !== '#') segs.push({ u: new URL(s, base).href, key, seq: seq++ });
  }
  if (!segs.length) throw new HttpErr(1002);
  t.name = t.name.replace(/\.[A-Za-z0-9]{2,4}$/, '') + (map ? '.mp4' : '.ts');
  const out = fs.openSync(t.part, 'w'), kc = {};
  try {
    if (map) fs.writeSync(out, await fetchBuf(map, ua, t));
    let sw = Date.now(), sb = 0;
    for (let i = 0; i < segs.length; i++) {
      if (t.cancel) throw new HttpErr(9003);
      const g = segs[i]; let d = await fetchBuf(g.u, ua, t);
      if (g.key) {
        const kb = kc[g.key.u] || (kc[g.key.u] = await fetchBuf(g.key.u, ua, t));
        let iv; if (g.key.iv) iv = Buffer.from(g.key.iv.replace(/^0x/i, '').padStart(32, '0'), 'hex'); else { iv = Buffer.alloc(16); iv.writeBigUInt64BE(BigInt(g.seq), 8); }
        const dc = crypto.createDecipheriv('aes-128-cbc', kb, iv); d = Buffer.concat([dc.update(d), dc.final()]);
      }
      fs.writeSync(out, d); t.done += d.length; t.pct = Math.floor((i + 1) * 100 / segs.length); t.st = 'run';
      const now = Date.now(); if (now - sw >= 1000) { t.speed = Math.round((t.done - sb) * 1000 / (now - sw)); sw = now; sb = t.done; }
      tick(t);
    }
  } finally { fs.closeSync(out); }
}
async function dlRun(t) {
  let ok = false;
  try {
    t.st = 'run'; tick(t, true);
    const U = UAS(); let ui = 0, net = 0;
    for (;;) {
      if (t.cancel) throw new HttpErr(9003);
      try {
        const r = await hget(t.url, U[ui], t.done, t);
        const ct = String(r.headers['content-type'] || '').toLowerCase();
        if (/mpegurl/.test(ct) || (/\.m3u8(\?|$)/i.test(r.finalUrl) && !/^video\//.test(ct))) {
          const pl = (await readBody(r, 4194304)).toString('utf8');
          t.hls = true; await dlHls(t, r.finalUrl, pl, U[ui]); ok = true; break;
        }
        const partial = r.statusCode === 206;
        if (t.done > 0 && !partial) t.done = 0;
        const len = +r.headers['content-length'] || 0;
        if (!partial || t.total <= 0) t.total = len ? t.done + len : -1;
        await new Promise((res, rej) => {
          const f = fs.createWriteStream(t.part, { flags: t.done > 0 ? 'a' : 'w' });
          let err = null, sw = Date.now(), sb = t.done;
          const stop = (e) => { if (err) return; err = e; try { r.unpipe(f); r.destroy(); } catch (x) {} f.end(); };
          r.on('data', (d) => {
            if (t.cancel) return stop(new HttpErr(9003));
            t.done += d.length; net = 0; t.st = 'run';
            const now = Date.now(); if (now - sw >= 1000) { t.speed = Math.round((t.done - sb) * 1000 / (now - sw)); sw = now; sb = t.done; }
            t.pct = t.total > 0 ? Math.min(100, Math.floor(t.done * 100 / t.total)) : -1; tick(t);
          });
          r.on('aborted', () => stop(new Error('kesildi'))); r.on('error', (e) => stop(e || new Error('kesildi')));
          f.on('error', () => { err = err || new HttpErr(1001); rej(err); });
          f.on('close', () => (err ? rej(err) : t.cancel ? rej(new HttpErr(9003)) : res()));
          r.pipe(f);
        });
        if (t.total > 0 && t.done < t.total) throw new Error('eksik');
        if (t.done < 1024) throw new HttpErr(1002);
        ok = true; break;
      } catch (e) {
        const hc = typeof e.code === 'number' ? e.code : 0;
        if (t.cancel || hc === 9003) throw new HttpErr(9003);
        if (t.hls || hc === 1001 || hc === 1010 || hc === 1011) throw e;
        if (hc === 416 && t.total > 0 && t.done >= t.total) { ok = true; break; }
        if (hc && ui < U.length - 1 && t.done === 0) { ui++; continue; }
        if (++net > (hc ? 4 : 8)) throw e;
        t.st = 'pause'; t.reason = hc ? String(hc) : 'kesildi'; tick(t, true);
        await sleep(Math.min(30000, 2000 * net));
      }
    }
  } catch (e) { t.reason = e && typeof e.code === 'number' ? String(e.code) : 'kesildi'; }
  if (ok) {
    try { t.final = uniq(dlDir(), safeName(t.name)); fs.renameSync(t.part, t.final); } catch (e) { ok = false; t.reason = '1001'; }
  }
  if (!ok) { try { fs.unlinkSync(t.part); } catch (e) {} }
  t.st = ok ? 'done' : 'fail'; if (ok) { t.pct = 100; t.reason = ''; } if (t.cancel) t.reason = '9003';
  tick(t, true); DLS.delete(t.tag); dlNext();
}
const dlQueue = [];
function dlNext() { while ([...DLS.values()].filter((x) => x.started).length < 2 && dlQueue.length) { const t = dlQueue.shift(); if (t.cancel) continue; t.started = true; dlRun(t); } }
ipcMain.handle('dl-start', (e, tag, u, name) => {
  try {
    const U = new URL(String(u)); tag = String(tag || '').replace(/[^\w-]/g, '');
    if ((U.protocol !== 'http:' && U.protocol !== 'https:') || !tag || DLS.has(tag)) return false;
    const t = { tag, url: U.href, name: safeName(name), wc: e.sender, st: 'wait', pct: -1, done: 0, total: -1, speed: 0 };
    t.part = path.join(dlDir(), '.' + tag + '.part');
    DLS.set(tag, t); dlQueue.push(t); tick(t, true); dlNext();
    return true;
  } catch (x) { return false; }
});
ipcMain.handle('dl-cancel', (e, tag) => { const t = DLS.get(String(tag)); if (t) { t.cancel = true; try { t.req && t.req.destroy(); } catch (x) {} if (!t.started) { DLS.delete(t.tag); t.st = 'fail'; t.reason = '9003'; tick(t, true); } } });
ipcMain.handle('dl-list', () => [...DLS.values()].map((t) => ({ tag: t.tag, st: t.st, pct: t.pct, bytes: t.done, total: t.total })));
ipcMain.handle('dl-show', (e, p) => { try { if (p && typeof p === 'string' && p.startsWith(dlDir()) && fs.existsSync(p)) shell.showItemInFolder(p); else shell.openPath(dlDir()); } catch (x) {} });
ipcMain.handle('open-ext', (e, u) => { try { const U = new URL(String(u)); if (U.protocol === 'http:' || U.protocol === 'https:') shell.openExternal(U.href); } catch (x) {} });
ipcMain.handle('copy', (e, t) => { try { require('electron').clipboard.writeText(String(t || '')); } catch (x) {} });
// Altyazı servisleri gibi tarayıcı kısıtına (CORS) takılan istekler için yerel HTTP
ipcMain.handle('http', async (e, u, o) => {
  let t;
  try {
    const U = new URL(String(u));
    if (U.protocol !== 'http:' && U.protocol !== 'https:') return { s: 0, err: 'protokol' };
    o = o || {};
    const ac = new AbortController(); t = setTimeout(() => ac.abort(), 25000);
    const h = {};
    Object.entries(o.headers || {}).forEach(([k, v]) => { if (typeof v === 'string' && /^[\w-]{1,60}$/.test(k)) h[k] = v; });
    const post = o.method === 'POST';
    const r = await net.fetch(U.href, { method: post ? 'POST' : 'GET', headers: h, body: post ? String(o.body || '') : undefined, signal: ac.signal, redirect: 'follow' });
    const b = Buffer.from(await r.arrayBuffer());
    if (b.length > 12 * 1024 * 1024) return { s: 0, err: 'yanıt çok büyük' };
    return { s: r.status, b: b.toString('base64') };
  } catch (x) { return { s: 0, err: String((x && x.message) || x) }; }
  finally { clearTimeout(t); }
});
ipcMain.handle('save-text', (e, name, text) => {
  try {
    if (typeof text !== 'string' || text.length > 8000000) return false;
    fs.writeFileSync(uniq(dlDir(), safeName(name)), text, 'utf8');
    return true;
  } catch (x) { return false; }
});
ipcMain.handle('open-url', (e, u) => { if (typeof u === 'string' && OPEN_OK.test(u)) shell.openExternal(u); });
ipcMain.handle('upd-dl', async (e, url, sha, ver) => {
  try {
    if (!/^[0-9a-f]{64}$/i.test(String(sha || '')) || !/^https:\/\/github\.com\/.+\/releases\/download\//.test(String(url || ''))) return false;
    const dest = tmpFile();
    const hex = await download(url, dest, (p) => e.sender.send('upd-progress', p));
    if (hex.toLowerCase() !== String(sha).toLowerCase() || fs.statSync(dest).size < 1000000) { fs.unlinkSync(dest); return false; }
    fs.writeFileSync(metaFile(), JSON.stringify({ ver: Number(ver) }));
    return true;
  } catch (x) { return false; }
});
ipcMain.handle('upd-pending', () => {
  try {
    const m = JSON.parse(fs.readFileSync(metaFile(), 'utf8'));
    if (!fs.existsSync(tmpFile())) return 0;
    if (m.ver <= build()) { fs.unlinkSync(tmpFile()); return 0; }
    return m.ver;
  } catch (x) { return 0; }
});
ipcMain.handle('upd-install', () => {
  const src = tmpFile();
  if (!fs.existsSync(src)) return false;
  const target = process.env.PORTABLE_EXECUTABLE_FILE; // portable exe'nin kendi yolu
  if (target) {
    // uygulama kapandıktan sonra eski exe'nin yerine yenisini koy ve başlat
    const cmd = 'ping -n 4 127.0.0.1 >nul & move /y "' + src + '" "' + target + '" & start "" "' + target + '"';
    spawn('cmd.exe', ['/d', '/s', '/c', '"' + cmd + '"'], { detached: true, stdio: 'ignore', windowsHide: true, windowsVerbatimArguments: true }).unref();
    setTimeout(() => app.quit(), 300);
  } else {
    // kurulumlu sürüm: indirilen kurulum dosyası sessizce çalışır, bitince uygulama yeniden açılır
    spawn(src, ['/S', '--updated', '--force-run'], { detached: true, stdio: 'ignore' }).unref();
    setTimeout(() => app.quit(), 500);
  }
  return true;
});

function createWindow() {
  Menu.setApplicationMenu(null);
  const win = new BrowserWindow({
    width: 1366, height: 820, minWidth: 900, minHeight: 560, title: 'EE TV',
    backgroundColor: '#090b10', autoHideMenuBar: true, show: false,
    icon: path.join(__dirname, 'build', 'icon.png'),
    webPreferences: {
      webSecurity: false,            // IPTV sunucularına CORS engeli olmadan erişim (yalnızca yerel sayfa yüklenir)
      contextIsolation: true, sandbox: true, nodeIntegration: false,
      backgroundThrottling: false, spellcheck: false,
      preload: path.join(__dirname, 'preload.js')
    }
  });
  // güvenlik: başka adrese gezinme ve yeni pencere engellenir
  win.webContents.on('will-navigate', (e) => e.preventDefault());
  win.webContents.setWindowOpenHandler(({ url }) => { if (OPEN_OK.test(url)) shell.openExternal(url); return { action: 'deny' }; });
  win.webContents.on('before-input-event', (e, i) => {
    if (i.type === 'keyDown' && i.key === 'F11') { win.setFullScreen(!win.isFullScreen()); e.preventDefault(); }
  });
  win.webContents.session.on('will-download', (ev, item, wc) => {
    if (!pendingDl.length) { ev.preventDefault(); return; }   // yalnızca uygulamanın başlattığı indirmeler
    const pd = pendingDl.shift(), send = (st, pct, reason) => { try { wc.send('dl-progress', { tag: pd.tag, st, pct, reason: reason || '', bytes: item.getReceivedBytes(), total: item.getTotalBytes(), path: item.getSavePath() }); } catch (x) {} };
    item.setSavePath(uniq(dlDir(), pd.n));
    let last = -10;
    send('run', 0);
    item.on('updated', (e2, state) => {
      if (state === 'interrupted') { send('pause', last, 'kesildi'); return; }
      const t = item.getTotalBytes();
      const p = t > 0 ? Math.floor(item.getReceivedBytes() * 100 / t) : -1;
      if (p === -1 || p >= last + 2) { last = p; send('run', p); }
    });
    item.once('done', (e2, st) => send(st === 'completed' ? 'done' : 'fail', st === 'completed' ? 100 : last, st));
  });
  win.once('ready-to-show', () => { win.maximize(); win.show(); });
  win.on('leave-full-screen', () => { try { win.webContents.send('fs-left'); } catch (x) {} });   // beyaz/boş pencere görünmeden, hazır olunca aç
  setTimeout(() => { if (!win.isDestroyed() && !win.isVisible()) win.show(); }, 4000);
  win.loadFile('index.html');
}

app.whenReady().then(() => {
  // yalnızca tam ekran izni verilir (video tam ekranı); diğer tüm izinler kapalı
  session.defaultSession.setPermissionRequestHandler((wc, perm, cb) => cb(perm === 'fullscreen'));
  session.defaultSession.setPermissionCheckHandler((wc, perm) => perm === 'fullscreen');
  createWindow();
});
app.on('web-contents-created', (e, c) => c.on('will-attach-webview', (ev) => ev.preventDefault()));
app.on('window-all-closed', () => app.quit());
app.on('before-quit', () => { for (const t of DLS.values()) { t.cancel = true; try { t.req && t.req.destroy(); } catch (x) {} try { fs.unlinkSync(t.part); } catch (x) {} } });
EEOF
cat > desktop/preload.js <<'EEOF'
const { contextBridge, ipcRenderer } = require('electron');
const build = ipcRenderer.sendSync('get-build');
const portable = ipcRenderer.sendSync('get-portable');
contextBridge.exposeInMainWorld('EEDesktop', {
  build, portable,
  saveUrl: (u, n, tag) => ipcRenderer.invoke('save-url', u, n, tag),
  dlStart: (tag, u, n) => ipcRenderer.invoke('dl-start', tag, u, n),
  dlCancel: (tag) => ipcRenderer.invoke('dl-cancel', tag),
  dlList: () => ipcRenderer.invoke('dl-list'),
  dlShow: (p) => ipcRenderer.invoke('dl-show', p),
  openExt: (u) => ipcRenderer.invoke('open-ext', u),
  copy: (t) => ipcRenderer.invoke('copy', t),
  fs: () => ipcRenderer.invoke('fs-toggle'),
  playing: (on) => ipcRenderer.send('playing', !!on),
  http: (u, o) => ipcRenderer.invoke('http', u, o),
  saveText: (n, t) => ipcRenderer.invoke('save-text', n, t),
  onDl: (cb) => ipcRenderer.on('dl-progress', (e, p) => cb(p)),
  openUrl: (u) => ipcRenderer.invoke('open-url', u),
  download: (url, sha, ver) => ipcRenderer.invoke('upd-dl', url, sha, ver),
  install: () => ipcRenderer.invoke('upd-install'),
  pending: () => ipcRenderer.invoke('upd-pending'),
  onProgress: (cb) => ipcRenderer.on('upd-progress', (e, p) => cb(p)),
  secPut: (k, v) => ipcRenderer.sendSync('sec-put', k, v),
  secGet: (k) => ipcRenderer.sendSync('sec-get', k),
  secDel: (k) => ipcRenderer.sendSync('sec-del', k)
});
EEOF
base64 -d > app/src/main/res/drawable-nodpi/ic_fg.png <<'EEOF'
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
mtjZOyYyPQ6jeTR3/jahYad3/uZ1mq9vP39qvP42mFUcb13/yHhKtWjQ+Lb6+gvcP6uByhzmNc6M
t39/zOt/ANL9yGses/kyzgpcwIglwn/82/cd+cwph39CIT8ukCOt/W7e6dLnRZ/XSvm85BZNeN7p
p2/+3N89XG7hbMAFjFhSPPAV114IpB+ByPcBOPVAaF5YTNPaV82ryQBHrssU83Kvs4+a1zzmtQKa
FxQ3QOSFG93RX3nlpadcy6efCxixInjw6645W2+Rpyn0ByE4kz4val4r5PO6HtDfOKaHn/8vl8ln
+LRzASNWFF/+jx84c+PQ4Sd16J6mms47EeblNS/jQ7Oay6LVblvYeR8IzctoQCeseW2Ree2L5jUx
Xmleu3n9PaP9OER+9STd/K1/ukyu59PNBYxYJ1b2zx/+iiTpuyBymQBnAvR50ed10H1euB7A/0In
f3D5pYdey6eYCxix5njoK6466RY98qiE9DCR7itV08X0edHndWA0r6Qf6ERem1RfvnnD4b945XfL
zXxqCS5gRBMPefVHb3fsqH6VAl+popcA8sWiej41L/q8dlvzAvSjQPc+VfxrB32d6uHLL79MPsmn
kuACRmz/uPF115wstxy6+Lgev1ggdwFwIRLOgeBcqJwLwTlQPY8+L/q8JnxeHxORTyjwcYF8QlU/
LsC1ULlSFFcexeH3/8tlchOfNoIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIg
CIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIg
CIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIg
CIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIg
CIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIg
CIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIg
CIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIg
CIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIgCIIg
CIIgCIIgCIIgCIIgCIIgCIIgCIJYa/z/2UsMhFcCs+oAAAAASUVORK5CYII=
EEOF
base64 -d > app/src/main/res/drawable-xhdpi/banner.png <<'EEOF'
iVBORw0KGgoAAAANSUhEUgAAAoAAAAFoCAMAAADw7LpjAAADAFBMVEUICxA5t+zu8fYGEhpR2NY2
ydk01M1Ox+U8rfY3weFa0eFX4NFHzNxCvepUVlsqiKsvmK8zpbAVREnDxssecnImeIuIi5Fg1OEj
ankohpNg2dwQJjEkJSoyqM4cS2oiaooMGiUdZXsUN0iVmJ0cWG2lp6wvk5gxlso1tNMfZoE6O0Aq
ealMTlS6vMEfc4UkcXdLudAVNDsiVG9JxrcxichHtawkWFc4neVHp7NFmaksR04pbqFCpJkULkMa
UV0uMTYjXIUoYlwxhX08oZVbXmNAjJhFpsZsbnOtsLQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAADZLKUJAAABAHRSTlP+////////////////////////////////////////////
////////////////////////////////////////////////////AAAAAAAAAAAAAAAAAAAAAAAA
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
/g9tLFtuz+nJKwAAAABJRU5ErkJggg==
EEOF
base64 -d > desktop/build/icon.png <<'EEOF'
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
EEOF
cp index.html app/src/main/assets/index.html
cp index.html desktop/index.html
mkdir -p app/src/main/assets/fonts desktop/fonts && cp fonts/*.woff2 app/src/main/assets/fonts/ 2>/dev/null && cp fonts/*.woff2 desktop/fonts/ 2>/dev/null || true
esc() { printf '%s' "$1" | sed 's/[&|\\]/\\&/g'; }
R_URL=$(esc "${REPORT_URL:-}"); P_URL=$(esc "${PROXY_URL:-}")
sed -i "s|__REPO__|${GITHUB_REPOSITORY:-}|g;s|__TELEGRAM__|${TELEGRAM:-}|g;s|__BUILD__|${GITHUB_RUN_NUMBER:-0}|g;s|__REPORT__|${R_URL}|g;s|__PROXY__|${P_URL}|g" app/src/main/assets/index.html desktop/index.html
sed -i "s|\"version\": \"1.0.0\"|\"version\": \"1.${GITHUB_RUN_NUMBER:-0}.0\"|" desktop/package.json
curl -fsSL https://cdnjs.cloudflare.com/ajax/libs/hls.js/1.5.17/hls.min.js -o app/src/main/assets/hls.min.js || echo "hls.js indirilemedi, internetten yuklenecek"
cp app/src/main/assets/hls.min.js desktop/hls.min.js 2>/dev/null || true
curl -fsSL https://cdn.jsdelivr.net/npm/mpegts.js@1.8.0/dist/mpegts.js -o app/src/main/assets/mpegts.js || curl -fsSL https://unpkg.com/mpegts.js@1.8.0/dist/mpegts.js -o app/src/main/assets/mpegts.js || echo "mpegts.js indirilemedi, internetten yuklenecek"
cp app/src/main/assets/mpegts.js desktop/mpegts.js 2>/dev/null || true

