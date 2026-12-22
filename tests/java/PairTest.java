package com.eetv.app;

import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import java.io.File;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.ConcurrentLinkedQueue;

/** tests/telefon.js için: gerçek PairServer sınıfını bilgisayarda çalıştırır, Android köprüsünün yerini küçük bir denetim adresi alır. */
public class PairTest {
    static PairServer p;

    static void out(HttpExchange x, String s) throws java.io.IOException {
        byte[] b = s.getBytes(StandardCharsets.UTF_8);
        x.getResponseHeaders().set("Access-Control-Allow-Origin", "*");
        x.sendResponseHeaders(200, b.length == 0 ? -1 : b.length);
        x.getResponseBody().write(b);
        x.close();
    }

    public static void main(String[] a) throws Exception {
        final ConcurrentLinkedQueue<String> ev = new ConcurrentLinkedQueue<>();
        final File tmp = new File(a[0], "pair.tmp");
        HttpServer h = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        h.createContext("/", x -> {
            String body = new String(x.getRequestBody().readAllBytes(), StandardCharsets.UTF_8), u = x.getRequestURI().getPath();
            if (u.equals("/start")) {
                if (p != null) p.stop();
                p = new PairServer(tmp, body, (k, n) -> ev.add("[\"" + k + "\"," + n + "]"));
                String r = p.start();
                if (r == null) p = null;
                out(x, r == null ? "" : r);
            } else if (u.equals("/reply")) { if (p != null) p.reply(body); out(x, ""); }
            else if (u.equals("/stop")) { if (p != null) p.stop(); p = null; out(x, ""); }
            else if (u.equals("/tmp")) out(x, String.valueOf(tmp.exists()));
            else { StringBuilder b = new StringBuilder("["); for (String s; (s = ev.poll()) != null; ) b.append(b.length() > 1 ? "," : "").append(s); out(x, b + "]"); }
        });
        h.start();
        System.out.println(h.getAddress().getPort());
    }
}
