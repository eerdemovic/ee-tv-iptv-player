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
        versionName String.valueOf(buildNo / 100.0d)   // 71 -> 0.71; guncelleme versionCode ile calisir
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
            // Dağıtılan APK bu derlemedir: hata ayıklama kapalı olmalı (açıkken USB ile veri klasörü okunabilir)
            debuggable false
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
    // Android TV'de canlı yayın için donanım oynatıcısı (NativePlayer.java)
    implementation 'androidx.media3:media3-exoplayer:1.4.1'
    implementation 'androidx.media3:media3-exoplayer-hls:1.4.1'
}
EEOF
cat > app/src/main/java/com/eetv/app/NativePlayer.java <<'EEOF'
package com.eetv.app;

import android.app.Activity;
import android.app.ActivityManager;
import android.content.Context;
import android.graphics.Color;
import android.os.Handler;
import android.os.Looper;
import android.view.Gravity;
import android.view.SurfaceView;
import android.view.View;
import android.view.ViewGroup;
import android.webkit.WebView;
import android.widget.FrameLayout;
import androidx.media3.common.AudioAttributes;
import androidx.media3.common.C;
import androidx.media3.common.Format;
import androidx.media3.common.MediaItem;
import androidx.media3.common.MimeTypes;
import androidx.media3.common.PlaybackException;
import androidx.media3.common.Player;
import androidx.media3.common.TrackSelectionOverride;
import androidx.media3.common.Tracks;
import androidx.media3.common.VideoSize;
import androidx.media3.common.util.UnstableApi;
import androidx.media3.datasource.DefaultHttpDataSource;
import androidx.media3.datasource.HttpDataSource;
import androidx.media3.exoplayer.DecoderCounters;
import androidx.media3.exoplayer.DefaultLoadControl;
import androidx.media3.exoplayer.DefaultRenderersFactory;
import androidx.media3.exoplayer.ExoPlayer;
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory;
import androidx.media3.exoplayer.upstream.DefaultLoadErrorHandlingPolicy;
import java.util.Arrays;
import org.json.JSONArray;
import org.json.JSONObject;

/**
 * Canlı yayını TV'nin kendi video katmanında gösterir: görüntü SurfaceView'e, saydam WebView'in ALTINA çizilir.
 * Böylece kareler ekranın gerçek yenileme anına hizalanır; web sayfasının çizim hızı görüntüyü etkilemez.
 * Bütün oynatıcı çağrıları ana iş parçacığındadır. Adresler hiçbir yere yazılmaz (kütüphanenin günlüğü de kapalıdır).
 */
@UnstableApi
class NativePlayer {
    private static final int PAGE_BG = 0xFF0A1222;
    private final Activity a;
    private final WebView w;
    private final String ua;
    private final Handler h = new Handler(Looper.getMainLooper());
    private SurfaceView sv;
    private ExoPlayer p;
    private int id = -1, vw = 0, vh = 0, fit = 0, skip = 0;
    private float par = 1, vol = 1;
    private boolean started = false, waiting = false, fpsSent = false;
    volatile String snap = "";
    // kare ölçümü: oynatma iş parçacığı yazar, ana iş parçacığı okur
    private final long[] pts = new long[64], rel = new long[128];
    private int nP = 0, nR = 0;

    NativePlayer(Activity a, WebView w, String ua) {
        this.a = a;
        this.w = w;
        this.ua = ua;
        androidx.media3.common.util.Log.setLogLevel(androidx.media3.common.util.Log.LOG_LEVEL_OFF); // adres ve hesap bilgisi günlüğe düşmesin
    }

    private void ev(int pid, String e, Object v) {
        if (pid != id || a.isDestroyed()) return;
        w.evaluateJavascript("window.onNv&&onNv(" + pid + ",'" + e + "'," + (v instanceof String ? JSONObject.quote((String) v) : String.valueOf(v)) + ")", null);
    }

    private void surface() {
        if (sv == null) {
            sv = new SurfaceView(a);
            ViewGroup root = (ViewGroup) w.getParent();
            root.addView(sv, 0, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT, Gravity.CENTER));
            root.addOnLayoutChangeListener((v, l, t, r, b, ol, ot, or, ob) -> { if (r - l != or - ol || b - t != ob - ot) h.post(this::layout); });
        }
        sv.setVisibility(View.VISIBLE);
        ((View) sv.getParent()).setBackgroundColor(Color.BLACK); // görüntünün dışında kalan kenarlar siyah olsun
        w.setBackgroundColor(Color.TRANSPARENT);
    }

    // 0: sığdır, 1: doldur (taşan kırpılır), 2: uzat
    private void layout() {
        if (sv == null || sv.getParent() == null) return;
        View root = (View) sv.getParent();
        int W = root.getWidth(), H = root.getHeight(), x = W, y = H;
        if (W == 0 || H == 0) return;
        if (vw > 0 && vh > 0 && fit != 2) {
            double r = vw * (double) par / vh, s = W / (double) H;
            if ((r > s) == (fit == 0)) y = (int) Math.round(W / r); else x = (int) Math.round(H * r);
            if (Math.abs(x - W) <= 2) x = W;
            if (Math.abs(y - H) <= 2) y = H;
        }
        FrameLayout.LayoutParams q = (FrameLayout.LayoutParams) sv.getLayoutParams();
        if (q.width == x && q.height == y) return;
        q.width = x;
        q.height = y;
        q.gravity = Gravity.CENTER;
        sv.setLayoutParams(q);
    }

    void play(final int pid, String url, JSONObject o) {
        release();
        id = pid;
        vw = vh = 0;
        par = 1;
        started = waiting = fpsSent = false;
        skip = 0;
        synchronized (pts) { nP = nR = 0; }
        fit = o.optInt("fit", 0);
        vol = (float) o.optDouble("vol", 1);
        surface();
        layout();
        ActivityManager am = (ActivityManager) a.getSystemService(Context.ACTIVITY_SERVICE);
        int cap = Math.max(12, Math.min(48, am.getMemoryClass() / 4)) << 20; // tampon Java belleğindedir: zayıf cihazda küçük tutulur
        int pre = Math.max(1000, Math.min(8000, (int) (o.optDouble("pre", 0) * 1000)));
        DefaultLoadControl lc = new DefaultLoadControl.Builder()
                .setBufferDurationsMs(20000, 40000, pre, Math.max(2500, pre))
                .setTargetBufferBytes(cap).setPrioritizeTimeOverSizeThresholds(false).build();
        DefaultHttpDataSource.Factory http = new DefaultHttpDataSource.Factory().setAllowCrossProtocolRedirects(true)
                .setConnectTimeoutMs(10000).setReadTimeoutMs(12000);
        if (ua != null && !ua.isEmpty()) http.setUserAgent(ua);
        DefaultLoadErrorHandlingPolicy pol = new DefaultLoadErrorHandlingPolicy() {
            // Sunucunun açık reddi (hesap, bağlantı sınırı, bulunamadı) beklemeyle düzelmez: hemen bildirilir
            @Override
            public long getRetryDelayMsFor(LoadErrorInfo i) {
                return i.exception instanceof HttpDataSource.InvalidResponseCodeException && !started ? C.TIME_UNSET : super.getRetryDelayMsFor(i);
            }
        };
        p = new ExoPlayer.Builder(a, new DefaultRenderersFactory(a).setEnableDecoderFallback(true))
                .setLoadControl(lc)
                .setMediaSourceFactory(new DefaultMediaSourceFactory(a).setDataSourceFactory(http).setLoadErrorHandlingPolicy(pol))
                .setAudioAttributes(new AudioAttributes.Builder().setUsage(C.USAGE_MEDIA).setContentType(C.AUDIO_CONTENT_TYPE_MOVIE).build(), true)
                .setReleaseTimeoutMs(1500).build();
        // Ekran hızını arayüz seçer (Ekran hızı ayarı); oynatıcı ayrıca istemez
        p.setVideoChangeFrameRateStrategy(C.VIDEO_CHANGE_FRAME_RATE_STRATEGY_OFF);
        int mh = o.optInt("maxH", 0);
        androidx.media3.common.TrackSelectionParameters.Builder ts = p.getTrackSelectionParameters().buildUpon().setTrackTypeDisabled(C.TRACK_TYPE_TEXT, true);
        if (mh > 0) ts.setMaxVideoSize(Integer.MAX_VALUE, mh);
        p.setTrackSelectionParameters(ts.build());
        p.setVolume(vol);
        p.setVideoSurfaceView(sv);
        p.setVideoFrameMetadataListener((ptsUs, relNs, f, mf) -> {
            synchronized (pts) { pts[nP++ % pts.length] = ptsUs; rel[nR++ % rel.length] = relNs; }
        });
        p.addListener(new Player.Listener() {
            @Override
            public void onPlaybackStateChanged(int st) {
                if (pid != id) return;
                snapshot();
                if (st == Player.STATE_READY) go();
                else if (st == Player.STATE_BUFFERING && started && !waiting) { waiting = true; ev(pid, "wait", 0); }
                else if (st == Player.STATE_ENDED) ev(pid, "end", 0);
            }
            @Override
            public void onPlayWhenReadyChanged(boolean pw, int why) {
                if (pid != id) return;
                snapshot();
                if (!pw) ev(pid, "pause", why); else if (p != null && p.getPlaybackState() == Player.STATE_READY) { waiting = false; ev(pid, "play", 0); }
            }
            @Override
            public void onRenderedFirstFrame() { if (pid == id && !started) { started = true; waiting = true; go(); } }
            @Override
            public void onVideoSizeChanged(VideoSize z) {
                if (pid != id || z.width == 0 || z.height == 0) return;
                vw = z.width;
                vh = z.height;
                par = z.pixelWidthHeightRatio > 0 ? z.pixelWidthHeightRatio : 1;
                layout();
                snapshot();
                ev(pid, "size", 0);
            }
            @Override
            public void onTracksChanged(Tracks t) {
                if (pid != id || t.isEmpty()) return;
                // Cihaz bu yayının görüntüsünü ya da sesini çözemiyorsa sessiz/karanlık oynatma: eski oynatıcı denensin
                boolean v = t.containsType(C.TRACK_TYPE_VIDEO), s = t.containsType(C.TRACK_TYPE_AUDIO);
                if (v && !t.isTypeSupported(C.TRACK_TYPE_VIDEO, true)) { fail("VIDEO_CODEC"); return; }
                if (s && !t.isTypeSupported(C.TRACK_TYPE_AUDIO, true)) { fail("AUDIO_CODEC"); return; }
                if (!v && s && !started) started = true; // yalnızca ses (radyo): ilk kare hiç gelmez
                snapshot();
                ev(pid, "tracks", 0);
                if (p != null && p.getPlaybackState() == Player.STATE_READY) go();
            }
            @Override
            public void onPlayerError(PlaybackException e) {
                if (pid != id) return;
                if (e.errorCode == PlaybackException.ERROR_CODE_BEHIND_LIVE_WINDOW && p != null) { p.seekToDefaultPosition(); p.prepare(); return; }
                String m = e.getErrorCodeName().replace("ERROR_CODE_", "");
                for (Throwable x = e.getCause(); x != null; x = x.getCause())
                    if (x instanceof HttpDataSource.InvalidResponseCodeException) { m += " " + ((HttpDataSource.InvalidResponseCodeException) x).responseCode; break; }
                fail(m);
            }
        });
        MediaItem.Builder mi = new MediaItem.Builder().setUri(url);
        if ("hls".equals(o.optString("t"))) mi.setMimeType(MimeTypes.APPLICATION_M3U8);
        p.setMediaItem(mi.build());
        p.setPlayWhenReady(!o.optBoolean("hold", false));
        p.prepare();
        tick.run();
    }

    // Görüntü gerçekten çıkmaya başladı ya da bekleme bitti
    private void go() {
        if (!started || !waiting && vw > 0) return;
        if (p == null || p.getPlaybackState() != Player.STATE_READY) return;
        waiting = false;
        snapshot();
        ev(id, p.getPlayWhenReady() ? "play" : "ready", 0);
    }

    private void fail(String m) {
        final int f = id;
        h.post(() -> { if (f != id) return; ev(f, "err", m); stop(); });
    }

    void cmd(String c, double v) {
        if ("fit".equals(c)) { fit = (int) v; layout(); return; }
        if (p == null) return;
        switch (c) {
            case "play": if (p.getPlaybackState() == Player.STATE_IDLE) p.prepare(); p.setPlayWhenReady(true); break;
            case "pause": p.setPlayWhenReady(false); break;
            case "vol": vol = (float) Math.max(0, Math.min(1, v)); p.setVolume(vol); break;
            case "aud": {
                int i = 0;
                for (Tracks.Group g : p.getCurrentTracks().getGroups()) {
                    if (g.getType() != C.TRACK_TYPE_AUDIO) continue;
                    if (i++ != (int) v) continue;
                    p.setTrackSelectionParameters(p.getTrackSelectionParameters().buildUpon()
                            .setOverrideForType(new TrackSelectionOverride(g.getMediaTrackGroup(), 0)).build());
                    break;
                }
                break;
            }
            default:
        }
    }

    private final Runnable tick = new Runnable() {
        @Override
        public void run() {
            h.removeCallbacks(this);
            if (p == null) return;
            snapshot();
            h.postDelayed(this, 500);
        }
    };

    private static double r2(double x) { return Math.round(x * 100) / 100.0; }

    private void snapshot() {
        if (p == null) return;
        try {
            JSONObject o = new JSONObject().put("id", id).put("st", p.getPlaybackState()).put("pw", p.getPlayWhenReady()).put("ok", started)
                    .put("w", Math.round(vw * par)).put("h", vh).put("pos", r2(p.getCurrentPosition() / 1000.0))
                    .put("buf", r2(Math.max(0, p.getTotalBufferedDuration() / 1000.0)));
            DecoderCounters d = p.getVideoDecoderCounters();
            if (d != null) { d.ensureUpdated(); o.put("n", d.renderedOutputBufferCount + d.droppedBufferCount).put("dr", d.droppedBufferCount); }
            Format f = p.getVideoFormat();
            if (f != null) o.put("c", f.codecs != null ? f.codecs : f.sampleMimeType).put("br", f.bitrate > 0 ? f.bitrate : 0);
            double fps = f != null && f.frameRate > 0 ? f.frameRate : 0;
            long[] a1 = null, b1 = null;
            synchronized (pts) {
                if (nP >= 40) { a1 = new long[40]; for (int i = 0; i < 40; i++) a1[i] = pts[(nP - 40 + i) % pts.length]; }
                if (nR >= 60) { int n = Math.min(nR, rel.length); b1 = new long[n]; for (int i = 0; i < n; i++) b1[i] = rel[(nR - n + i) % rel.length]; }
            }
            if (a1 != null) { long[] z = diffs(a1); double m = z[z.length / 2]; if (m > 0) fps = 1e6 / m; }
            if (fps > 0) o.put("f", Math.round(fps * 1000) / 1000.0);
            if (b1 != null) { long[] z = diffs(b1); o.put("g", new JSONArray().put(Math.round(z[z.length / 20] / 1e6)).put(Math.round(z[z.length - 1 - z.length / 20] / 1e6))); }
            JSONArray au = new JSONArray();
            for (Tracks.Group g : p.getCurrentTracks().getGroups()) {
                if (g.getType() != C.TRACK_TYPE_AUDIO) continue;
                Format q = g.getTrackFormat(0);
                au.put(new JSONObject().put("l", q.language == null ? "" : q.language).put("n", q.label == null ? "" : q.label).put("on", g.isSelected()));
            }
            o.put("au", au);
            snap = o.toString();
            if (!fpsSent && a1 != null && fps > 0) { fpsSent = true; ev(id, "fps", Math.round(fps * 1000) / 1000.0); }
        } catch (Exception e) { }
    }

    private static long[] diffs(long[] x) {
        long[] d = new long[x.length - 1];
        for (int i = 1; i < x.length; i++) d[i - 1] = x[i] - x[i - 1];
        Arrays.sort(d);
        return d;
    }

    private void release() {
        h.removeCallbacks(tick);
        if (p != null) { ExoPlayer q = p; p = null; try { q.release(); } catch (Exception e) { } }
        snap = "";
    }

    void stop() {
        id = -1;
        release();
        if (sv != null) { sv.setVisibility(View.GONE); if (sv.getParent() != null) ((View) sv.getParent()).setBackground(null); }
        w.setBackgroundColor(PAGE_BG);
    }
}
EEOF
cat > app/src/main/java/com/eetv/app/PairServer.java <<'EEOF'
package com.eetv.app;

import java.io.BufferedInputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.Inet4Address;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.net.NetworkInterface;
import java.net.ServerSocket;
import java.net.Socket;
import java.nio.charset.StandardCharsets;
import java.security.SecureRandom;
import java.util.Collections;
import java.util.concurrent.Semaphore;

/**
 * Telefondan liste ekleme. Yalnızca "Telefondan ekle" penceresi açıkken çalışır; dışarıya hiçbir istek göndermez.
 * Adresteki 6 karakterlik kod her açılışta yenidir ve bilinmeden hiçbir şeye erişilemez. Yalnızca ev ağındaki cihazlara yanıt verir.
 * Gelen bilgi önce uygulamanın kendi geçici dosyasına yazılır, sayfa okuyunca silinir. Günlüğe hiçbir şey yazılmaz.
 */
class PairServer {
    interface Cb { void on(String kind, int n); }

    private static final String ABC = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
    private static final long MAX = 80L << 20, TTL = 10 * 60 * 1000;
    private static final int MAX_BAD = 40;
    private final File tmp;
    private final byte[] page;
    private final Cb cb;
    private final Semaphore room = new Semaphore(8);
    private ServerSocket ss;
    private volatile boolean on = false;
    private volatile byte[] status = "{}".getBytes(StandardCharsets.UTF_8);
    private int bad = 0, seq = 0;
    private String key = "";

    PairServer(File tmp, String page, Cb cb) {
        this.tmp = tmp;
        this.page = page.getBytes(StandardCharsets.UTF_8);
        this.cb = cb;
    }

    /** Kablo ya da Wi-Fi üzerindeki ev ağı adresi; yoksa null (VPN ve mobil veri sayılmaz) */
    static String lanIp() {
        String best = null;
        int bs = -1;
        try {
            for (NetworkInterface n : Collections.list(NetworkInterface.getNetworkInterfaces())) {
                String a = n.getName().toLowerCase();
                if (!n.isUp() || n.isLoopback() || n.isPointToPoint() || a.matches("(tun|ppp|rmnet|ccmni|dummy|p2p|docker|virbr|vmnet).*")) continue;
                for (InetAddress i : Collections.list(n.getInetAddresses())) {
                    if (!(i instanceof Inet4Address) || !i.isSiteLocalAddress()) continue;
                    int s = a.startsWith("eth") ? 3 : a.startsWith("wlan") ? 2 : 1;
                    if (s > bs) { bs = s; best = i.getHostAddress(); }
                }
            }
        } catch (Exception e) { }
        return best;
    }

    synchronized String start() {
        String ip = lanIp();
        if (ip == null) return null;
        SecureRandom r = new SecureRandom();
        StringBuilder k = new StringBuilder();
        for (int i = 0; i < 6; i++) k.append(ABC.charAt(r.nextInt(ABC.length())));
        key = k.toString();
        for (int p = 8765; p < 8771 && ss == null; p++) ss = open(p);
        if (ss == null) ss = open(0);
        if (ss == null) return null;
        on = true;
        final ServerSocket s = ss;
        final long end = System.currentTimeMillis() + TTL;
        Thread t = new Thread(() -> {
            while (on) {
                try {
                    s.setSoTimeout(5000);
                    final Socket c = s.accept();
                    if (!room.tryAcquire()) { c.close(); continue; }
                    Thread h = new Thread(() -> { try { serve(c); } catch (Exception e) { } finally { room.release(); try { c.close(); } catch (IOException e) { } } }, "eetv-pair-c");
                    h.setDaemon(true);
                    h.start();
                } catch (java.net.SocketTimeoutException e) {
                    if (System.currentTimeMillis() > end) { stop(); cb.on("end", 0); }
                } catch (IOException e) { if (s.isClosed()) return; }
            }
        }, "eetv-pair");
        t.setDaemon(true);
        t.start();
        return "http://" + ip + ":" + ss.getLocalPort() + "/" + key;
    }

    private static ServerSocket open(int port) {
        ServerSocket s = null;
        try { s = new ServerSocket(); s.setReuseAddress(true); s.bind(new InetSocketAddress(port), 8); return s; }
        catch (IOException e) { if (s != null) try { s.close(); } catch (IOException x) { } return null; }
    }

    synchronized void stop() {
        on = false;
        if (ss != null) try { ss.close(); } catch (IOException e) { }
        ss = null;
        tmp.delete();
    }

    void reply(String json) { status = (json == null ? "{}" : json).getBytes(StandardCharsets.UTF_8); }

    private static String line(InputStream in) throws IOException {
        StringBuilder b = new StringBuilder();
        for (int c; (c = in.read()) >= 0 && c != '\n'; ) { if (c != '\r') b.append((char) c); if (b.length() > 4096) throw new IOException("line"); }
        return b.toString();
    }

    private void serve(Socket c) throws IOException {
        InetAddress who = c.getInetAddress();
        if (!who.isSiteLocalAddress() && !who.isLoopbackAddress() && !who.isLinkLocalAddress()) return;
        c.setSoTimeout(20000);
        InputStream in = new BufferedInputStream(c.getInputStream(), 65536);
        OutputStream out = c.getOutputStream();
        String[] q = line(in).split(" ");
        long len = -1;
        int hn = 0;
        for (String h; !(h = line(in)).isEmpty(); ) {
            if (++hn > 60) return;
            if (h.toLowerCase().startsWith("content-length:")) try { len = Long.parseLong(h.substring(15).trim()); } catch (NumberFormatException e) { return; }
        }
        if (q.length < 2) return;
        String m = q[0], p = q[1].split("\\?")[0];
        if (p.length() > 1 && p.endsWith("/")) p = p.substring(0, p.length() - 1);
        String root = "/" + key;
        // Kod elle yazılırsa küçük harf de kabul edilir
        boolean known = p.length() >= root.length() && p.substring(0, root.length()).equalsIgnoreCase(root) && (p.length() == root.length() || p.charAt(root.length()) == '/');
        if (!known) {
            if (!"/favicon.ico".equals(p) && tooMany()) { stop(); cb.on("end", 0); return; }
            send(out, "404 Not Found", "text/plain", new byte[0], false);
            return;
        }
        String sub = p.substring(root.length());
        if ("GET".equals(m) && sub.isEmpty()) {
            send(out, "200 OK", "text/html; charset=utf-8", page, false);
            cb.on("open", 0);
        } else if ("GET".equals(m) && "/s".equals(sub)) {
            send(out, "200 OK", "application/json; charset=utf-8", status, false);
        } else if ("GET".equals(m) && "/d".equals(sub) && who.isLoopbackAddress()) {
            sendFile(out);
        } else if ("POST".equals(m) && sub.isEmpty()) {
            if (len < 0 || len > MAX) { send(out, "413 Payload Too Large", "text/plain", new byte[0], false); return; }
            int n;
            synchronized (this) {
                if (!on) return;
                status = "{\"s\":\"busy\"}".getBytes(StandardCharsets.UTF_8);
                try (FileOutputStream f = new FileOutputStream(tmp)) {
                    byte[] b = new byte[65536];
                    long left = len;
                    for (int r; left > 0 && (r = in.read(b, 0, (int) Math.min(b.length, left))) > 0; left -= r) f.write(b, 0, r);
                    if (left > 0) { tmp.delete(); status = "{}".getBytes(StandardCharsets.UTF_8); return; }
                }
                n = ++seq;
            }
            send(out, "200 OK", "application/json", ("{\"n\":" + n + "}").getBytes(StandardCharsets.UTF_8), false);
            cb.on("data", n);
        } else send(out, "404 Not Found", "text/plain", new byte[0], false);
    }

    private synchronized boolean tooMany() { return ++bad > MAX_BAD; }

    private static void head(OutputStream o, String st, String type, long len, boolean local) throws IOException {
        o.write(("HTTP/1.1 " + st + "\r\nContent-Type: " + type + "\r\nContent-Length: " + len
                + "\r\nConnection: close\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nX-Frame-Options: DENY\r\nReferrer-Policy: no-referrer\r\n"
                + (local ? "Access-Control-Allow-Origin: *\r\n" : "Content-Security-Policy: default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; connect-src 'self'; img-src data:\r\n")
                + "\r\n").getBytes(StandardCharsets.US_ASCII));
    }

    private static void send(OutputStream o, String st, String type, byte[] b, boolean local) throws IOException {
        head(o, st, type, b.length, local);
        o.write(b);
        o.flush();
    }

    // Uygulamanın kendi sayfası okur (yalnızca cihazın içinden); okununca silinir
    private synchronized void sendFile(OutputStream o) throws IOException {
        if (!tmp.exists()) { send(o, "404 Not Found", "text/plain", new byte[0], true); return; }
        try (FileInputStream f = new FileInputStream(tmp)) {
            head(o, "200 OK", "application/octet-stream", tmp.length(), true);
            byte[] b = new byte[65536];
            for (int n; (n = f.read(b)) > 0; ) o.write(b, 0, n);
            o.flush();
        } finally { tmp.delete(); }
    }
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
    <!-- Birlikte izle görüşmesi: izin yalnızca kişi görüşmeye katılınca istenir -->
    <uses-permission android:name="android.permission.RECORD_AUDIO"/>
    <uses-permission android:name="android.permission.CAMERA"/>
    <uses-permission android:name="android.permission.MODIFY_AUDIO_SETTINGS"/>
    <queries>
        <intent>
            <action android:name="android.intent.action.VIEW"/>
            <data android:mimeType="video/*"/>
        </intent>
    </queries>
    <uses-feature android:name="android.hardware.touchscreen" android:required="false"/>
    <uses-feature android:name="android.software.leanback" android:required="false"/>
    <uses-feature android:name="android.hardware.microphone" android:required="false"/>
    <uses-feature android:name="android.hardware.camera" android:required="false"/>
    <uses-feature android:name="android.hardware.camera.autofocus" android:required="false"/>

    <application
        android:label="@string/app_name"
        android:icon="@mipmap/ic_launcher"
        android:roundIcon="@mipmap/ic_launcher"
        android:banner="@drawable/tv_banner"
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
            android:configChanges="orientation|screenSize|smallestScreenSize|screenLayout|keyboard|keyboardHidden|navigation|uiMode|colorMode"
            android:windowSoftInputMode="adjustResize">
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
            </intent-filter>
        </activity>
        <!-- TV ana ekranı afişi bileşen adına göre önbelleğe alır; afiş değişince eski resim kalmasın diye TV girişi ayrı bileşendir.
             Telefon girişi (LAUNCHER) MainActivity'de kalır: ana ekrandaki kısayollar bozulmaz. -->
        <activity-alias
            android:name=".TvHome"
            android:targetActivity=".MainActivity"
            android:exported="true"
            android:label="@string/app_name"
            android:icon="@mipmap/ic_launcher"
            android:banner="@drawable/tv_banner">
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LEANBACK_LAUNCHER"/>
            </intent-filter>
        </activity-alias>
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
        <item name="android:windowBackground">#FF0C0D0F</item>
        <item name="android:statusBarColor">#FF0A1222</item>
        <item name="android:navigationBarColor">#FF0A1222</item>
    </style>
</resources>
EEOF
cat > app/src/main/res/values/colors.xml <<'EEOF'
<resources>
    <color name="ic_bg">#121C30</color>
</resources>
EEOF
cat > app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml <<'EEOF'
<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_bg"/>
    <foreground android:drawable="@drawable/ic_fg"/>
    <monochrome android:drawable="@drawable/ic_mono"/>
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
    private volatile NativePlayer nv;
    private PairServer pair;

    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        w = new WebView(this);
        w.setBackgroundColor(0xFF0A1222);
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
                    if (nv != null) { nv.stop(); nv = null; }
                    try { ((android.view.ViewGroup) v.getParent()).removeView(v); v.destroy(); } catch (Exception e) {}
                    recreate();
                }
                return true;
            }
        });
        w.setWebChromeClient(new WebChromeClient() {
            // Görüşme: yalnızca uygulamanın kendi sayfası, yalnızca mikrofon ve (TV dışında) kamera isteyebilir
            @Override
            public void onPermissionRequest(final android.webkit.PermissionRequest r) {
                runOnUiThread(new Runnable() { @Override public void run() { avIste(r); } });
            }
            @Override
            public void onPermissionRequestCanceled(android.webkit.PermissionRequest r) { if (avReq == r) avReq = null; }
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

    private android.webkit.PermissionRequest avReq;
    private static final int AV = 12;

    private void avIste(android.webkit.PermissionRequest r) {
        java.util.ArrayList<String> iz = new java.util.ArrayList<>();
        boolean uygun = "file".equals(r.getOrigin().getScheme());
        for (String k : r.getResources()) {
            if (android.webkit.PermissionRequest.RESOURCE_AUDIO_CAPTURE.equals(k)) iz.add(Manifest.permission.RECORD_AUDIO);
            else if (android.webkit.PermissionRequest.RESOURCE_VIDEO_CAPTURE.equals(k) && !tvMode()) iz.add(Manifest.permission.CAMERA);
            else uygun = false;
        }
        if (!uygun || iz.isEmpty()) { r.deny(); return; }
        java.util.ArrayList<String> eksik = new java.util.ArrayList<>();
        for (String p : iz) if (checkSelfPermission(p) != android.content.pm.PackageManager.PERMISSION_GRANTED) eksik.add(p);
        if (eksik.isEmpty()) { r.grant(r.getResources()); return; }
        if (avReq != null) avReq.deny();
        avReq = r;
        requestPermissions(eksik.toArray(new String[0]), AV);
    }

    @Override
    public void onRequestPermissionsResult(int rq, String[] p, int[] g) {
        super.onRequestPermissionsResult(rq, p, g);
        if (rq != AV || avReq == null) return;
        android.webkit.PermissionRequest r = avReq;
        avReq = null;
        boolean tamam = g.length > 0;
        for (int x : g) if (x != android.content.pm.PackageManager.PERMISSION_GRANTED) tamam = false;
        if (tamam) r.grant(r.getResources()); else r.deny();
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
        if (nv != null) { nv.stop(); nv = null; }
        pairEnd();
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

    private synchronized void pairEnd() { if (pair != null) { pair.stop(); pair = null; } }
    private synchronized String pairBegin(String page) {
        pairEnd();
        PairServer s = new PairServer(new File(getCacheDir(), "pair.tmp"), page, (k, n) -> js("window.onPair&&onPair('" + k + "'," + n + ")"));
        String u = s.start();
        if (u != null) pair = s;
        return u;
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
        // Ekran hızı (Hz): karar arayüzde verilir, burada yalnızca bilgi okunur ve aynı çözünürlükteki bir mod istenir
        @JavascriptInterface
        public String dispInfo() {
            try {
                android.view.Display d = getWindowManager().getDefaultDisplay();
                android.view.Display.Mode c = d.getMode();
                org.json.JSONArray m = new org.json.JSONArray(), a = new org.json.JSONArray();
                for (android.view.Display.Mode x : d.getSupportedModes())
                    if (x.getPhysicalWidth() == c.getPhysicalWidth() && x.getPhysicalHeight() == c.getPhysicalHeight())
                        m.put(new org.json.JSONObject().put("id", x.getModeId()).put("r", (double) x.getRefreshRate()));
                int pref = -1;
                if (Build.VERSION.SDK_INT >= 31) {
                    for (float r : c.getAlternativeRefreshRates()) a.put((double) r);
                    pref = ((android.hardware.display.DisplayManager) getSystemService(DISPLAY_SERVICE)).getMatchContentFrameRateUserPreference();
                }
                return new org.json.JSONObject().put("r", (double) c.getRefreshRate()).put("rr", (double) d.getRefreshRate()).put("m", m).put("alt", a).put("pref", pref).toString();
            } catch (Exception e) { return ""; }
        }
        // Teşhis raporu: yalnızca donanım ve yazılım bilgisi; seri no, hesap, ağ kimliği okunmaz
        @JavascriptInterface
        public String devInfo() {
            org.json.JSONObject o = new org.json.JSONObject();
            try {
                o.put("dev", Build.MANUFACTURER + " " + Build.MODEL).put("os", Build.VERSION.RELEASE + " (" + Build.VERSION.SDK_INT + ")").put("abi", Build.SUPPORTED_ABIS[0]);
                o.put("soc", Build.VERSION.SDK_INT >= 31 ? Build.SOC_MANUFACTURER + " " + Build.SOC_MODEL : Build.HARDWARE + " " + Build.BOARD);
                android.content.pm.PackageInfo wv = WebView.getCurrentWebViewPackage();
                if (wv != null) o.put("wv", wv.versionName);
                android.app.ActivityManager am = (android.app.ActivityManager) getSystemService(ACTIVITY_SERVICE);
                android.app.ActivityManager.MemoryInfo mi = new android.app.ActivityManager.MemoryInfo();
                am.getMemoryInfo(mi);
                o.put("ram", mi.totalMem >> 20).put("free", mi.availMem >> 20).put("low", am.isLowRamDevice());
            } catch (Exception e) { }
            try {
                org.json.JSONArray vc = new org.json.JSONArray();
                for (android.media.MediaCodecInfo ci : new android.media.MediaCodecList(android.media.MediaCodecList.REGULAR_CODECS).getCodecInfos()) {
                    String n = ci.getName();
                    if (ci.isEncoder() || n.startsWith("OMX.google.") || n.startsWith("c2.android.") || n.endsWith(".secure")) continue;
                    for (String ty : ci.getSupportedTypes()) {
                        if (!"video/avc".equalsIgnoreCase(ty) && !"video/hevc".equalsIgnoreCase(ty)) continue;
                        android.media.MediaCodecInfo.VideoCapabilities v = ci.getCapabilitiesForType(ty).getVideoCapabilities();
                        if (v != null) vc.put(n + " 1080p50" + (v.areSizeAndRateSupported(1920, 1080, 50) ? "+" : "-") + " 4K50" + (v.areSizeAndRateSupported(3840, 2160, 50) ? "+" : "-"));
                    }
                }
                o.put("vc", vc);
            } catch (Exception e) { }
            return o.toString();
        }
        // ---- Telefondan liste ekleme: TV ev ağında tek kullanımlık küçük bir sayfa açar (PairServer). Dönen değer: adres ya da boş
        @JavascriptInterface
        public String pairStart(String page) { String u = page == null ? null : pairBegin(page); return u == null ? "" : u; }
        @JavascriptInterface
        public void pairReply(String json) { synchronized (MainActivity.this) { if (pair != null) pair.reply(json); } }
        @JavascriptInterface
        public void pairStop() { pairEnd(); }
        // ---- TV'nin donanım oynatıcısı: yalnızca Android TV'de canlı yayın. Kumanda, liste ve yazılar web arayüzünde kalır.
        @JavascriptInterface
        public boolean nvOk() { return tvMode(); }
        @JavascriptInterface
        public void nvPlay(final int id, final String url, final String opt) {
            if (url == null || !url.matches("(?i)https?://.+") || !tvMode()) { js("window.onNv&&onNv(" + id + ",'err','BAD_URL')"); return; }
            runOnUiThread(() -> {
                try {
                    if (nv == null) nv = new NativePlayer(MainActivity.this, w, ua);
                    nv.play(id, url, new JSONObject(opt == null ? "{}" : opt));
                } catch (Throwable e) { js("window.onNv&&onNv(" + id + ",'err','INIT')"); }
            });
        }
        @JavascriptInterface
        public void nvStop() { runOnUiThread(() -> { if (nv != null) nv.stop(); }); }
        @JavascriptInterface
        public void nvCmd(final String c, final double v) { runOnUiThread(() -> { if (nv != null) nv.cmd(c, v); }); }
        @JavascriptInterface
        public String nvInfo() { NativePlayer n = nv; return n == null ? "" : n.snap; }
        @JavascriptInterface
        public void dispMode(final int id) {
            runOnUiThread(() -> {
                try {
                    WindowManager.LayoutParams p = getWindow().getAttributes();
                    if (p.preferredDisplayModeId == id) return;
                    p.preferredDisplayModeId = id; // 0: sistemin seçimi
                    getWindow().setAttributes(p);
                } catch (Exception e) { }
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

        // Uygulamanın kullanabileceği bir mikrofon var mı? Kumandadaki mikrofonu çoğu TV uygulamalara giriş olarak göstermez
        @JavascriptInterface
        public boolean hasMic() {
            try {
                for (android.media.AudioDeviceInfo d : ((android.media.AudioManager) getSystemService(AUDIO_SERVICE)).getDevices(android.media.AudioManager.GET_DEVICES_INPUTS)) {
                    int t = d.getType();
                    if (t == android.media.AudioDeviceInfo.TYPE_BUILTIN_MIC || t == android.media.AudioDeviceInfo.TYPE_USB_DEVICE || t == android.media.AudioDeviceInfo.TYPE_USB_HEADSET
                        || t == android.media.AudioDeviceInfo.TYPE_WIRED_HEADSET || t == android.media.AudioDeviceInfo.TYPE_BLUETOOTH_SCO || t == 26) return true;
                }
            } catch (Exception e) { }
            return false;
        }

        @JavascriptInterface
        public boolean hasCam() {
            return !tvMode() && getPackageManager().hasSystemFeature(android.content.pm.PackageManager.FEATURE_CAMERA_ANY);
        }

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
    "files": ["main.js", "preload.js", "index.html", "watchparty.js", "partyui.js", "partyterms.js", "partycall.js", "appterms.js", "hls.min.js", "mpegts.js", "fonts/**", "build/icon.png"],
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
// akıcılık: arka planda yavaşlamayı kapat. Sürücü kara listesini yok sayma ve zero-copy bilerek yok: bazı ekran kartlarında görüntü titremesi yapar
app.commandLine.appendSwitch('enable-gpu-rasterization');
app.commandLine.appendSwitch('disable-renderer-backgrounding');
app.commandLine.appendSwitch('disable-background-timer-throttling');

if (!app.requestSingleInstanceLock()) { app.quit(); }

// Ekran kartı uyumluluğu. auto: sürücü hatası görülürse sonraki açılışta bir basamak iner · ovl: video ayrı ekran katmanına verilmez (katman titremesi) · soft: ekran kartı kullanılmaz
const GPF = () => path.join(app.getPath('userData'), 'gpu.json'), GPL = ['auto', 'ovl', 'soft'];
let GP = { m: 'auto', l: 0, n: 0, d: '' }, gpT = [], gpC = 0;
try { const o = JSON.parse(fs.readFileSync(GPF(), 'utf8')); GP = { m: GPL.includes(o.m) ? o.m : 'auto', l: Math.max(0, Math.min(2, o.l | 0)), n: o.n | 0, d: String(o.d || '') }; } catch (e) {}
const gpSave = () => { try { fs.mkdirSync(path.dirname(GPF()), { recursive: true }); fs.writeFileSync(GPF(), JSON.stringify(GP)); } catch (e) {} };
if (GP.n >= 2) { GP.n = 0; if (GP.m === 'auto') GP.l = 2; else GP.m = 'soft'; }   // son iki açılışta pencere hiç gelmedi
const gpA = GP.m === 'auto' ? GPL[GP.l] : GP.m;
if (gpA === 'ovl') app.commandLine.appendSwitch('disable_direct_composition_video_overlays');
if (gpA === 'soft') app.disableHardwareAcceleration();
const gpOk = () => { if (GP.n) { GP.n = 0; gpSave(); } };
app.on('child-process-gone', (e, d) => {
  if (d.type !== 'GPU' || d.reason === 'clean-exit' || d.reason === 'killed') return;
  const n = Date.now(); gpC++; gpT = gpT.filter((x) => n - x < 600000); gpT.push(n);
  if (gpT.length !== 2 || GP.m !== 'auto' || GP.l > 1) return;
  GP.l++; gpSave();
  for (const w of BrowserWindow.getAllWindows()) { try { w.webContents.send('gpu-note'); } catch (x) {} }
});
const gpDev = async () => { try { const i = await app.getGPUInfo('complete'); return (i.gpuDevice || []).filter((x) => x.vendorId).slice(0, 2).map((x) => x.vendorId.toString(16) + ':' + x.deviceId.toString(16) + ' ' + (x.driverVersion || '?')); } catch (e) { return []; } };
// sürücü güncellenmişse otomatik basamak sıfırlanır; yeni sürücüyle yeniden tam hız denenir
const gpWatch = async () => { const d = (await gpDev()).join(' '); if (!d || d === GP.d) return; if (GP.d) GP.l = 0; GP.d = d; gpSave(); };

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

// IPC yalnızca uygulamanın kendi ana sayfasından kabul edilir (alt çerçeve ya da uzak sayfa reddedilir)
const ipcOk = (e) => { const f = e.senderFrame; return !(f && (f.parent || /^(https?|data|blob):/i.test(f.url || ''))); };
{ const on = ipcMain.on.bind(ipcMain), handle = ipcMain.handle.bind(ipcMain);
  ipcMain.on = (c, fn) => on(c, (e, ...a) => { if (!ipcOk(e)) { e.returnValue = null; return; } fn(e, ...a); });
  ipcMain.handle = (c, fn) => handle(c, (e, ...a) => { if (!ipcOk(e)) throw new Error('IPC reddedildi'); return fn(e, ...a); }); }
ipcMain.on('get-build', (e) => { e.returnValue = build(); });
// Güvenli saklama (Windows: DPAPI üzerinden safeStorage). Aşama A: şifreli kopya, düz metin uygulamada şimdilik korunur
const SECF = () => path.join(app.getPath('userData'), 'sec.json');
const secRead = () => { try { return JSON.parse(fs.readFileSync(SECF(), 'utf8')) || {}; } catch (x) { return {}; } };
const secK = (k) => /^[A-Za-z0-9_:.-]{1,80}$/.test(String(k || ''));
ipcMain.on('sec-put', (e, k, v) => { try { const { safeStorage } = require('electron'); if (!secK(k) || typeof v != 'string' || v.length > 8192 || !safeStorage.isEncryptionAvailable()) { e.returnValue = false; return; } const o = secRead(); o[k] = safeStorage.encryptString(v).toString('base64'); fs.writeFileSync(SECF(), JSON.stringify(o)); e.returnValue = true; } catch (x) { e.returnValue = false; } });
ipcMain.on('sec-get', (e, k) => { try { const { safeStorage } = require('electron'); const o = secRead(); e.returnValue = secK(k) && o[k] ? safeStorage.decryptString(Buffer.from(o[k], 'base64')) : null; } catch (x) { e.returnValue = null; } });
ipcMain.on('sec-del', (e, k) => { try { const o = secRead(); if (secK(k) && o[k]) { delete o[k]; fs.writeFileSync(SECF(), JSON.stringify(o)); } } catch (x) {} e.returnValue = true; });
ipcMain.handle('gpu-info', async () => { let f = {}, hz = 0; try { f = app.getGPUFeatureStatus(); hz = require('electron').screen.getPrimaryDisplay().displayFrequency; } catch (e) {} return { m: GP.m, a: gpA, l: GP.l, c: gpC, dev: await gpDev(), vd: f.video_decode, gc: f.gpu_compositing, hz, os: require('os').release() }; });
ipcMain.handle('gpu-set', (e, m) => { if (!GPL.includes(m)) return false; GP.m = m; GP.l = 0; gpSave(); return true; });
ipcMain.handle('relaunch', () => { if (process.env.PORTABLE_EXECUTABLE_FILE) return false; app.relaunch(); app.quit(); return true; });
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
  GP.n++; gpSave();   // pencere açılınca ya da düzgün kapanınca sıfırlanır
  Menu.setApplicationMenu(null);
  const win = new BrowserWindow({
    width: 1366, height: 820, minWidth: 900, minHeight: 560, title: 'EE TV',
    backgroundColor: '#0c0d0f', autoHideMenuBar: true, show: false,
    icon: path.join(__dirname, 'build', 'icon.png'),
    webPreferences: {
      webSecurity: false,            // IPTV sunucularına CORS engeli olmadan erişim (yalnızca yerel sayfa yüklenir)
      contextIsolation: true, sandbox: true, nodeIntegration: false,
      backgroundThrottling: false, spellcheck: false,
      preload: path.join(__dirname, 'preload.js')
    }
  });
  // sayfa süreci çökerse beyaz pencere kalmaz, uygulama kendini yeniden yükler
  let rgT = 0;
  win.webContents.on('render-process-gone', (e, d) => { const n = Date.now(); if (d.reason === 'clean-exit' || n - rgT < 20000) return; rgT = n; setTimeout(() => { if (!win.isDestroyed()) win.loadFile('index.html'); }, 400); });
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
  win.once('ready-to-show', () => { win.maximize(); win.show(); setTimeout(gpOk, 6000); setTimeout(gpWatch, 8000); });
  win.on('leave-full-screen', () => { try { win.webContents.send('fs-left'); } catch (x) {} });   // beyaz/boş pencere görünmeden, hazır olunca aç
  setTimeout(() => { if (!win.isDestroyed() && !win.isVisible()) win.show(); }, 4000);
  win.loadFile('index.html');
}

app.whenReady().then(() => {
  // tam ekran ve (yalnızca görüşmeye katılınca istenen) mikrofon/kamera izni verilir; diğer tüm izinler kapalı. Uygulama yalnızca kendi yerel sayfasını yükler
  const izin = (perm) => perm === 'fullscreen' || perm === 'media';
  session.defaultSession.setPermissionRequestHandler((wc, perm, cb) => cb(izin(perm) && (perm !== 'media' || /^file:/.test(wc.getURL()))));
  session.defaultSession.setPermissionCheckHandler((wc, perm) => izin(perm));
  createWindow();
});
app.on('web-contents-created', (e, c) => c.on('will-attach-webview', (ev) => ev.preventDefault()));
app.on('window-all-closed', () => app.quit());
app.on('before-quit', () => { gpOk(); for (const t of DLS.values()) { t.cancel = true; try { t.req && t.req.destroy(); } catch (x) {} try { fs.unlinkSync(t.part); } catch (x) {} } });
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
  gpu: () => ipcRenderer.invoke('gpu-info'),
  gpuSet: (m) => ipcRenderer.invoke('gpu-set', m),
  relaunch: () => ipcRenderer.invoke('relaunch'),
  onGpu: (cb) => ipcRenderer.on('gpu-note', () => cb()),
  secPut: (k, v) => ipcRenderer.sendSync('sec-put', k, v),
  secGet: (k) => ipcRenderer.sendSync('sec-get', k),
  secDel: (k) => ipcRenderer.sendSync('sec-del', k)
});
EEOF
mkdir -p app/src/main/res/drawable
cat > app/src/main/res/drawable/ic_fg.xml <<'EEOF'
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="108dp" android:height="108dp" android:viewportWidth="108" android:viewportHeight="108">
    <group android:translateX="24.6" android:translateY="24.9" android:scaleX="0.606" android:scaleY="0.606">
        <path android:fillColor="#8FB8FF" android:pathData="M12 10h46v12.5H24.5v7.75h10v12.5h-10v7.75h10V63H12z"/>
        <path android:fillColor="#4C8DFF" android:pathData="M39 33h46v12.5H51.5v7.75h26.8v12.5H51.5v7.75H85V86H39z"/>
    </group>
</vector>
EEOF
cat > app/src/main/res/drawable/ic_mono.xml <<'EEOF'
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="108dp" android:height="108dp" android:viewportWidth="108" android:viewportHeight="108">
    <group android:translateX="24.6" android:translateY="24.9" android:scaleX="0.606" android:scaleY="0.606">
        <path android:fillColor="#FFFFFFFF" android:pathData="M12 10h46v12.5H24.5v7.75h10v12.5h-10v7.75h10V63H12z"/>
        <path android:fillColor="#FFFFFFFF" android:pathData="M39 33h46v12.5H51.5v7.75h26.8v12.5H51.5v7.75H85V86H39z"/>
    </group>
</vector>
EEOF
base64 -d > app/src/main/res/drawable-xhdpi/tv_banner.png <<'EEOF'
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
EEOF
base64 -d > desktop/build/icon.png <<'EEOF'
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
AABJRU5ErkJggg==
EEOF
cp index.html app/src/main/assets/index.html
cp index.html desktop/index.html
cp watchparty.js partyui.js partyterms.js partycall.js appterms.js app/src/main/assets/
cp watchparty.js partyui.js partyterms.js partycall.js appterms.js desktop/
mkdir -p app/src/main/assets/fonts desktop/fonts && cp fonts/*.woff2 app/src/main/assets/fonts/ 2>/dev/null && cp fonts/*.woff2 desktop/fonts/ 2>/dev/null || true
esc() { printf '%s' "$1" | sed 's/[&|\\]/\\&/g'; }
R_URL=$(esc "${REPORT_URL:-}"); P_URL=$(esc "${PROXY_URL:-}"); W_URL=$(esc "${PARTY_URL:-}")
sed -i "s|__REPO__|${GITHUB_REPOSITORY:-}|g;s|__TELEGRAM__|${TELEGRAM:-}|g;s|__BUILD__|${GITHUB_RUN_NUMBER:-0}|g;s|__REPORT__|${R_URL}|g;s|__PROXY__|${P_URL}|g;s|__PARTY__|${W_URL}|g" app/src/main/assets/index.html desktop/index.html
sed -i "s|\"version\": \"1.0.0\"|\"version\": \"0.${GITHUB_RUN_NUMBER:-0}.0\"|" desktop/package.json
# Oynatıcı kütüphaneleri: sürüm ve içerik sabit. Özet tutmazsa sıradaki kaynağa geçilir, hiçbiri tutmazsa derleme durur.
indir() { # hedef sha256 adres...
  local f="$1" h="$2" u; shift 2
  for u in "$@"; do
    if curl -fsSL --retry 2 "$u" -o "$f" && echo "$h  $f" | sha256sum -c --status; then return 0; fi
    echo "UYARI: alınamadı ya da özeti tutmadı: $u"
  done
  rm -f "$f"; echo "HATA: $f doğrulanamadı, derleme durduruldu"; exit 1
}
indir app/src/main/assets/hls.min.js 484054e8cd03d3f6d1781fb7f402bdc318d8a4c527f933a95c624e27cc9a9470 https://cdnjs.cloudflare.com/ajax/libs/hls.js/1.5.17/hls.min.js https://cdn.jsdelivr.net/npm/hls.js@1.5.17/dist/hls.min.js
cp app/src/main/assets/hls.min.js desktop/hls.min.js 2>/dev/null || true
indir app/src/main/assets/mpegts.js e998f7a6cec5fcab56ac14e8c22d61a42565c1ebf7174b3fda078343eda6cab0 https://cdn.jsdelivr.net/npm/mpegts.js@1.8.0/dist/mpegts.js https://unpkg.com/mpegts.js@1.8.0/dist/mpegts.js
cp app/src/main/assets/mpegts.js desktop/mpegts.js 2>/dev/null || true

