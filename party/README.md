# Birlikte izleme sunucusu
Yalnızca eşitleme mesajlarını ileten küçük bir Cloudflare Worker. Video, liste adresi, kullanıcı adı veya parola geçmez; mesajlar kaydedilmez.

## Kurulum (terminal gerekmez)
1. Cloudflare → Workers & Pages → Create application → GitHub → bu depoyu seç.
2. Ad: `eetv-party` · Build command: boş · Deploy command: `npx wrangler deploy` · Root directory: `party` → Save and Deploy.
   Kod `main` dalında değilse ilk kurulum hata verir: Settings → Build → Branch control altında dalı seç, sonraki gönderimde kurulur.
3. Çıkan `https://eetv-party.….workers.dev` adresini GitHub'da Settings → Secrets and variables → Actions → Variables altında `PARTY_URL` olarak ekle. Sonraki derlemede özellik görünür.

Seçilen dala yapılan her gönderim sunucuyu yeniden kurar. Birleştirdikten sonra dalı `main` yap.

`PARTY_URL` boşken özellik uygulamada görünmez. Kapatmak için değişkeni silip yeniden derlemek yeterlidir.

## Sınırlar
Oda en fazla 8 kişi ve 12 saat; boş oda 15 dakikada silinir. Mesaj en fazla 4 KB. IP başına dakikada 20 bağlantı.

## Test
`WRANGLER=<wrangler yolu> node tests/party.js` ve `node tests/partyui.js`
