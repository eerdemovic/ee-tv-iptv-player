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
import android.app.PictureInPictureParams;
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
    }

    @Override
    protected void onDestroy() {
        w.destroy();
        super.onDestroy();
    }

    private void js(final String code) {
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
            runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    try {
                        File f = new File(getCacheDir(), "update.apk");
                        if (!f.exists()) { toastLong("Güncelleme dosyası bulunamadı"); return; }
                        if (Build.VERSION.SDK_INT >= 26 && !getPackageManager().canRequestPackageInstalls()) {
                            toastLong("Açılan ekranda EE TV için yüklemeye izin ver, sonra geri dönüp tekrar dokun");
                            startActivity(new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:" + getPackageName())));
                            return;
                        }
                        Uri u = FileProvider.getUriForFile(MainActivity.this, getPackageName() + ".fp", f);
                        Intent i = new Intent(Intent.ACTION_VIEW);
                        i.setDataAndType(u, "application/vnd.android.package-archive");
                        i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_ACTIVITY_NEW_TASK);
                        startActivity(i);
                    } catch (Exception e) {
                        toastLong("Yükleme başlatılamadı");
                    }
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
const fs = require('fs'), path = require('path'), https = require('https'), crypto = require('crypto');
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
    const pd = pendingDl.shift(), send = (st, pct, reason) => { try { wc.send('dl-progress', { tag: pd.tag, st, pct, reason: reason || '', bytes: item.getReceivedBytes() }); } catch (x) {} };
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
EEOF
cat > desktop/preload.js <<'EEOF'
const { contextBridge, ipcRenderer } = require('electron');
const build = ipcRenderer.sendSync('get-build');
const portable = ipcRenderer.sendSync('get-portable');
contextBridge.exposeInMainWorld('EEDesktop', {
  build, portable,
  saveUrl: (u, n, tag) => ipcRenderer.invoke('save-url', u, n, tag),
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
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
EEOF
cp index.html app/src/main/assets/index.html
cp index.html desktop/index.html
esc() { printf '%s' "$1" | sed 's/[&|\\]/\\&/g'; }
R_URL=$(esc "${REPORT_URL:-}"); P_URL=$(esc "${PROXY_URL:-}")
sed -i "s|__REPO__|${GITHUB_REPOSITORY:-}|g;s|__TELEGRAM__|${TELEGRAM:-}|g;s|__BUILD__|${GITHUB_RUN_NUMBER:-0}|g;s|__REPORT__|${R_URL}|g;s|__PROXY__|${P_URL}|g" app/src/main/assets/index.html desktop/index.html
sed -i "s|\"version\": \"1.0.0\"|\"version\": \"1.${GITHUB_RUN_NUMBER:-0}.0\"|" desktop/package.json
curl -fsSL https://cdnjs.cloudflare.com/ajax/libs/hls.js/1.5.17/hls.min.js -o app/src/main/assets/hls.min.js || echo "hls.js indirilemedi, internetten yuklenecek"
cp app/src/main/assets/hls.min.js desktop/hls.min.js 2>/dev/null || true

