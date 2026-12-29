# Birlikte izleme sunucusu
Yalnızca eşitleme mesajlarını ileten küçük bir Cloudflare Worker. Video, liste adresi, kullanıcı adı veya parola geçmez; mesajlar kaydedilmez.

## Kurulum (terminal gerekmez)
1. Cloudflare → Workers & Pages → Create application → GitHub → bu depoyu seç.
2. Ad: `eetv-party` · Build command: boş · Deploy command: `npx wrangler deploy` · Root directory: `party` → Save and Deploy.
   Kod `main` dalında değilse ilk kurulum hata verir: Settings → Build → Branch control altında dalı seç, sonraki gönderimde kurulur.
3. Çıkan adresi `.github/workflows/build.yml` içindeki `PARTY_URL` satırına yaz (ya da aynı adla bir GitHub Actions değişkeni tanımla; değişken önceliklidir).

Kapatmak için `PARTY_URL` satırını silip yeniden derle: adres boşsa özellik uygulamada görünmez.

Seçilen dala yapılan her gönderim sunucuyu yeniden kurar. Birleştirdikten sonra dalı `main` yap.

## Sınırlar
Oda en fazla 8 kişi ve 12 saat; boş oda 15 dakikada silinir. Mesaj en fazla 4 KB. IP başına dakikada 20 bağlantı.

## Test
`WRANGLER=<wrangler yolu> node tests/party.js` ve `node tests/partyui.js`
