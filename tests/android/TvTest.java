package com.eetv.app;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;
import static org.junit.Assert.fail;

import android.app.Instrumentation;
import android.content.Intent;
import android.graphics.Bitmap;
import android.os.SystemClock;
import android.util.Log;
import android.webkit.WebView;
import androidx.test.ext.junit.runners.AndroidJUnit4;
import androidx.test.platform.app.InstrumentationRegistry;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.lang.reflect.Field;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.HashSet;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import org.junit.Before;
import org.junit.FixMethodOrder;
import org.junit.Test;
import org.junit.runner.RunWith;
import org.junit.runners.MethodSorters;

/** Gerçek Android TV öykünücüsünde: TV oynatıcısı (Media3) ve telefondan liste ekleme sunucusu. Yayın: tests/android/yayin.js */
@RunWith(AndroidJUnit4.class)
@FixMethodOrder(MethodSorters.NAME_ASCENDING)
public class TvTest {
    static final String B = "http://10.0.2.2:8099", L = B + "/live/ali/gizli/";
    final Instrumentation in = InstrumentationRegistry.getInstrumentation();
    MainActivity a;
    WebView w;

    static void not(String s) { Log.i("EETEST", s); }

    String js(final String code) throws Exception {
        final String[] r = new String[1];
        final CountDownLatch c = new CountDownLatch(1);
        in.runOnMainSync(() -> w.evaluateJavascript("(function(){try{return " + code + "}catch(e){return 'HATA '+e.message}})()", v -> { r[0] = v; c.countDown(); }));
        if (!c.await(20, TimeUnit.SECONDS)) { tani(w); fail("js yanıt vermedi: " + code); }
        return r[0];
    }

    /** Sayfa yanıt vermeyince nedeni ayırt eder: motor çöküp yeniden mi açıldı, sayfa mı meşgul, uygulama mı arkada? */
    void tani(WebView eski) throws Exception {
        final CountDownLatch c = new CountDownLatch(1);
        final boolean[] yeni = new boolean[1];
        try { Field f = MainActivity.class.getDeclaredField("w"); f.setAccessible(true); final WebView y = (WebView) f.get(MainActivity.inst); yeni[0] = y != eski;
            in.runOnMainSync(() -> y.evaluateJavascript("1", v -> c.countDown())); } catch (Exception e) { not("TANI hata " + e); }
        boolean cevap = c.await(15, TimeUnit.SECONDS);
        not("TANI sayfa yenilendi=" + yeni[0] + " etkinlik yenilendi=" + (MainActivity.inst != a) + " odak=" + (a != null && a.hasWindowFocus()) + " sonradan yanıt=" + cevap);
        cek("takilma");
    }

    void bekle(String ad, String kosul, int sn) throws Exception {
        long end = SystemClock.uptimeMillis() + sn * 1000L;
        while (SystemClock.uptimeMillis() < end) { if ("true".equals(js("!!(" + kosul + ")"))) return; SystemClock.sleep(250); }
        cek("hata");
        throw new AssertionError(ad + " olmadı. durum: " + js("JSON.stringify({nv:A().nv,rs:NV.rs,err:NV.err,ci:A().ci,c:(A().cands||[]).map(x=>x.e),v:V().readyState,i:AB.nvInfo()})"));
    }

    Bitmap cek(String ad) throws Exception {
        Bitmap b = in.getUiAutomation().takeScreenshot();
        File f = new File(in.getTargetContext().getExternalFilesDir(null), ad + ".png");
        try (FileOutputStream o = new FileOutputStream(f)) { b.compress(Bitmap.CompressFormat.PNG, 90, o); }
        // Uygulama test sonunda kaldırılınca kendi klasörü silinir: CI için ayrıca ortak klasöre yaz
        try (InputStream i = new android.os.ParcelFileDescriptor.AutoCloseInputStream(in.getUiAutomation().executeShellCommand("screencap -p /sdcard/Download/eetest/" + ad + ".png"))) { while (i.read() >= 0) { } }
        return b.copy(Bitmap.Config.ARGB_8888, false);
    }

    /** Ekranın ortasında kaç farklı renk var? Test yayını renkli desendir; siyah/lacivert ekran 1-3 renk verir. */
    static int renk(Bitmap b) {
        HashSet<Integer> s = new HashSet<>();
        for (int y = b.getHeight() / 5; y < b.getHeight() * 3 / 5; y += 9)
            for (int x = b.getWidth() / 5; x < b.getWidth() * 4 / 5; x += 9) s.add(b.getPixel(x, y) & 0xF0F0F0);
        return s.size();
    }

    void ac(String url, String key) throws Exception {
        js("(document.querySelectorAll('dialog[open]').forEach(d=>d.close()),play({k:'live',g:'Ulusal',n:'Kanal',key:'" + key + "',u:'" + url + "'}),1)");
    }

    static String http(String m, String u, String body) throws Exception {
        HttpURLConnection c = (HttpURLConnection) new URL(u).openConnection();
        c.setRequestMethod(m);
        c.setConnectTimeout(5000);
        c.setReadTimeout(8000);
        if (body != null) { c.setDoOutput(true); c.getOutputStream().write(body.getBytes("UTF-8")); }
        int st = c.getResponseCode();
        InputStream i = st < 400 ? c.getInputStream() : c.getErrorStream();
        ByteArrayOutputStream o = new ByteArrayOutputStream();
        byte[] b = new byte[8192];
        for (int n; i != null && (n = i.read(b)) > 0; ) o.write(b, 0, n);
        return st + " " + o.toString("UTF-8");
    }

    @Before
    public void once() throws Exception {
        if (MainActivity.inst == null) in.startActivitySync(new Intent(in.getTargetContext(), MainActivity.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
        a = MainActivity.inst;
        Field f = MainActivity.class.getDeclaredField("w");
        f.setAccessible(true);
        w = (WebView) f.get(a);
        bekle("uygulama açılışı", "typeof play=='function'&&typeof NV=='object'&&!document.querySelector('#intro')", 60);
        // İlk açılışta kullanım koşulları gelir; kullanıcı gibi onaylanır (onaysız uygulamaya geçilemez)
        bekle("kullanım koşulları", "kosV||$('#kos').open", 20);
        if ("true".equals(js("$('#kos').open&&kosBek"))) { SystemClock.sleep(500); cek("0-kosullar"); js("($('#kosK').click(),1)"); bekle("koşullar onaylandı", "!$('#kos').open&&!!localStorage.eetvKos", 10); }
        js("(S.nv=1,S.hz='on',NV.bad.clear(),NV.re=[],1)");
    }

    @Test
    public void t1_ekranda_goruntu() throws Exception {
        not("motor " + js("navigator.userAgent"));
        assertEquals("TV olarak tanınıyor", "true", js("TV&&nvCan()"));
        ac(L + "50.ts", "k50");
        bekle("50 fps yayın", "A().nv&&NV.rs==4&&V().videoWidth==1280", 40);
        SystemClock.sleep(6000);
        String i = js("AB.nvInfo()");
        not("50fps " + i);
        assertTrue("kare hızı 50 ölçülüyor: " + i, "true".equals(js("Math.abs(nvI().f-50)<1")));
        assertTrue("kareler ilerliyor", "true".equals(js("nvI().n>100")));
        js("(M.classList.add('idle'),1)");
        SystemClock.sleep(700);
        int r = renk(cek("1-yayin"));
        not("renk " + r);
        assertTrue("görüntü ekranda görünüyor (renk " + r + ")", r > 12);
        js("(wake(),1)");
        SystemClock.sleep(500);
        cek("2-kumanda");
        not("rapor " + js("devText()"));
        assertFalse("raporda hesap yok", js("devText()").contains("gizli"));
    }

    @Test
    public void t2_kanal_degistirme_ve_duraklatma() throws Exception {
        ac(L + "25.ts", "k25");
        long t0 = SystemClock.uptimeMillis();
        bekle("25 fps yayın", "A().nv&&NV.rs==4&&cur.key=='k25'", 40);
        not("açılış ms " + (SystemClock.uptimeMillis() - t0));
        js("(document.querySelector('#bPlay').click(),1)");
        SystemClock.sleep(1500);
        String p1 = js("nvI().pos");
        SystemClock.sleep(1500);
        assertEquals("duraklayınca ilerlemiyor", p1, js("nvI().pos"));
        js("(document.querySelector('#bPlay').click(),1)");
        SystemClock.sleep(2500);
        assertFalse("devam ediyor", p1.equals(js("nvI().pos")));
        for (int i = 0; i < 6; i++) { ac(L + (i % 2 == 0 ? "50" : "25") + ".ts", "z" + i); SystemClock.sleep(700); }
        bekle("hızlı kanal geçişi", "A().nv&&NV.rs==4&&cur.key=='z5'", 40);
        SystemClock.sleep(1500);
        assertTrue("eski bağlantılar kapanıyor: " + http("GET", B + "/acik", null), http("GET", B + "/acik", null).equals("200 1"));
        ac(B + "/hls/a.m3u8", "hls");
        bekle("HLS yayın", "A().nv&&NV.rs==4&&V().videoWidth==1280", 40);
    }

    @Test
    public void t3_acilamayan_ve_kopan_yayin() throws Exception {
        ac(L + "kes.ts", "kes");
        bekle("kopacak yayın", "A().nv&&NV.rs==4", 40);
        // Media3 kopan bağlantıyı aynı oynatıcı içinde yeniler (olmazsa arayüz yeniden açar): sunucuya ikinci istek gelmeli ve görüntü akmalı
        long son = SystemClock.uptimeMillis() + 40000;
        while (!http("GET", B + "/kesn", null).equals("200 2") && SystemClock.uptimeMillis() < son) SystemClock.sleep(500);
        assertEquals("kopunca yeniden bağlanıyor", "200 2", http("GET", B + "/kesn", null));
        String n0 = js("nvI().n");
        SystemClock.sleep(6000);
        bekle("kopmadan sonra sürüyor", "A().nv&&NV.rs==4&&nvI().n>" + n0 + "+50", 30);
        assertTrue("kopmadan sonra görüntü var", renk(cek("7-kopma-sonrasi")) > 12);
        ac(L + "red.ts", "red");
        bekle("sunucu reddi bildiriliyor", "/403/.test(NV.err)&&!A().nv", 40);
        ac(L + "ac3.ts", "ac3");
        bekle("ses çözülemezse ya da çözülürse karar veriliyor", "cur.key=='ac3'&&(NV.rs==4||A().ci>0||/CODEC/.test(NV.err))", 40);
        not("ac3 " + js("JSON.stringify([A().nv,NV.err,A().ci])"));
    }

    // GEÇİCİ: takılmayı yakalamak için
    @Test
    public void t3b_ses_cozulemez_tekrar() throws Exception {
        for (int i = 0; i < 12; i++) {
            ac(L + "ac3.ts", "ac3" + i);
            bekle("ac3 " + i, "cur.key=='ac3" + i + "'&&(NV.rs==4||A().ci>0||/CODEC/.test(NV.err))", 40);
            long b = SystemClock.uptimeMillis() + 6000, en = 0;
            while (SystemClock.uptimeMillis() < b) { long t = SystemClock.uptimeMillis(); js("1"); en = Math.max(en, SystemClock.uptimeMillis() - t); SystemClock.sleep(100); }
            not("ac3 tekrar " + i + " en uzun yanıt ms " + en + " " + js("JSON.stringify([A().ci,(A().cands||[]).map(x=>x.e),A().bad])"));
        }
    }

    @Test
    public void t4_arka_plan_ve_kapanis() throws Exception {
        ac(L + "50.ts", "k50b");
        bekle("yayın", "A().nv&&NV.rs==4", 40);
        in.getUiAutomation().performGlobalAction(android.accessibilityservice.AccessibilityService.GLOBAL_ACTION_HOME);
        SystemClock.sleep(3000);
        assertEquals("arka planda bağlantı yok", "200 0", http("GET", B + "/acik", null));
        in.getTargetContext().startActivity(new Intent(in.getTargetContext(), MainActivity.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
        bekle("dönünce sürüyor", "A().nv&&NV.rs==4", 40);
        SystemClock.sleep(1500);
        assertTrue("dönünce görüntü var", renk(cek("3-donus")) > 12);
        js("(stopAll(),setFull(false),1)");
        SystemClock.sleep(1500);
        assertEquals("kapanınca bağlantı yok", "200 0", http("GET", B + "/acik", null));
        assertEquals("kapanınca sayfa eski hâlinde", "false", js("document.documentElement.classList.contains('nv')"));
        cek("4-ana");
    }

    @Test
    public void t5_telefondan_ekleme() throws Exception {
        js("(openDlg('menu'),pushPg('tel'),1)");
        bekle("karekod", "TEL.u&&document.querySelector('#prQ svg')", 10);
        cek("5-karekod");
        String u = js("TEL.u").replace("\"", "");
        not("adres " + u.replaceAll("/[A-Z0-9]{6}$", "/******"));
        assertTrue("sayfa açılıyor", http("GET", u, null).startsWith("200 <!DOCTYPE html>"));
        assertTrue(http("POST", u, "{\"t\":\"url\",\"a\":\"Deneme\",\"u\":\"" + B + "/liste.m3u\"}\n").startsWith("200 {\"n\":1}"));
        bekle("liste eklendi", "S.lists.some(l=>l.name=='Deneme')", 30);
        SystemClock.sleep(600);
        assertTrue("telefona sonuç", http("GET", u + "/s", null).contains("\"ok\""));
        cek("6-liste");
    }

    /** Ekranda duran bildirimlerden başlığı verilenin metni (yoksa null). */
    String bildirim(String baslik, int sn) {
        android.app.NotificationManager nm = (android.app.NotificationManager) in.getTargetContext().getSystemService(android.content.Context.NOTIFICATION_SERVICE);
        long son = SystemClock.uptimeMillis() + sn * 1000L;
        do {
            for (android.service.notification.StatusBarNotification b : nm.getActiveNotifications())
                if (baslik.contentEquals(String.valueOf(b.getNotification().extras.getCharSequence("android.title")))) return String.valueOf(b.getNotification().extras.getCharSequence("android.text"));
            SystemClock.sleep(500);
        } while (SystemClock.uptimeMillis() < son);
        return null;
    }

    @Test
    public void t6_bildirimler() throws Exception {
        android.content.Context c = in.getTargetContext();
        js("(stopAll(),setFull(false),1)");
        long s = System.currentTimeMillis() + 9000;
        js("(AB.bilKur(JSON.stringify([{s:" + s + ",e:" + (s + 600000) + ",t:'Aksam Filmi',x:'Kanal Bir'},{s:" + (s + 3600000) + ",e:" + (s + 7200000) + ",t:'Sonraki',x:'Kanal'}]),'Bildirimler'),1)");
        js("(AB.secPut('bil_dizi',JSON.stringify([{u:'" + B + "/player_api.php?username=ali&password=gizli&action=get_series_info&series_id=5',n:'Uzun Yol',s:1,e:4,m:'Yeni'}])),1)");
        in.getUiAutomation().performGlobalAction(android.accessibilityservice.AccessibilityService.GLOBAL_ACTION_HOME);
        SystemClock.sleep(2000);
        assertEquals("erken bildirim yok", null, bildirim("Aksam Filmi", 0));
        assertEquals("uygulama arkadayken program bildirimi", "Kanal Bir", bildirim("Aksam Filmi", 30));
        assertEquals("zamanı gelmeyen bekliyor", 1, Bil.liste(c).length());
        Bil.dizi(c, true);
        not("is " + sh("cmd jobscheduler run -f com.eetv.app " + Bil.IS));
        assertEquals("yeni bölüm bildirimi", "Yeni · S2 B2", bildirim("Uzun Yol", 30));
        assertTrue("açılışta haber verilecek", Bil.yeni(c));
        ((android.app.NotificationManager) c.getSystemService(android.content.Context.NOTIFICATION_SERVICE)).cancelAll();
        sh("cmd jobscheduler run -f com.eetv.app " + Bil.IS);
        assertEquals("aynı bölüm ikinci kez bildirilmiyor", null, bildirim("Uzun Yol", 8));
        Bil.dizi(c, false);
        Bil.kur(c, "[]", "");
        js("(AB.secDel('bil_dizi'),1)");
        c.startActivity(new Intent(c, MainActivity.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
        SystemClock.sleep(2000);
    }

    String sh(String k) throws Exception {
        ByteArrayOutputStream o = new ByteArrayOutputStream();
        byte[] b = new byte[2048];
        try (InputStream i = new android.os.ParcelFileDescriptor.AutoCloseInputStream(in.getUiAutomation().executeShellCommand(k))) { for (int n; (n = i.read(b)) > 0; ) o.write(b, 0, n); }
        return o.toString("UTF-8").trim();
    }
}
