#!/bin/bash
set -e
# Otagora: Android + Windows proje dosyalarini olusturur (index.html ile ayni klasorde calistirilir)
mkdir -p app/src/main/assets app/src/main/java/com/eetv/app app/src/main/res/drawable app/src/main/res/drawable-nodpi app/src/main/res/drawable-xhdpi app/src/main/res/mipmap-anydpi-v26 app/src/main/res/values app/src/main/res/xml desktop/build
cat > settings.gradle <<'EEOF'
pluginManagement {
    repositories { google(); mavenCentral(); gradlePluginPortal() }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories { google(); mavenCentral() }
}
rootProject.name = 'Otagora'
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
    <!-- Program hatırlatıcı (tam saatinde) ve cihaz yeniden başlayınca yeniden kurulması -->
    <uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM"/>
    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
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
        <service android:name=".BilIs" android:exported="false" android:permission="android.permission.BIND_JOB_SERVICE"/>
        <receiver android:name=".Bil" android:exported="false">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.TIME_SET"/>
            </intent-filter>
        </receiver>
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
    <string name="app_name">Otagora</string>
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
    <color name="ic_bg">#15161A</color>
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
    static volatile boolean gor = false; // uygulama ekranda mı (ekrandaysa bildirimi arayüz kendisi gösterir)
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
        gor = false;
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
        gor = true;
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
                toastLong("Açılan ekranda Otagora için \"Bu kaynaktan izin ver\" seçeneğini aç ve geri dön; kurulum kendiliğinden başlar");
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
                        toastLong("Bilinmeyen kaynaklar ayarından Otagora'ya izin ver ve geri dön");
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

        // ---- Otagora indirici (DlService)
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
                    catch (Exception e) { toastLong("Dosyalar: İndirilenler / Otagora klasöründe"); }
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
                    try { ((ClipboardManager) getSystemService(CLIPBOARD_SERVICE)).setPrimaryClip(ClipData.newPlainText("Otagora", text)); } catch (Exception e) { }
                }
            });
        }

        @JavascriptInterface
        public boolean isTv() { return tvMode(); }
        // ---- bildirimler: program hatırlatıcı ve yeni bölüm (Bil.java)
        @JavascriptInterface
        public void bilKur(String json, String kanal) { Bil.kur(getApplicationContext(), json, kanal); }
        @JavascriptInterface
        public void bilDizi(boolean on) { Bil.dizi(getApplicationContext(), on && !tvMode()); }
        @JavascriptInterface
        public boolean bilYeni() { return Bil.yeni(getApplicationContext()); }
        /** ok: bildirim gösterilebilir, sor: izin penceresi açıldı, yok: izin kapalı, tv: televizyon bildirimleri göstermeyebilir */
        @JavascriptInterface
        public String bilIzin() {
            if (tvMode()) return "tv";
            android.app.NotificationManager nm = (android.app.NotificationManager) getSystemService(NOTIFICATION_SERVICE);
            if (nm != null && nm.areNotificationsEnabled()) return "ok";
            if (Build.VERSION.SDK_INT < 33 || getSharedPreferences("eetv", 0).getBoolean("askedN", false)) return "yok";
            getSharedPreferences("eetv", 0).edit().putBoolean("askedN", true).apply();
            runOnUiThread(() -> requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, 11));
            return "sor";
        }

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
            return x.length() == 0 ? "Otagora" : x;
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
                        r.setDescription("Otagora");
                        r.setAllowedOverMetered(true);
                        r.setAllowedOverRoaming(true);
                        r.setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED);
                        try { r.setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, "Otagora/" + fn); }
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
                            cv.put(MediaStore.Downloads.RELATIVE_PATH, "Download/Otagora");
                            Uri out = getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, cv);
                            if (out == null) throw new Exception("uri");
                            os = getContentResolver().openOutputStream(out);
                        } else {
                            if (checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED) {
                                runOnUiThread(new Runnable() { @Override public void run() { storageOk(); } });
                                return;
                            }
                            File d = new File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), "Otagora");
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
cat > app/src/main/java/com/eetv/app/Bil.java <<'EEOF'
package com.eetv.app;

import android.app.AlarmManager;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.job.JobInfo;
import android.app.job.JobScheduler;
import android.content.BroadcastReceiver;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.os.Build;
import org.json.JSONArray;
import org.json.JSONObject;

/** Program hatırlatıcı: uygulama kapalıyken de başlangıç saatinde bildirim. Kayıtta yalnızca ad ve saat vardır, yayın adresi yoktur. */
public class Bil extends BroadcastReceiver {
    static final String P = "eetv_bil", CH = "hatirlat", ACT = "com.eetv.app.HATIRLAT";
    static final int IS = 4101;

    @Override
    public void onReceive(Context c, Intent i) {
        if (i != null && ACT.equals(i.getAction())) cal(c.getApplicationContext()); else sonraki(c.getApplicationContext());
    }

    static SharedPreferences p(Context c) { return c.getSharedPreferences(P, 0); }

    static JSONArray liste(Context c) {
        try { return new JSONArray(p(c).getString("r", "[]")); } catch (Exception e) { return new JSONArray(); }
    }

    static synchronized void kur(Context c, String json, String kanal) {
        try { new JSONArray(json); } catch (Exception e) { return; }
        SharedPreferences.Editor d = p(c).edit().putString("r", json);
        if (kanal != null && kanal.length() > 0) d.putString("ch", kanal);
        d.commit();
        sonraki(c);
    }

    /** En yakın hatırlatıcı için tek alarm. */
    static synchronized void sonraki(Context c) {
        AlarmManager am = (AlarmManager) c.getSystemService(Context.ALARM_SERVICE);
        if (am == null) return;
        PendingIntent pi = PendingIntent.getBroadcast(c, 1, new Intent(c, Bil.class).setAction(ACT), PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        am.cancel(pi);
        long now = System.currentTimeMillis(), en = Long.MAX_VALUE;
        JSONArray a = liste(c);
        for (int i = 0; i < a.length(); i++) {
            JSONObject o = a.optJSONObject(i);
            if (o != null && o.optLong("e") > now) en = Math.min(en, Math.max(o.optLong("s"), now + 1000));
        }
        if (en == Long.MAX_VALUE) return;
        try {
            if (Build.VERSION.SDK_INT < 31 || am.canScheduleExactAlarms()) { am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, en, pi); return; }
        } catch (SecurityException e) { }
        am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, en, pi);
    }

    static synchronized void cal(Context c) {
        long now = System.currentTimeMillis();
        JSONArray a = liste(c), kalan = new JSONArray();
        for (int i = 0; i < a.length(); i++) {
            JSONObject o = a.optJSONObject(i);
            if (o == null || o.optLong("e") <= now) continue;
            if (o.optLong("s") > now + 15000) { kalan.put(o); continue; }
            if (!MainActivity.gor) goster(c, 5000 + Math.abs((o.optString("t") + o.optLong("s")).hashCode() % 900), o.optString("t"), o.optString("x"));
        }
        p(c).edit().putString("r", kalan.toString()).commit();
        sonraki(c);
    }

    static void goster(Context c, int id, String baslik, String metin) {
        try {
            NotificationManager nm = (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE);
            nm.createNotificationChannel(new NotificationChannel(CH, p(c).getString("ch", "Otagora"), NotificationManager.IMPORTANCE_HIGH));
            Intent o = new Intent(c, MainActivity.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            nm.notify(id, new Notification.Builder(c, CH).setSmallIcon(R.drawable.ic_mono).setContentTitle(baslik).setContentText(metin)
                .setAutoCancel(true).setContentIntent(PendingIntent.getActivity(c, 2, o, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE)).build());
        } catch (Exception e) { }
    }

    /** Günde bir kez yeni bölüm kontrolü (kullanıcı açtıysa). Zaten kuruluysa süresi baştan başlamaz. */
    static synchronized void dizi(Context c, boolean on) {
        JobScheduler js = (JobScheduler) c.getSystemService(Context.JOB_SCHEDULER_SERVICE);
        if (js == null) return;
        if (!on) { js.cancel(IS); return; }
        if (js.getPendingJob(IS) != null) return;
        js.schedule(new JobInfo.Builder(IS, new ComponentName(c, BilIs.class)).setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
            .setRequiresBatteryNotLow(true).setPersisted(true).setPeriodic(24 * 3600000L).build());
    }

    static boolean yeni(Context c) {
        boolean y = p(c).getBoolean("yeni", false);
        if (y) p(c).edit().remove("yeni").commit();
        return y;
    }
}
EEOF
cat > app/src/main/java/com/eetv/app/BilIs.java <<'EEOF'
package com.eetv.app;

import android.app.job.JobParameters;
import android.app.job.JobService;
import android.content.Context;
import android.util.Base64;
import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.Iterator;
import org.json.JSONArray;
import org.json.JSONObject;

/** İzlenen dizilerin son bölümüne günde bir kez bakar. Adresler Keystore ile şifreli kayıttan okunur, hiçbir yere yazılmaz. */
public class BilIs extends JobService {
    private volatile boolean dur;

    @Override
    public boolean onStartJob(final JobParameters p) {
        dur = false;
        new Thread(() -> {
            try { bak(getApplicationContext()); } catch (Exception e) { }
            if (!dur) jobFinished(p, false);
        }, "bil").start();
        return true;
    }

    @Override
    public boolean onStopJob(JobParameters p) { dur = true; return false; }

    static String coz(Context c) {
        try {
            String s = c.getSharedPreferences("eetv_sec", 0).getString("bil_dizi", null);
            if (s == null) return "[]";
            int i = s.indexOf(':');
            java.security.KeyStore ks = java.security.KeyStore.getInstance("AndroidKeyStore");
            ks.load(null);
            javax.crypto.Cipher x = javax.crypto.Cipher.getInstance("AES/GCM/NoPadding");
            x.init(javax.crypto.Cipher.DECRYPT_MODE, ks.getKey("eetv_sec", null), new javax.crypto.spec.GCMParameterSpec(128, Base64.decode(s.substring(0, i), Base64.NO_WRAP)));
            return new String(x.doFinal(Base64.decode(s.substring(i + 1), Base64.NO_WRAP)), "UTF-8");
        } catch (Exception e) { return "[]"; }
    }

    private void bak(Context c) throws Exception {
        if (MainActivity.gor) return; // uygulama açıkken arayüz kendisi bakar
        JSONArray a = new JSONArray(coz(c));
        for (int i = 0; i < a.length() && !dur; i++) {
            JSONObject o = a.getJSONObject(i);
            int[] son;
            try { son = sonBolum(new JSONObject(al(o.getString("u")))); } catch (Exception e) { continue; }
            String ad = o.optString("n"), an = "s_" + Integer.toHexString(o.getString("u").hashCode());
            int bilinen = Math.max(o.optInt("s") * 100000 + o.optInt("e"), Bil.p(c).getInt(an, 0)), b = son[0] * 100000 + son[1];
            if (b <= bilinen) continue;
            Bil.p(c).edit().putInt(an, b).putBoolean("yeni", true).commit();
            if (!MainActivity.gor) Bil.goster(c, 6000 + Math.abs(an.hashCode() % 900), ad, o.optString("m") + " · S" + son[0] + " B" + son[1]);
        }
    }

    /** {sezon, bölüm}: sağlayıcı bölümleri {"1":[..]} ya da [[..],[..]] biçiminde verebilir. */
    static int[] sonBolum(JSONObject j) {
        int[] r = {0, 0};
        Object e = j.opt("episodes");
        if (e instanceof JSONObject) {
            for (Iterator<String> k = ((JSONObject) e).keys(); k.hasNext(); ) { String s = k.next(); tara(((JSONObject) e).optJSONArray(s), s, r); }
        } else if (e instanceof JSONArray) {
            for (int i = 0; i < ((JSONArray) e).length(); i++) tara(((JSONArray) e).optJSONArray(i), "" + i, r);
        }
        return r;
    }

    private static void tara(JSONArray a, String k, int[] r) {
        for (int i = 0; a != null && i < a.length(); i++) {
            JSONObject o = a.optJSONObject(i);
            if (o == null) continue;
            int s, b = o.optInt("episode_num");
            try { s = o.optInt("season", Integer.parseInt(k)); } catch (Exception e) { s = o.optInt("season"); }
            if (b > 0 && (s > r[0] || (s == r[0] && b > r[1]))) { r[0] = s; r[1] = b; }
        }
    }

    private String al(String u) throws Exception {
        HttpURLConnection c = (HttpURLConnection) new URL(u).openConnection();
        c.setConnectTimeout(15000);
        c.setReadTimeout(20000);
        c.setRequestProperty("User-Agent", "VLC/3.0.20 LibVLC/3.0.20");
        try {
            if (c.getResponseCode() != 200) throw new Exception("http");
            ByteArrayOutputStream o = new ByteArrayOutputStream();
            byte[] b = new byte[16384];
            try (InputStream i = c.getInputStream()) {
                for (int n; (n = i.read(b)) > 0; ) { o.write(b, 0, n); if (dur || o.size() > 4194304) throw new Exception("boyut"); }
            }
            return o.toString("UTF-8");
        } finally { c.disconnect(); }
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

// Otagora indirici: sistem indirme yöneticisine bağlı kalmadan çalışır.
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
        if (a == null) return b.setContentTitle("Otagora").setContentText("İndirmeler hazırlanıyor").build();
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
            cv.put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/Otagora");
            cv.put(MediaStore.Downloads.IS_PENDING, 1);
            t.uri = getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, cv);
            if (t.uri == null) throw new HttpFail(1007);
            t.os = getContentResolver().openOutputStream(t.uri, "w");
            t.where = "İndirilenler/Otagora";
        } else {
            File d;
            if (checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) == PackageManager.PERMISSION_GRANTED)
                d = new File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), "Otagora");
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
  "description": "Otagora - IPTV oynatıcı",
  "main": "main.js",
  "author": "EE",
  "scripts": { "start": "electron .", "dist": "electron-builder --win portable nsis --publish never" },
  "devDependencies": { "electron": "^33.2.0", "electron-builder": "^25.1.8" },
  "build": {
    "appId": "com.eetv.app",
    "productName": "Otagora",
    "files": ["main.js", "preload.js", "index.html", "watchparty.js", "partyui.js", "partyterms.js", "partycall.js", "partyprofil.js", "appterms.js", "hls.min.js", "mpegts.js", "fonts/**", "build/icon.png"],
    "win": { "target": ["portable", "nsis"], "icon": "build/icon.png" },
    "portable": { "artifactName": "Otagora.exe" },
    "nsis": { "oneClick": false, "allowToChangeInstallationDirectory": true, "artifactName": "Otagora-Setup.exe" }
  }
}
EEOF
cat > desktop/main.js <<'EEOF'
const { app, BrowserWindow, Menu, Tray, shell, ipcMain, session, net } = require('electron');
const fs = require('fs'), path = require('path'), https = require('https'), http = require('http'), crypto = require('crypto');
const { spawn } = require('child_process');

app.commandLine.appendSwitch('enable-blink-features', 'AudioVideoTracks'); // dublaj (ses izi) seçimi
app.commandLine.appendSwitch('autoplay-policy', 'no-user-gesture-required');
// akıcılık: arka planda yavaşlamayı kapat. Sürücü kara listesini yok sayma ve zero-copy bilerek yok: bazı ekran kartlarında görüntü titremesi yapar
app.commandLine.appendSwitch('enable-gpu-rasterization');
app.commandLine.appendSwitch('disable-renderer-backgrounding');
app.commandLine.appendSwitch('disable-background-timer-throttling');

// package.json "name" (ee-tv), appId ve applicationId eski adla kalır: ayar klasörü, güncelleme ve kullanıcının listeleri bunlara bağlı
if (!app.requestSingleInstanceLock()) { app.quit(); }

// Arka planda çalışma: pencere kapatılınca uygulama bildirim alanında bekler (hatırlatıcı ve yeni bölüm bildirimi). Varsayılan açık, ayarlardan kapatılır.
// Gizlenirken sayfa yeniden yüklenir: yayın, oda ve görüşme (mikrofon/kamera) kesin olarak kapanır, bellek boşalır.
const BGF = () => path.join(app.getPath('userData'), 'arka.json');
let BG = { on: true, start: false, told: false };
try { const o = JSON.parse(fs.readFileSync(BGF(), 'utf8')); BG = { on: o.on !== false, start: !!o.start, told: !!o.told }; } catch (e) {}
const bgSave = () => { try { fs.mkdirSync(path.dirname(BGF()), { recursive: true }); fs.writeFileSync(BGF(), JSON.stringify(BG)); } catch (e) {} };
let W = null, TR = null, cikis = false, gizli = BG.on && process.argv.includes('--arka');
let BT = { ac: "Otagora'yı aç", cik: 'Çıkış', not: 'Otagora arka planda çalışıyor. Tamamen kapatmak için saatin yanındaki simgeye sağ tıkla.' };
app.on('before-quit', () => { cikis = true; });
app.on('second-instance', () => bgGoster());
function bgGoster() {
  if (!W || W.isDestroyed()) return;
  gizli = false;
  if (W.isMinimized()) W.restore();
  if (!W.isVisible()) { W.maximize(); W.show(); }
  W.focus();
  try { W.webContents.send('bg-show'); } catch (e) {}
}
function bgTepsi() {
  if (!BG.on) { if (TR) { TR.destroy(); TR = null; } return; }
  try {
    if (!TR) { TR = new Tray(require('electron').nativeImage.createFromPath(path.join(__dirname, 'build', 'icon.png')).resize({ width: 32, height: 32 })); TR.on('click', bgGoster); }
    TR.setToolTip('Otagora');
    TR.setContextMenu(Menu.buildFromTemplate([{ label: BT.ac, click: bgGoster }, { type: 'separator' }, { label: BT.cik, click: () => app.quit() }]));
  } catch (e) { TR = null; }
}
function bgGizle() {
  gizli = true;
  if (W.isFullScreen()) W.setFullScreen(false);
  W.hide();
  W.webContents.reload();
  if (BG.told) return;
  BG.told = true; bgSave();
  const { Notification } = require('electron');
  if (Notification.isSupported()) { const n = new Notification({ title: 'Otagora', body: BT.not, icon: path.join(__dirname, 'build', 'icon.png') }); n.on('click', bgGoster); n.show(); }
}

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
const tmpFile = () => path.join(app.getPath('temp'), process.env.PORTABLE_EXECUTABLE_FILE ? 'Otagora-update.exe' : 'Otagora-Setup-update.exe');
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
ipcMain.on('bg-get', (e) => { e.returnValue = { on: BG.on, start: BG.start, arka: gizli, tasinir: !!process.env.PORTABLE_EXECUTABLE_FILE }; });
ipcMain.on('bg-txt', (e, t) => { if (!t) return; for (const k of ['ac', 'cik', 'not']) if (t[k]) BT[k] = String(t[k]).slice(0, 200); bgTepsi(); });
ipcMain.handle('bg-set', (e, k, v) => {
  if (k === 'on') { BG.on = !!v; if (!v) BG.start = false; } else if (k === 'start' && !process.env.PORTABLE_EXECUTABLE_FILE) BG.start = !!v && BG.on; else return false;
  bgSave(); bgTepsi();
  if (app.isPackaged && !process.env.PORTABLE_EXECUTABLE_FILE) { try { app.setLoginItemSettings({ openAtLogin: BG.start, args: ['--arka'] }); } catch (x) {} }
  return { on: BG.on, start: BG.start };
});
// Masaüstü bildirimi (uygulama açıkken, pencere arkadayken): tıklanınca pencere öne gelir
app.setAppUserModelId('com.eetv.app');
ipcMain.handle('notify', (e, a, b) => {
  const { Notification } = require('electron');
  if (!Notification.isSupported()) return false;
  const n = new Notification({ title: String(a || 'Otagora').slice(0, 120), body: String(b || '').slice(0, 200), icon: path.join(__dirname, 'build', 'icon.png') });
  n.on('click', bgGoster);
  n.show();
  return true;
});
let psb = -1;
ipcMain.on('playing', (e, on) => { const { powerSaveBlocker } = require('electron'); if (on && psb < 0) psb = powerSaveBlocker.start('prevent-display-sleep'); else if (!on && psb >= 0) { powerSaveBlocker.stop(psb); psb = -1; } });
ipcMain.handle('fs-toggle', (e) => { const w = BrowserWindow.fromWebContents(e.sender); if (w) w.setFullScreen(!w.isFullScreen()); return w ? w.isFullScreen() : false; });

// ---- içerik indirme (İndirilenler/Otagora)
const safeName = (n) => String(n || 'Otagora').replace(/[\\/:*?"<>|\x00-\x1f]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, 120) || 'Otagora';
const dlDir = () => { const d = path.join(app.getPath('downloads'), 'Otagora'); fs.mkdirSync(d, { recursive: true }); return d; };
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
// ---- Otagora indirici: yönlendirme izler, kopunca kaldığı yerden sürer, reddedilince farklı kimlikle dener, m3u8 akışını birleştirir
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
ipcMain.handle('dl-show', (e, p) => { try { if (p && typeof p === 'string' && [dlDir(), path.join(app.getPath('downloads'), 'EE TV')].some((d) => p.startsWith(d)) && fs.existsSync(p)) shell.showItemInFolder(p); else shell.openPath(dlDir()); } catch (x) {} });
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
    width: 1366, height: 820, minWidth: 900, minHeight: 560, title: 'Otagora',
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
  W = win;
  win.on('close', (e) => { if (cikis || !BG.on || !TR) return; e.preventDefault(); if (!gizli) bgGizle(); });
  for (const o of ['query-session-end', 'session-end']) win.on(o, () => { cikis = true; });   // Windows kapanırken bekletme
  win.once('ready-to-show', () => { if (!gizli) { win.maximize(); win.show(); } setTimeout(gpOk, 6000); setTimeout(gpWatch, 8000); });
  win.on('leave-full-screen', () => { try { win.webContents.send('fs-left'); } catch (x) {} });   // beyaz/boş pencere görünmeden, hazır olunca aç
  setTimeout(() => { if (!win.isDestroyed() && !win.isVisible() && !gizli) win.show(); }, 4000);
  win.loadFile('index.html');
}

app.whenReady().then(() => {
  // tam ekran ve (yalnızca görüşmeye katılınca istenen) mikrofon/kamera izni verilir; diğer tüm izinler kapalı. Uygulama yalnızca kendi yerel sayfasını yükler
  const izin = (perm) => perm === 'fullscreen' || perm === 'media';
  session.defaultSession.setPermissionRequestHandler((wc, perm, cb) => cb(izin(perm) && (perm !== 'media' || /^file:/.test(wc.getURL()))));
  session.defaultSession.setPermissionCheckHandler((wc, perm) => izin(perm));
  createWindow();
  bgTepsi();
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
  notify: (a, b) => ipcRenderer.invoke('notify', a, b),
  bg: ipcRenderer.sendSync('bg-get'),
  bgSet: (k, v) => ipcRenderer.invoke('bg-set', k, v),
  bgTxt: (t) => ipcRenderer.send('bg-txt', t),
  onBgShow: (cb) => ipcRenderer.on('bg-show', () => cb()),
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
    <group android:translateX="24.9" android:translateY="26" android:scaleX="0.606" android:scaleY="0.606">
        <path android:strokeColor="#F6D9A8" android:strokeWidth="6.5" android:strokeLineCap="round" android:strokeLineJoin="round" android:pathData="M40 14l8 13 8-13"/>
        <path android:fillColor="#EF7155" android:fillType="evenOdd" android:pathData="M44.3 32.5a4.4 4.4 0 0 1 7.4 0C60 46 70 60 82 73c2.6 3 1 7-3 7H17c-4 0-5.6-4-3-7 12-13 22-27 30.3-40.5zM41.5 52v19a1.8 1.8 0 0 0 2.7 1.5l16-9.5a1.8 1.8 0 0 0 0-3l-16-9.5a1.8 1.8 0 0 0-2.7 1.5z"/>
    </group>
</vector>
EEOF
cat > app/src/main/res/drawable/ic_mono.xml <<'EEOF'
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="108dp" android:height="108dp" android:viewportWidth="108" android:viewportHeight="108">
    <group android:translateX="24.9" android:translateY="26" android:scaleX="0.606" android:scaleY="0.606">
        <path android:strokeColor="#FFFFFFFF" android:strokeWidth="6.5" android:strokeLineCap="round" android:strokeLineJoin="round" android:pathData="M40 14l8 13 8-13"/>
        <path android:fillColor="#FFFFFFFF" android:fillType="evenOdd" android:pathData="M44.3 32.5a4.4 4.4 0 0 1 7.4 0C60 46 70 60 82 73c2.6 3 1 7-3 7H17c-4 0-5.6-4-3-7 12-13 22-27 30.3-40.5zM41.5 52v19a1.8 1.8 0 0 0 2.7 1.5l16-9.5a1.8 1.8 0 0 0 0-3l-16-9.5a1.8 1.8 0 0 0-2.7 1.5z"/>
    </group>
</vector>
EEOF
base64 -d > app/src/main/res/drawable-xhdpi/tv_banner.png <<'EEOF'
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
240O/fNVfgoAAAAASUVORK5CYII=
EEOF
base64 -d > desktop/build/icon.png <<'EEOF'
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
EEOF
cp index.html app/src/main/assets/index.html
cp index.html desktop/index.html
cp watchparty.js partyui.js partyterms.js partycall.js partyprofil.js appterms.js app/src/main/assets/
cp watchparty.js partyui.js partyterms.js partycall.js partyprofil.js appterms.js desktop/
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

