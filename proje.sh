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
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        w = new WebView(this);
        w.setBackgroundColor(0xFF090B10);
        w.setOverScrollMode(View.OVER_SCROLL_NEVER);
        setContentView(w);
        WebSettings s = w.getSettings();
        s.setJavaScriptEnabled(true);
        ua = s.getUserAgentString();
        DlService.webUa = ua;
        inst = this;
        s.setDomStorageEnabled(true);
        s.setDatabaseEnabled(true);
        s.setMediaPlaybackRequiresUserGesture(false);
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

    class Bridge {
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
    "files": ["main.js", "preload.js", "index.html", "hls.min.js", "build/icon.png"],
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
ipcMain.on('get-portable', (e) => { e.returnValue = !!process.env.PORTABLE_EXECUTABLE_FILE; });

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
  win.once('ready-to-show', () => win.show());   // beyaz/boş pencere görünmeden, hazır olunca aç
  setTimeout(() => { if (!win.isDestroyed() && !win.isVisible()) win.show(); }, 4000);
  win.loadFile('index.html');
}

app.whenReady().then(() => {
  session.defaultSession.setPermissionRequestHandler((wc, perm, cb) => cb(false));
  session.defaultSession.setPermissionCheckHandler(() => false);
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
  http: (u, o) => ipcRenderer.invoke('http', u, o),
  saveText: (n, t) => ipcRenderer.invoke('save-text', n, t),
  onDl: (cb) => ipcRenderer.on('dl-progress', (e, p) => cb(p)),
  openUrl: (u) => ipcRenderer.invoke('open-url', u),
  download: (url, sha, ver) => ipcRenderer.invoke('upd-dl', url, sha, ver),
  install: () => ipcRenderer.invoke('upd-install'),
  pending: () => ipcRenderer.invoke('upd-pending'),
  onProgress: (cb) => ipcRenderer.on('upd-progress', (e, p) => cb(p))
});
EEOF
base64 -d > app/src/main/res/drawable-nodpi/ic_fg.png <<'EEOF'
iVBORw0KGgoAAAANSUhEUgAAAbAAAAGwCAYAAADITjAqAAAEKklEQVR42u3dAQ3DIBRFUf5SITjAAtJaZ1jAAU6YiLVsLOdIeD/h
psmSpQQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAADAPwkT7K2M
Nq2w3NVzPd3VXfmulwkAEDAAEDAAEDAABAwABAwABAwAAQMAAQMAAQMAAQNAwABAwABAwAAQMAAQMAAQMAAEDAAEDAAEDAAEDAAB
AwABAwABA0DAAEDAAEDAABAwABAwAHjKYQLu1nMNK7gr+AIDAAEDQMAAQMAAQMAAEDAAEDAAEDAABAwABAwABAwABAwAAQMAAQMA
AQNAwABAwABAwABAwAAQMAAQMAAQMAAEDAAEDAAEDAABAwABAwABAwABA0DAAGClMMHeymjTCs/ouYa7uiu+wABAwABAwAAQMAAQ
MAAQMAAEDAAEDAAEDAABAwABAwABAwABA0DAAEDAAEDAABAwABAwABAwAAQMAAQMAAQMAAQMAAEDAAEDAAEDQMAAQMAA4DOHCbhb
zzWs4K7gCwwABAwAAQMAAQMAAQNAwABAwABAwAAQMAAQMAAQMAAQMAAEDAAEDAAEDAABAwABAwABAwABA0DAAEDAAEDAABAwABAw
ABAwAAQMAAQMAAQMAAQMAAEDAAEDAAEDQMAA4EeECfZWRptWWO7quZ7u6q74AgMAAQNAwABAwABAwAAQMBMAIGAAIGAAIGAACBgA
CBgACBgAAgYAAgYAAgYAAgaAgAGAgAGAgAEgYAAgYAAgYAAIGAAIGAAIGAAIGAACBgACBgACBgAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAGwjTMAuymjTCmv0XL0NJP8HBuJlbxAwPKbYHQQMjyj2R8AAQMAAQMAAEDBIfs5tfxAw8IjaHQQMjyn2BgAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAIAnvAEzQT4RMmhJPQAAAABJRU5ErkJggg==
EEOF
base64 -d > app/src/main/res/drawable-xhdpi/banner.png <<'EEOF'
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
EEOF
base64 -d > desktop/build/icon.png <<'EEOF'
iVBORw0KGgoAAAANSUhEUgAAAgAAAAIACAYAAAD0eNT6AAAJuElEQVR42u3dMY4aWxCG0eoSESJiD2SshsWxBxJWQ8YaIEKkOHZg
SxaM6b7/OSvw3Gm5vq7bz28qZmm92b6cAjCC5+M+OYX58Usx4AEEggDAsAcQBQIAAx9AEAgADHwAQSAADH0AxIAAMPQBEAMCwNAH
QAwIAIMfACEgAAx9AMSAADD4ARACAsDgB0AICACDHwAhIAAMfgCEgAAw+AEQAv+qDX8AyJsdk18eAORtAyaDHwDyQqANfwDImzGT
XwoA5G0D2vAHgLzZ034BAJA3gyaHDgAVdyXQhj8A5M2mdsAAkDejJocKABV3JdCGPwDkza52gACQN8PawQFA3ixrBwYAeTOtHRQA
5M22dkAAkDfj2sEAQN6sawcCAHkzrx0EAOTNvjb8ASBvBrbhDwB5s7ANfwDIi4A2/AEgLwLa8AeAvAhowx8A8iKgDX8AyIuAdtQA
kKe9/QNA3hagDX8AyIuANvwBIC8CfAMAAOUbAG//ABCwBWjDHwDyIqANfwDIiwDfAABA+QbA2z8ABGwB2vAHgLwIcAUAAOUKwNs/
AARsAWwAAMAGwNs/ACRsAdrwB4C8CHAFAADlCsDbPwAEbAFsAADABsDbPwAkbAFsAADABsDbPwAkbAFsAADABsDbPwAkbAFsAADA
BsDbPwAkbAFsAADABgAAEABl/Q8ANeA1gA0AANgAePsHgIQtgA0AANgAAADRAWD9DwA17DWADQAA2AAAALEBYP0PADX0NYANAADY
AAAAkQFg/Q8ANfw1gA0AANgAAAACAAAYPwDc/wNARXwHYAMAAK4AAAABAACMHQDu/wGgYr4DsAEAAFcAAIAAAAAEAAAwUAD4ABAA
KupDQBsAAHAFAAAIAABAAAAAAgAAEAAAgAAAAGZr8m8AAIANAAAgAAAAAQAACAAAQAAAAAIAABAAAIAAAAAEAAAgAAAAAQAACAAA
QAAAAAIAABAAAIAAAAAEAAAIAABAAAAAAgAAEAAAgAAAAAQAACAAAAABAAAIAABAAAAAAgAAEAAAwNtWjmA5dpezQ+A39+OpbseT
5xPPJzYAAIAAAAAEAAAgAABAAAAAAgAAEAAAgAAAAAQAACAAAAABAAAIAABAAAAAAgAAEAAAgAAAAAQAACAAAAABAAAIAABAAACA
AAAABAAAIAAAAAEAAAgAAEAAAAACAAAQAACAAAAABAAAIAAAAAEAAAgAAEAAAAACAAAQAACAAAAAAQAACAAAQAAAAAIAAFi8lSPg
m677g0PA8wk2AACAAAAABAAAIAAAAAEAAAgAAEAAAAACAAAEAAAgAAAAAQAACAAAQAAAAAIAABAAAIAAAAAEAAAgAAAAAQAACAAA
QAAAAAIAABAAAIAAAAAEAAAIAABAAAAAAgAAEAAAgAAAAAQAACAAAAABAAAIAABAAAAAAgAAEAAAgAAAAAQAACAAAAABAAAIAACg
Vo6Ab9pdzg7hD+7HU92OJwfh+fR8YgMAAAgAAEAAAAACAAAQAACAAAAAAQAACAAAQAAAAAIAABAAAIAAAAAEAAAgAAAAAQAACAAA
QAAAAAIAABAAAIAAAAAEAAAgAAAAAQAAAgAAEAAAgAAAAAQAACAAAAABAAAIAABAAAAAAgAAEAAAgAAAAAQAACAAAAABAAAIAABA
AAAAAgAAqJUj4Juu+4NDwPMJNgAAgAAAAAQAACAAAAABAAAIAABAAAAAAgAABAAAIAAAAAEAAAgAAEAAAAACAAAQAACAAAAABAAA
IAAAAAEAAAgAAEAAAAACAAAQAACAAAAABAAACAAAQAAAAAIAABAAAIAAAAAEAAAgAAAAAQAACAAAQAAAAAIAABAAAIAAAAAEAAAg
AAAAAQAACAAAQAAAgAAAAAQAACAAAAABAAAs1coR8E27y9khvOF+PNXteHIQnk/PJzYAAIAAAAAEAAAgAABAAAAAAgAAEAAAgAAA
AAQAACAAAAABAAAIAABAAAAAAgAAEAAAgAAAAAQAACAAAAABAAAIAABAAACAAAAABAAAIAAAAAEAAAgAAEAAAAACAAAQAACAAAAA
BAAAIAAAAAEAAAgAAEAAAAACAAAQAACAAAAAAQAACAAAQAAAAAIAAFi8ab3ZvhwDANgAAAACAAAQAACAAAAABAAAIAAAAAEAAAgA
AEAAAAACAAAQAACAAAAABAAAIAAAAAEAAAgAABAAAIAAAAAEAAAgAAAAAQAACAAAQAAAAAIAABAAAIAAAAAEAAAgAACAT1o5Aka0
u5wdAh913R8cAjYAYPjjuQIBAP6SxvMFAgAAEAAAgAAAAAQAACAAAAABAAAIAABAAAAAAgAAEAAAgAAAAAQA5f/YBp4vBAD4Sxo8
V0SZ1pvtyzEAgA0AACAAAAABAAAIAABAAAAAAgAAEAAAgAAAAAQAACAAAAABAAAIAABAAAAAAgAA+GsAPB/3yTEAQI7n4z7ZAACA
KwAAQAAAAAIAABAAAIAAAAAEAAAw7wDwbwEAQMX8GwA2AADgCgAAEAAAgAAAAAYMAB8CAkBFfABoAwAArgAAAAEAAGQEgO8AAKCG
v/+3AQAAGwAAQAAAADkB4DsAAKih7/9tAADABgAAiA4A1wAAUMOu/20AAMAGAACIDwDXAABQQ67/bQAAwAYAABAA5RoAAGrA9b8N
AADYANgCAEDC278NAADYAAAAAqBcAwBADbj+twEAABsAWwAASHj7twEAABsAWwAASHj7twEAABsAWwAASHj7twEAABsAWwAASHj7
twEAABsAWwAASHj7f3sDIAIAYHnD3xUAAJQrAFsAAAh4+7cBAAAbAFsAAEh4+//oBkAEAMAyhr8rAAAoVwC2AAAQ8Pb/IxsAEQAA
85+tvZQ/KAAY/jMPAACgcr4BsAUAgGXM0l7qHxwADP8ZXwGIAACY3+z0DQAAlG8AbAEAYPC3//+6ARABADCfWdmj/mAAYPjP6BsA
EQAA35+NnfKDAoDhP4P/CkAEAGD4f28WduoPDgDJM7DTDwAAEmdfOwgAyJt57UAAIG/WtYMBgLwZ1w4IAPJmWzsoAMibae3AACBv
lrWDA4C8GdYOEADyZteihut6s315rAAw+AM2ALYBAJhR4QEgAgAwmyrvCqBcCQBg8GduAGwDADCDwgNABABg9lTeFUC5EgDA4M/c
ANgGAGDGhG8AbAMAMPjDA0AIAGDwV8YVgGsBAMwOGwDbAAAMfgEgBAAw+KMDQAgAkH5N7H5cCAAY/AJACDgFAINfAIgBAAx9ASAE
ADD4BYAYAMDQFwBiAABDXwCIAQAMfQEgCAAw8AWAIADAwBcAogDAsEcAIBAAA54f9Qviu1GMwJVURQAAAABJRU5ErkJggg==
EEOF
cp index.html app/src/main/assets/index.html
cp index.html desktop/index.html
esc() { printf '%s' "$1" | sed 's/[&|\\]/\\&/g'; }
R_URL=$(esc "${REPORT_URL:-}"); P_URL=$(esc "${PROXY_URL:-}")
sed -i "s|__REPO__|${GITHUB_REPOSITORY:-}|g;s|__TELEGRAM__|${TELEGRAM:-}|g;s|__BUILD__|${GITHUB_RUN_NUMBER:-0}|g;s|__REPORT__|${R_URL}|g;s|__PROXY__|${P_URL}|g" app/src/main/assets/index.html desktop/index.html
sed -i "s|\"version\": \"1.0.0\"|\"version\": \"1.${GITHUB_RUN_NUMBER:-0}.0\"|" desktop/package.json
curl -fsSL https://cdnjs.cloudflare.com/ajax/libs/hls.js/1.5.17/hls.min.js -o app/src/main/assets/hls.min.js || echo "hls.js indirilemedi, internetten yuklenecek"
cp app/src/main/assets/hls.min.js desktop/hls.min.js 2>/dev/null || true

