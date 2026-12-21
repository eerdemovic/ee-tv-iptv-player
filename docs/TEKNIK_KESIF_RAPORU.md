# EE TV — Teknik Keşif Raporu

Bu rapor, *IPTV Premium Ürün ve Teknik Geliştirme Raporu* (PDF) temel alınarak hazırlandı. Kod tabanı satır satır incelendi; varsayım yapılmadı. Her "var / yok" tespiti kodda aranarak doğrulandı.

Tarih: 20.12.2026. Durum: v30 sürümünün kodu.

---

## 1. Mimari ve teknoloji envanteri

| Katman | Gerçekte ne var | Dosya |
|---|---|---|
| Arayüz | Tek sayfalık uygulama: HTML, CSS ve düz JavaScript. Framework yok (React, Vue vb. kullanılmıyor). | `index.html` (~600 KB) |
| Android / Android TV | Yerel Java "kabuk" uygulaması, içinde WebView. `index.html` bu WebView'da `file:///android_asset` üzerinden açılır. JS ↔ Java köprüsü `AndroidBridge` adıyla kurulur. | `proje.sh` içindeki `MainActivity.java` ve `DlService.java` (heredoc ile üretilir) |
| Windows / masaüstü | Electron kabuğu (`main.js`, `preload.js`), aynı `index.html` dosyasını yükler. | `proje.sh` → `desktop/` |
| Web | Aynı `index.html` doğrudan tarayıcıda açılabilir; CORS kısıtı olan sunucular için isteğe bağlı proxy desteği var. | `index.html` |
| Video motoru | Sırasıyla denenir: **hls.js 1.5.17** → **mpegts.js 1.8.0** (gerekince yüklenir) → **tarayıcının yerel video oynatıcısı** → harici oynatıcı. Çalışan motor sunucu bazında hatırlanır (`S.eng`). | `index.html`: `cands`, `nextCand`, `startCand`, `candFail` |
| Kaynak adaptörleri | M3U ayrıştırıcı ve Xtream Codes `player_api.php` istemcisi (`get_live/vod/series_streams`, `get_vod_info`, `get_series_info`, `allowed_output_formats`). | `index.html` |
| EPG | XMLTV, Web Worker içinde regex ile ayrıştırılır; 30 saatlik pencere tutulur. Xtream için EPG adresi otomatik bulunur. | `loadEpg`, `parseEpg`, `work()` |
| Depolama | Ayarlar, favoriler ve geçmiş `localStorage` içinde (`eetv` anahtarı); büyük listeler IndexedDB'de. | `save`, `saveNow` |
| Backend / veritabanı | **Yok.** Sunucu tarafı kod, kullanıcı hesabı veya bulut veritabanı bulunmuyor. Tek dış uçlar: GitHub Releases (güncelleme) ve isteğe bağlı sorun bildirme adresi (`REPORT_URL`). | — |
| Derleme ve dağıtım | GitHub Actions: Android APK (imzalı, `eetv.jks` ve `KEY_PASSWORD` secret'ı ile), Windows (electron-builder) ve otomatik GitHub Release. | `.github/workflows/build.yml` |
| Otomatik güncelleme | Her açılışta `releases/latest` kontrol edilir; indirilen dosyanın SHA256'sı doğrulanır, sonra kurulum onayı istenir. | `index.html`, `MainActivity` |
| Testler | `tests/` altında 5 dosya, 70'ten fazla test: smoke, oynatıcı motoru, akışlar (M3U/Xtream/EPG/arama/favori/gizlilik), sürüm yükseltme, özellikler. CI'da `test` işi; testler geçmeden ve `main` dışından sürüm yayınlanmaz. Tümü: `tests/run-all.sh` | `tests/`, `.github/workflows/build.yml` |
| iOS | **Yok.** | — |

## 2. Mevcut özellikler ve eksikler

Durum işaretleri: ✅ var, 🟡 kısmen var, ❌ yok. Öncelikler PDF'tekiyle aynıdır.

### Canlı TV ve EPG
| Özellik | Öncelik | Durum | Not |
|---|---|---|---|
| Hızlı kanal geçişi | P0 | ✅ | Motor hafızası, akıllı önyükleme, yükleniyor ve hata ekranları |
| Son izlenen kanallar | P1 | ✅ | Ana sayfada "Son izlediğin kanallar" |
| Kanal ön izlemesi | P2 | ❌ | |
| Gelişmiş EPG | P0 | 🟡 | Şu an / sonraki program ve ilerleme var. Çok günlük ızgara rehber yok, pencere 30 saat. |
| EPG'den kanala geçiş | P1 | 🟡 | Oynatıcı içi kanal listesinden ve zap çubuğundan geçiliyor; ayrı bir rehber ekranı yok |
| Program ilerleme çubuğu | P1 | ✅ | |
| Program hatırlatıcı | P2 | ❌ | |
| Kanal numaralandırma | P1 | ✅ | `tvg-chno` / Xtream `num` okunuyor; numara yoksa eski sıra davranışı |
| Kanal gizleme | P1 | ✅ | Kategori ve tek kanal gizleme; Ayarlar'dan geri gösterme |
| Kişisel kanal grupları | P1 | ❌ | Yalnızca Favoriler var |
| Sonraki / önceki kanal | P1 | ✅ | PageUp/PageDown, kumanda, ekrandaki ⏮ ⏭ |

### Film ve dizi
| Özellik | Öncelik | Durum | Not |
|---|---|---|---|
| İzleme listem | P1 | ✅ | "Listem" |
| Sezon ve bölüm takibi | P1 | ✅ | Kaldığın yerden devam + izlenen bölümde ✓ (`S.seen`) |
| Otomatik sonraki bölüm | P1 | ✅ | "Sıradaki bölüm" kartı |
| Girişi atla | P2 | ✅ | Yalnızca intro aralığı işaretli içeriklerde görünür; PDF'teki kuralla aynı |
| Oyuncu ve yönetmen bilgisi | P2 | 🟡 | Xtream `info` verisi varsa gösteriliyor; dış metadata servisi yok |
| Tür ve yıl filtresi | P1 | 🟡 | Kategori ve ülke çipleri var; yıl ve tür filtresi yok |
| Puan ve açıklama | P2 | 🟡 | Kaynak veriyorsa gösteriliyor |
| Ses ve altyazı tercihi | P1 | ✅ | Altyazı dili (`S.subLang`) ve ses dili (`S.audPref`, dil kodu + ad eşleştirme) hatırlanıyor |

### Oynatıcı
| Özellik | Durum | Not |
|---|---|---|
| Hata türlerini ayrı ele alma | ✅ | 403/404/limit/codec mesajları ayrı; motorlar arası otomatik geçiş |
| Otomatik yeniden bağlanma | ✅ | Sınırlı deneme; canlı yayında istem dışı duraklama sonrası otomatik devam |
| Kalite seçimi (ABR) | ✅ | hls.js seviyeleri; yavaş bağlantıda otomatik düşürme |
| Ses parçası ve altyazı | ✅ | İnternetten altyazı arama dahil |
| Görüntü oranı, hız | ✅ | |
| Decoder seçimi | ❌ (bilinçli) | WebView ve tarayıcıda decoder seçilemez; bu seçenek yalnızca harici oynatıcıda anlamlı |
| PiP | ✅ | Android'de yerel PiP; web ve Windows'ta tarayıcının `requestPictureInPicture` desteği varsa çalışır, yoksa uyarı verir (ilk sürümde "yok" diye yanlış yazılmıştı) |
| Cast | ❌ | WebView'da Chromecast SDK yok. Yerel entegrasyon gerekir ve her kaynak Cast ile uyumlu değil |

### Premium özellikler
| Özellik | Öncelik | Durum | Not |
|---|---|---|---|
| Bulut senkronizasyonu | P1 | ❌ | Backend yok; yalnızca dosyaya yedekleme ve geri yükleme var |
| Çoklu profil | P1 | ❌ | Ebeveyn PIN'i var |
| Multi-View | P2 | ✅ | Çoklu ekran modu (`multi`) |
| Akıllı öneriler | P2 | 🟡 | "Günün filmleri" günlük rastgele seçim; izleme geçmişine dayalı değil |
| Sesli arama | P2 | ❌ | Android'de `RecognizerIntent` ile yapılabilir |
| Spor merkezi | P3 | ❌ | Lisanslı veri kaynağı yok, önerilmez |
| Çoklu dil | — | ✅ | 11 dil (v30) |

## 3. Platform bazında uyumluluk

| Özellik | Android telefon | Android TV | Windows | Web |
|---|---|---|---|---|
| HLS / TS oynatma | ✅ | ✅ | ✅ | 🟡 CORS ve http kısıtı (proxy ile) |
| İndirme | ✅ | ✅ | ✅ | 🟡 |
| PiP | ✅ | — (TV'de anlamsız) | ✅ | 🟡 tarayıcı izin verirse |
| Kumanda ve D-pad odağı | — | ✅ | ✅ klavye | ✅ klavye |
| Otomatik güncelleme | ✅ | ✅ | ✅ | — |
| Ekranı açık tutma | ✅ | ✅ | ✅ | ❌ |
| Geri tuşuyla yanlışlıkla çıkış koruması | ✅ | ✅ | — | — |

## 4. Riskler ve performans darboğazları

1. ~~Otomatik test yok.~~ Giderildi: CI'da 70+ test. Kalan: gerçek Android TV cihazında elle kontrol gerekir.
2. **Tek dosya (~600 KB).** Yönetim zor, ama tek bir WebView ve Electron hedefi için bölmenin getirisi düşük. Büyük refactor **önerilmez**.
3. **Kimlik bilgileri düz metin.** Xtream kullanıcı adı ve şifresi `localStorage` içinde şifresiz duruyor. Hata günlüğü adresleri `[adres]` olarak maskeliyor ve sorun bildirimine liste adresi eklenmiyor; bunlar olumlu. Android'de `EncryptedSharedPreferences`, Electron'da `safeStorage` ile şifreleme mümkün; orta riskli bir değişiklik.
4. **Electron `webSecurity:false`.** CORS için gerekli, ama yalnızca yerel sayfa yüklendiği sürece kabul edilebilir. `contextIsolation` ve `sandbox` açık.
5. ~~Depodaki eski dosya.~~ `index (1).html` kaldırıldı.
6. **`eetv.jks` depoda.** Parolası secret olduğu için doğrudan sızıntı değil, ama depo herkese açıksa imza anahtarı ayrı bir secret'a taşınmalı.
7. **Büyük listelerde DOM.** Çok uzun listelerde çeviri gözlemcisi (MutationObserver) ve satır üretimi maliyet getiriyor; ölçülmeli.
8. **EPG ayrıştırma.** Regex tabanlı; çok büyük XMLTV dosyalarında bellek kullanımı yüksek, ama Worker içinde çalıştığı için arayüzü kilitlemiyor.
9. **Ölçüm yok.** Açılış süresi, kanal geçiş süresi ve başlatma başarısı toplanmıyor. Gizliliğe uygun, cihaz içi istatistik eklenebilir.

## 5. Önceliklendirilmiş görev listesi

| # | Görev | Neden | Boyut | Risk |
|---|---|---|---|---|
| 1 | Otomatik smoke testlerinin depoya ve CI'a eklenmesi | Regresyon güvenliği | Küçük | Düşük: yalnızca ayrı bir CI işi eklenir |
| 2 | Geri tuşu çıkış koruması ("Çıkmak için tekrar bas") | PDF §7 TV | Çok küçük | Düşük |
| 3 | Kullanılmayan `index (1).html` dosyasının kaldırılması | Karışıklık | Çok küçük | Yok |
| 4 | Kanal numarası: `tvg-chno` ve Xtream `num` desteği | P1 | Küçük | Düşük |
| 5 | Tek tek kanal gizleme ve geri gösterme | P1 | Orta | Düşük |
| 6 | Bölümlerde "izlendi" işareti | P1 | Küçük | Düşük |
| 7 | Ses dili tercihini hatırlama | P1 | Küçük | Orta: parça adları kaynağa göre değişir |
| 8 | Yıl ve tür filtresi (veri varsa) | P1 | Orta | Düşük |
| 9 | Çok günlük, yatay EPG ızgarası | P0/P1 | Büyük | Orta: performans |
| 10 | Kimlik bilgisi şifreleme (Android ve Electron) | Güvenlik | Orta | Orta: veri taşıma |
| 11 | Program hatırlatıcı (Android bildirimi) | P2 | Orta | Orta: bildirim izni |
| 12 | Sesli arama (Android TV) | P2 | Orta | Düşük |
| 13 | Profiller | P1 | Büyük | Orta |
| 14 | Bulut senkronizasyonu | P1 | Çok büyük | **Yüksek:** backend, hesap ve gizlilik gerektirir; ayrıca karar verilmeli |

## 6. Her görevde etkilenecek dosyalar ve test planı

| # | Dosyalar | Test |
|---|---|---|
| 1 | `tests/` (yeni), `.github/workflows/build.yml` | CI'da sözdizimi, çeviri sözlüğü ve Playwright ile açılış testi |
| 2 | `index.html` (`window.onBack`) | Ana sayfada bir kez geri → uyarı ve uygulama açık kalır; iki kez geri → `false` döner ve uygulama kapanır |
| 3 | `index (1).html` | Derleme hâlâ başarılı (dosya hiçbir yerde kullanılmıyor) |
| 4 | `index.html` (M3U ve Xtream ayrıştırıcı, rakam tuşu) | Örnek listede `tvg-chno="101"` → rakamlarla 101 girilince doğru kanal açılır |
| 5 | `index.html` (`S.hidCh`, kanal menüsü) | Gizle, listeden kaybolsun, ayarlardan geri gelsin |
| 6 | `index.html` (bölüm listesi) | İlerlemesi %90'ı geçen bölüm ✓ ile işaretlenir |
| 7 | `index.html` (ses parçası seçimi) | İki dilli test akışında seçim sonraki içerikte korunur |
| 8 | `index.html` (çipler) | Yıl verisi olmayan listede filtre gizlenir |
| 9 | `index.html` | 500 kanal × 2 gün EPG ile kaydırma akıcılığı |
| 10 | `proje.sh` (Java, Electron main) | Eski sürümden yükseltmede listeler kaybolmaz |
| 11–14 | Ayrı tasarım dokümanı | — |

Her adımdan sonra şu kontroller çalıştırılır:
- `node --check` (JavaScript sözdizimi)
- `bash -n proje.sh`
- Java derleme kontrolü
- Playwright motor testleri: hls, ts, ham ts, 403
- CI derlemesi

---

## Değerlendirme: PDF işimize yarıyor mu?

**Evet, kontrol listesi olarak çok işe yarıyor.** Özellikle şu kurallar doğru ve yerinde:
- Önce keşif, sonra küçük adımlar
- Girişi atla yalnızca güvenilir zaman aralığı varsa görünmeli
- ABR kaliteyi sihirli biçimde artırmaz
- Sahte metadata üretilmemeli
- Desteklenmeyen platformda özellik gösterilmemeli

**Bizim durumumuza uymayan kısımlar:**
- PDF bir backend ve kullanıcı hesabı varsayıyor (bulut senkronizasyonu, profiller, API hız sınırlama). EE TV'de backend yok ve olmaması bir avantaj: gizlilik ve sıfır sunucu maliyeti. Bulut senkronizasyonu tek başına büyük bir proje ve ayrı karar gerektirir.
- "Decoder seçimi" ve "Cast" WebView mimarisinde doğrudan yapılamıyor.
- 90 günlük takvim ekip ölçeğinde düşünülmüş. Buradaki maddelerin çoğu zaten yapılmış durumda: PDF'teki özelliklerin yaklaşık %60'ı tam, %25'i kısmen var.

---

## Uygulama durumu (Watch Party yol haritasına göre)

| Faz | İş | Durum |
|---|---|---|
| 0 | Smoke, motor, akış ve yükseltme testleri; CI test adımı | ✅ |
| 1 | Geri tuşu koruması, kullanılmayan dosya, kanal numarası, kanal gizleme, bölüm izlendi, ses dili | ✅ |
| 2 | Yıl/tür filtresi (yalnızca listede bilgi varsa), 3 güne kadar yayın akışı ızgarası, 500 kanal × 2 gün performans testi, hatırlatıcı analizi | ✅ |
| 3 | Log maskeleme ✅, açılış/ilk görüntü ölçümü ✅, güvenli kimlik saklama Aşama A ✅ (şifreli kopya + doğrulama; Aşama B cihaz onayından sonra) | kısmen |
| 4 | Watch Party temeli (mock): `watchparty.js` + `tests/watchparty.js` | ✅ (uygulamaya bağlı değil) |

**Bilinen notlar:**
- Mevcut kullanıcılarda kanal numaraları, listenin bir sonraki otomatik yenilenmesinden sonra (en geç 8 saat) görünür.
- Açık kaynak Chromium'da H.264/AAC çözücü olmadığı için CI testleri Google Chrome ile çalışır. Codec bulunmayan bir tarayıcıda oynatma hatası sırasında mpegts.js tarafında `Cannot read properties of null (reading 'trigger')` sayfa hatası görüldü; Android WebView ve Electron'da codec olduğu için kullanıcıyı etkilemiyor, ayrıca incelenecek.

## Program hatırlatıcısı — platform ve izin analizi (Faz 2)

Kod değişikliği yapılmadı; hatırlatıcı yol haritasında Faz 5+ maddesi. Mevcut durum ve gereksinimler:

| Platform | Uygulama açıkken | Uygulama kapalı/arka plandayken | Gereken izin ve iş |
|---|---|---|---|
| Android telefon/tablet | Uygulama içi bildirim (toast) hemen yapılabilir | Yerel bildirim gerekir: `AlarmManager.setAndAllowWhileIdle` (birkaç dakika sapabilir) ya da WorkManager | `POST_NOTIFICATIONS` manifestte zaten var (indirme bildirimi için, Android 13+ çalışma anında soruluyor). Tam zamanında alarm için `SCHEDULE_EXACT_ALARM` (Android 12+) gerekir; Android 14'te varsayılan olarak verilmez, kullanıcının ayarlardan açması gerekir. Önerilen: tam zamanlı alarm yerine birkaç dakika önce tetiklenen zamanlı olmayan alarm. Cihaz yeniden başlayınca alarmları yeniden kurmak için `RECEIVE_BOOT_COMPLETED` gerekir. |
| Android TV | Uygulama içi bildirim yapılabilir | Android TV standart bildirimleri çoğu cihazda ekranda göstermez | Arka plan hatırlatıcısı TV'de güvenilir değil; TV'de yalnızca uygulama içi hatırlatma önerilir. |
| Windows (Electron) | Uygulama içi bildirim | Electron `Notification` uygulama çalışırken (tepside bile) gösterilebilir; uygulama tamamen kapalıysa gösterilemez | Windows'ta bildirim için AppUserModelID ayarı gerekir. |
| Web | Sekme açıkken `Notification` API (izin ister) | Sekme kapalıyken push sunucusu olmadan mümkün değil | Sunucu gerektirdiği için kapsam dışı. |

**Sonuç:** Tüm platformlarda ortak, güvenli ilk adım "uygulama açıkken, program başlamadan 2 dk önce uygulama içi uyarı" olur. Android telefonda arka plan bildirimi ayrı bir Java işidir (alarm + açılışta yeniden kurma). Hatırlatma verisi yalnızca cihazda (`S`) tutulur; kanal adresi veya hesap bilgisi bildirime yazılmaz.

## Güvenli kimlik saklama — analiz ve kademeli geçiş planı (Faz 3)

**Bugünkü durum (koddan doğrulandı):** Tüm ayarlar `localStorage['eetv']` içinde tek JSON (`S`) olarak duruyor. Xtream hesabı `S.lists[].xt = {s, u, p}` ve M3U adresleri (içlerinde çoğu zaman `username`/`password` var) düz metin. Liste içerikleri IndexedDB'de. Android'de WebView verisi uygulamanın özel klasöründe (`/data/data/...`) tutulduğu için başka uygulamalar okuyamaz; risk, cihaz rootlu ise ya da yedekleme/dışa aktarma dosyası paylaşılırsa ortaya çıkar. Windows'ta Electron profil klasörü kullanıcı hesabına açık.

**Platform seçenekleri:**

| Platform | Yöntem | Ek bağımlılık |
|---|---|---|
| Android (minSdk 26) | Android Keystore'da AES-GCM anahtarı, şifreli değer SharedPreferences'ta; köprü: `AB.secPut(k,v)`, `AB.secGet(k)` | Yok (`javax.crypto` + `AndroidKeyStore`). `androidx.security` gerekmez. |
| Windows (Electron 33) | `safeStorage.encryptString` (Windows'ta DPAPI), preload üzerinden `EEDesktop.secPut/secGet` | Yok |
| Web | Güvenli saklama yok; mevcut davranış korunur | — |

**Kademeli, veri koruyan geçiş (geri dönüş planıyla):**
1. **Sürüm A:** Köprüler eklenir. Uygulama kimlik bilgilerini hem güvenli depoya yazar hem düz metni korur. Her açılışta güvenli depodan geri okuma doğrulanır ve sonuç `S.secOk` olarak işaretlenir. Bu sürümde eski sürüme dönüş tamamen güvenli, çünkü düz metin duruyor.
2. **Sürüm B (A sahada en az bir sürüm kaldıktan sonra):** `S.secOk` olan cihazlarda `xt.p` ve adresteki `password=` değeri `S` içinden silinir, yerine `"@sec"` işareti konur. Okuma her zaman önce güvenli depodan yapılır.
3. **Geri dönüş:** B'den eski bir sürüme dönülürse eski sürüm `"@sec"` değerini parola sanır ve giriş başarısız olur. Bunu önlemek için B'de "Yedekle" dosyası parolaları açık biçimde (kullanıcı onayıyla) içerir; ayrıca B, güvenli depo okunamazsa (anahtar silinmiş, cihaz sıfırlanmış) kullanıcıdan parolayı yeniden ister ve listeyi silmez.
4. **Test:** Uygulama içi geçiş testleri (`tests/migration.js`) tarayıcıda köprüsüz yolu doğrular. Keystore ve DPAPI ancak gerçek cihazda doğrulanabilir; bu adım cihaz testi yapılmadan yayınlanmamalı.

Bu nedenle bu turda yalnızca analiz ve plan yazıldı. Kod, kullanıcı verisini riske atmamak için gerçek cihazda doğrulanabilecek bir sürümde uygulanmalı.

## Watch Party temeli (Faz 4)

`watchparty.js` bağımsız bir modüldür; `index.html` onu yüklemez, kurulum betiği (`proje.sh`) onu paketlere kopyalamaz. Kullanıcıya görünen bir değişiklik yoktur.

| Parça | Ne yapar |
|---|---|
| `identityOf` / `matchIdentity` / `resolveLocal` (ContentIdentity) | İçeriği yalnızca tür, ad, yıl, sezon/bölüm ve canlı kanalda tvg-id ile tanımlar. Eşleşme düzeyi kesin, büyük olasılıkla, belirsiz ya da yok olur. Belirsiz eşleşmede otomatik oynatma yapılmaz; `confirm-needed` olayıyla kullanıcı onayı istenir. |
| `createRoom` / `validateRoom` | Oda modeli: roomId, hostId, participants (en fazla 50), currentContent, playbackPosition, playbackState, seq, createdAt, updatedAt. İçinde adres veya kimlik bilgisi bulunan oda geçersiz sayılır. |
| Olaylar | Her olayda eventId, seq ve ts bulunur. Kontrol olaylarını (load/play/pause/seek/state) yalnızca ev sahibi gönderebilir. Çift gelen (aynı eventId) ve eski (seq ≤ son seq) olaylar yok sayılır. |
| `clockSample` / `clockEstimate` | NTP benzeri saat farkı tahmini; en düşük gecikmeli örneklerin ortancasını alır. |
| `syncAction` (SyncEngine) | 0,25 sn'ye kadar kayma düzeltilmez. 3 sn'ye kadar kaymada oynatma hızı 0,92–1,08 arasında ayarlanır. Daha büyük kaymada kontrollü atlama yapılır. Sıfır gecikme garantisi verilmez. |
| `SyncTransport` / `MockHub` / `MockTransport` | Aktarım arayüzü ve deterministik sahte ağ (gecikme, titreme, kayıp, çift mesaj). Gerçek WebSocket aktarımı Faz 5'te yazılacak. |
| `videoAdapter` | `<video>` için oynat, duraklat, atla, hız ve konum işlemleri. |
| `WatchPartyManager` | Oda kurma/katılma, ev sahibi kontrolleri, konukta eşitleme, kalp atışıyla toparlanma (kaybolan mesajdan sonra içerik ve konum yeniden gelir). |

**Güvenlik:** Her giden ve gelen mesaj `findSecret` ile denetlenir. Adres, `username`/`password`/`token` ya da Xtream yolu içeren mesaj gönderilmez ve gelirse uygulanmaz. Testte aktarımdan geçen tüm mesajların hesap, adres ve liste bilgisi içermediği doğrulanır.

**Test:** `tests/watchparty.js` 33 kontrol içerir: kimlik eşleştirme, oda doğrulama, saat farkı, kayma kararları, ev sahibi ve 2 konuk uçtan uca senaryosu (gecikme, titreme, %30 çift mesaj, ±5 sn saat farkı), %20 kayıplı ağ ve gerçek video öğesi üzerinde bağdaştırıcı.

## Güncel durum: güvenli saklama Aşama A ve TV oynatma

**Güvenli saklama, Aşama A (uygulandı):**
- Android: `AB.secPut/secGet/secDel` köprüleri eklendi. Değerler Android Keystore'daki AES-256-GCM anahtarıyla şifrelenip `eetv_sec` SharedPreferences dosyasına yazılıyor.
- Windows: `EEDesktop.secPut/secGet/secDel` eklendi. Değerler `safeStorage` (DPAPI) ile şifrelenip `userData/sec.json` dosyasına yazılıyor.
- Uygulama her açılışta ve her liste ekleme/silmede, liste adresi ile Xtream bilgilerini şifreli depoya yansıtıyor, geri okuyup karşılaştırıyor ve sonucu `S.secOk` olarak kaydediyor. Silinen listelerin şifreli kopyaları da siliniyor.
- Düz metin `S` içinde duruyor; eski sürüme dönüş tamamen güvenli.
- Doğrulama: Ayarlar → Hakkında ve güncelleme ekranında "✓ Hesap bilgilerin cihazın şifreli deposunda da saklanıyor" yazısı görünmeli. Tarayıcı testinde sahte köprüyle doğrulandı; Java kodu derleniyor. Gerçek Keystore ve DPAPI davranışı ancak cihazda görülebilir.
- Aşama B (düz metnin kaldırılması), cihazlarda Aşama A'nın sorunsuz çalıştığı görüldükten sonra yapılacak.

**TV'de takılma ve kare atlaması için yapılanlar:**
- hls.js: TV'de ve hafif modda canlı yayını yakalamak için oynatma hızı değiştirilmiyor (`maxLiveSyncPlaybackRate: 1`). Kare düşünce kalite kendiliğinden iniyor (`capLevelOnFPSDrop`, 4 sn içinde %15). Geri tampon artık 15–20 sn.
- mpegts.js: TV'de ve hafif modda hız değiştirerek gecikme kovalama kapalı (`liveSync`). Başlangıç tamponu 768 KB. Kaynak tamponu daha sık ve küçük parçalar halinde temizleniyor.
- Oynatıcı açıkken arkadaki sayfa hiç çizilmiyor (`content-visibility: hidden`).
- Kontroller gizliyken ilerleme çubuğu ve süre her saniye yeniden yazılmıyor.

**GitHub:** Güncelleme denetimi artık GitHub'ın dosya özetini (`digest`) kullanıyor. `.sha256` dosyaları, eski sürümlerin bu sürüme güncellenebilmesi için bir sürüm daha yayınlanıyor; ardından kaldırılabilir.
