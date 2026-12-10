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
        <item name="android:windowBackground">#FF0C0F16</item>
        <item name="android:statusBarColor">#FF0C0F16</item>
        <item name="android:navigationBarColor">#FF0C0F16</item>
    </style>
</resources>
EEOF
cat > app/src/main/res/values/colors.xml <<'EEOF'
<resources>
    <color name="ic_bg">#0C0F16</color>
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
import android.app.UiModeManager;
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
    "nsis": { "oneClick": false, "allowToChangeInstallationDirectory": true }
  }
}
EEOF
cat > desktop/main.js <<'EEOF'
const { app, BrowserWindow, Menu, shell, ipcMain, session } = require('electron');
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
const tmpFile = () => path.join(app.getPath('temp'), 'EE-TV-update.exe');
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
    const dst = path.join(app.getPath('downloads'), 'EE-TV-yeni.exe');
    fs.copyFileSync(src, dst);
    shell.openPath(dst);
    setTimeout(() => app.quit(), 500);
  }
  return true;
});

function createWindow() {
  Menu.setApplicationMenu(null);
  const win = new BrowserWindow({
    width: 1366, height: 820, minWidth: 900, minHeight: 560, title: 'EE TV',
    backgroundColor: '#0c0f16', autoHideMenuBar: true,
    icon: path.join(__dirname, 'build', 'icon.png'),
    webPreferences: {
      webSecurity: false,            // IPTV sunucularına CORS engeli olmadan erişim (yalnızca yerel sayfa yüklenir)
      contextIsolation: true, sandbox: true, nodeIntegration: false,
      backgroundThrottling: false,
      preload: path.join(__dirname, 'preload.js')
    }
  });
  // güvenlik: başka adrese gezinme ve yeni pencere engellenir
  win.webContents.on('will-navigate', (e) => e.preventDefault());
  win.webContents.setWindowOpenHandler(({ url }) => { if (OPEN_OK.test(url)) shell.openExternal(url); return { action: 'deny' }; });
  win.webContents.on('before-input-event', (e, i) => {
    if (i.type === 'keyDown' && i.key === 'F11') { win.setFullScreen(!win.isFullScreen()); e.preventDefault(); }
  });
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
contextBridge.exposeInMainWorld('EEDesktop', {
  build,
  openUrl: (u) => ipcRenderer.invoke('open-url', u),
  download: (url, sha, ver) => ipcRenderer.invoke('upd-dl', url, sha, ver),
  install: () => ipcRenderer.invoke('upd-install'),
  pending: () => ipcRenderer.invoke('upd-pending'),
  onProgress: (cb) => ipcRenderer.on('upd-progress', (e, p) => cb(p))
});
EEOF
base64 -d > app/src/main/res/drawable-nodpi/ic_fg.png <<'EEOF'
iVBORw0KGgoAAAANSUhEUgAAAbAAAAGwCAYAAADITjAqAAAEKklEQVR42u3dgQnDIBRF0f6SAZxLHCrZSZzLDewQTWxMzxnhffASKPT1AgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAOBJwgRr6zUPK0x3pNJ2d3VXfuttAgAEDAAEDAAEDAABAwABAwABA0DAAEDAAEDAAEDAABAwABAwABAwAAQMAAQMAAQMAAEDAAEDAAEDAAEDQMAAQMAAQMAAEDAAEDAAEDAABAwABAwArrKZgLOl0sIK7gq+wABAwAAQMAAQMAAQMAAEDAAEDAAEDAABAwABAwABAwABA0DAAEDAAEDAABAwABAwABAwABAwAAQMAAQMAAQMAAEDAAEDAAEDQMAAQMAAQMAAQMAAEDAAmClMsLZe87DCNVJp4a7uii8wABAwABAwAAQMAAQMAAQMAAEDAAEDAAEDQMAAQMAAQMAAQMAAEDAAEDAAEDAABAwABAwABAwAAQMAAQMAAQMAAQNAwABAwABAwAAQMAAQMAD4zmYCzpZKCyu4K/gCAwABA0DAAEDAAEDAABAwABAwABAwAAQMAAQMAAQMAAQMAAEDAAEDAAEDQMAAQMAAQMAAQMAAEDAAEDAAEDAABAwABAwABAwAAQMAAQMAAQMAAQNAwABAwABAwAAQMAC4iTDB2nrNwwrTHam03V3dFV9gACBgAAgYAAgYAAgYAAJmAgAEDAAEDAAEDAABAwABAwABA0DAAEDAAEDAAEDAABAwABAwABAwAAQMAAQMAAQMAAEDAAEDAAEDAAEDQMAAQMAAQMAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAACAZYQJWEWveVhhjlSat4Hb839giBf2RsDAY2p3EDDwiNofBAwAAQMAAQMAAeOB/Jzb/iBgeESxOwIGHlN7AwAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAMB/+AADIz2VWjTLDwAAAABJRU5ErkJggg==
EEOF
base64 -d > app/src/main/res/drawable-xhdpi/banner.png <<'EEOF'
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iROh+899NX+HBRiARygWiwMDYQ/BWOmHkdra2jZt2hT9PNlsNpPJ1Pwd9j1gYEWXLn1x4cIFFxZb/f39PT090Y9/9913t23b9ttvvz30+6H7z4lEolgsmoABiKkbNyYmJycDRrqGhra29od+s7Gx8dSp04Hh74vD7RVgAB43BAcd/+dht7W1dfPmzdHPMDU1NTExIcAAxDzAYcPoyZMnm5qaHkzyuYomX4ABqEEzMzNjY2PRj3/qqadaW1t//8+tW7eePm3/WYABKGUILn0X+uzZs1u3bo2+9vr169PT0wIMABuSyUShUIh+/KlTpxsbG+//OvpHBZcWewEGoGbNzc2NjIxEP37Lli1nz57dsGHD5s2b7/8iokKhkEwm4nNjBRiAMg+m9wff99478/soHMXo6Ojs7KwAA8D/DA6m7t27F/34M2fObNmy5dy5sPc/hz59WoABqHFLS0vpdDr68Y2NjW1t7e+//370Jblc7vLlQQEGgAeE7kJ/+umnTz/9dPTj0+n04uKiAAPAA4aHh/78kOfH2LVrV9D547b/LMAARLK8vJxKpSp08vn5+eHhIQEGgEeo3A/pplKp5eXluN1PH0cIrKi393xv7/mynGr//n1xuLDadu1a5u7du6F7y1HEcP/ZBAxAVMViMZEo/4MystnstWuZGN5PE/B69+XHLWvwVS5+e+fiN3e8LuAvR9Wenp7ynnNgYKBYLJqAAWBFP/544+bNm+U9Z6ye/yzAAJQ+sJbxbFNTUzduTAgwAPzlwFrON0zF8+1XAgxAsJmZmbGxsfWZcwEGoJaVa2wdGxubmZkRYACIJJlMFAqFcoy//XG+jQIMQJhffvllZGRklScpFArJZCLOt1GAAQi2+l3okZGRubk5AQaAAJcvD967d281Z4j5/rMAA1CKpaWlK1eulLw8l8sNDqZifg/rmrY95/+kCrn99dFqudSgRzbW6usCMAEDgAADAAIMAAIMAAgwAAgwALASP4YEACZgABBgAECAAUCAAQABBgABBgAEGAAEGAAQYAAQYAAQYABAgAGgpjS4BVXt9tdHq/fid//9O3+DgAkY9XX9AAJMPOqlwYAAAwACDAACzDpUG+9g8j4sQIBRL9cPsHbqmrY95y4AgAkYAAQYABBgABBgAECAAUCAAQABBgABBgABdgsAQIABQIABAAEGAAEGAAQYAAQYABBgABBgAECAAUCAAUCAAQABBgABBgAEGAAEGAAQYAAQYABAgAFAgAFAgAEAAQYAAQYABBgABBgAEGAAEGAAQIABQIABQIABAAEGAAEGAAQYAAQYABBgABBgAECAAUCAAUCAAQABBgABBgAEGAAEGAAQYAAQYABAgAFAgAFAgAEAAQYAAQYABBgABBgAEGAAEGAAQIABQIABQIABAAEGAAEGAAQYAAQYABBgABBgAECAAUCAAUCAAQABBgABBgAEGAAEGAAQYAAQYABAgAFAgAFAgAEAAQYAAQYABBgABBgAEGAAEGAAQIABQIABQIABAAEGAAEGAAQYAAQYABBgABBgAECAAUCAAQABBgABBgABBgAEGAAEGAAQYAAQYABAgAFAgAEAAQYAAQYAAQYABBgABBgAEGAAEGAAQIABQIABAAEGgCfnv2U15NiPulaaAAAAAElFTkSuQmCC
EEOF
base64 -d > desktop/build/icon.png <<'EEOF'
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
EEOF
cp index.html app/src/main/assets/index.html
cp index.html desktop/index.html
sed -i "s|__REPO__|${GITHUB_REPOSITORY:-}|g;s|__TELEGRAM__|${TELEGRAM:-}|g;s|__BUILD__|${GITHUB_RUN_NUMBER:-0}|g" app/src/main/assets/index.html desktop/index.html
sed -i "s|\"version\": \"1.0.0\"|\"version\": \"1.${GITHUB_RUN_NUMBER:-0}.0\"|" desktop/package.json
curl -fsSL https://cdnjs.cloudflare.com/ajax/libs/hls.js/1.5.17/hls.min.js -o app/src/main/assets/hls.min.js || echo "hls.js indirilemedi, internetten yuklenecek"
cp app/src/main/assets/hls.min.js desktop/hls.min.js 2>/dev/null || true
