---
name: application-performance-engineering
description: EE TV uygulamasında algoritma karmaşıklığı, bellek, CPU, DOM çizimi, XMLTV/EPG ayrıştırma, video oynatma, ağ, Android WebView ve Electron performansını ölçer ve değerlendirir. Uygulama yavaş, donuyor, kendini yeniden başlatıyor, yayın takılıyor ya da bir değişikliğin performansa etkisi soruluyorsa kullan. Genel web sitesi veya sunucu/veritabanı performansı için kullanma.
---

# EE TV performans mühendisliği

## Değişmez kurallar
- Mimari sabittir: tek `index.html`, klasik script, framework yok. `proje.sh` Android ve Electron projelerini üretir. Geçiş veya büyük refactor önerme.
- Önce ölç. Kullanıcı onayı olmadan depoda dosya değiştirme.
- Bir seferde tek değişiklik; aynı betik, aynı veri, aynı motor ile önce/sonra ölç.
- **Teorik** fayda (Big-O, beklenen etki) ile **ölçülen** faydayı ayrı yaz. Ölçülmeyen iyileşme "denenmedi"dir.
- Fark, çalıştırmalar arası oynamadan büyük değilse değişikliği geri al.
- Masaüstünde Chromium 83 televizyon değildir: aynı motor sürümüdür; CPU, GPU, kod çözücü ve RAM farklıdır. "Televizyonda test edildi" deme.
- Playlist adresi, kullanıcı adı, parola ve token ölçüm çıktısına girmez; yalnızca sentetik veri kullan.

## Mimari haritası (satır numarasıyla değil adla ara)
| Yol | İşlevler | Karmaşıklık |
|---|---|---|
| Liste ekleme | `ingest` → `prep`/`xtFetch` → Worker (`WSRC`: `parseM3U`, `xtParse`; boşta 3 sn sonra `wIdle` kapatır) → IndexedDB | O(n); `xtParse` sıralaması O(n log n) |
| Belleğe alma | `loadItems` → `grpSeries` → `ITEMS`, `MAP` | O(etkin liste); `S.actL=='*'` ise bütün listeler |
| Dizin | `buildIndex`, `catParse` (önbellek `CP`) | O(n) + O(m log m) |
| Arama | `doSearch`, `idleFold` (`x._f`) | O(n·kelime) + sonuç sıralaması |
| Izgara | `vgSet`, `vgLay`, `vgPaint` (sanal) | O(görünen kart) |
| EPG | `loadEpg` → `prep` → Worker `parseEpg`; `nn`, `gdDraw` | metin boyutuyla O(B); `nn` kanal başına O(p) |
| Oynatma | `play`, `applyBuf`, hls.js / mpegts.js, `NativePlayer` (Media3) | cihaz ölçümü gerekir |
| Android | `http` köprüsü (base64, 12 MB sınırı), `onTrimMemory`→`onLowMem`, `onRenderProcessGone`→`recreate` | |
| Electron | `commandLine.appendSwitch`, `backgroundThrottling:false` | gerçek Windows'ta ölç |

## İş akışı
1. Belirtiyi sınıflandır: donma → uzun görev; yeniden başlama → süreç belleği (JS heap yetmez); yayın takılması → cihaz raporu.
2. İlgili betiği depo kökünden çalıştır. Aynı makinede ölçümleri eşzamanlı çalıştırma.
3. Darboğazı kodda doğrula, karmaşıklığını yaz, veri 2 ve 4 katına çıkınca ne olduğunu ölç.
4. Bulguyu şu sütunlarla sun: kanıt | teorik fayda | ölçülen fayda | risk | geri alma. Onay bekle.
5. Onaydan sonra tek değişiklik yap; önce/sonra ölç, sonuç eşdeğerliğini doğrula, ilgili test takımını yeni motorda ve Chromium 83'te çalıştır.
6. Geri alınanlar dahil her denemeyi kaydet.

## Betikler
Gereken: Playwright (`NODE_PATH`), `TEST_DEPS`, `ESKI=<Chromium 83 klasörü>`. `HTML=<dosya>` ile başka bir sürüm ölçülür.
- `scripts/bellek.js <html>`: 1–4 liste; renderer tepe RSS ve kalıcı bellek
- `scripts/worker.js`: 4 liste sonrası belleğin 30 saniyelik seyri
- `scripts/islem.js <CPU katsayısı> <tekrar>`: açılış, dizin, arama, çizim, sıralama
- `scripts/epg.js <kanal> <gün> <açıklama>`: XMLTV süre, kilit, tepe bellek
- `scripts/acilis_yenile.js`: süresi dolmuş 3 listeyle açılış

CPU katsayısı yalnızca ana iş parçacığını yavaşlatır, Worker'ı yavaşlatmaz; belirli bir televizyonun hızı olarak sunma.

## Video
Masaüstü sonucu kod çözücü hakkında kanıt değildir. Cihaz bilgisi raporundaki düşen kare, içerik/ekran hızı, tampon ve kod çözücü adını kullan. `tests/akicilik.js` ve `tests/ekran.js` davranış regresyonunu korur, gerçek akıcılığı ölçmez.

## Kaçın
- Kontrol grubu olmadan bellek ölçmek: Chromium boşta kalınca belleği 8–12 sn içinde kendisi de bırakır. Eski ve yeni sürümü aynı saniyelerde karşılaştır. (Worker kapatma önce 135 MB kazanç sanıldı; kontrollü ölçümde kalıcı kazanç yaklaşık 27 MB çıktı.)
- `JS heap küçüldü` → `uygulama belleği küçüldü` çıkarımı.
- Chrome 69–83'te olmayan API'ye, geri dönüş yolu olmadan geçmek.
- Tek bir sayıya CI eşiği koymak: ortanca kullan, geniş pay bırak, önce yalnızca raporla.
