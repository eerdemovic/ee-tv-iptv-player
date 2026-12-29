# Birlikte izleme sunucusu
Yalnızca eşitleme mesajlarını ileten küçük bir Cloudflare Worker. Video, liste adresi, kullanıcı adı veya parola geçmez; mesajlar kaydedilmez.

## Kurulum
1. Cloudflare hesabı aç (ücretsiz plan yeterli).
2. Bu klasörde `npx wrangler@4.177.0 login`, ardından `npx wrangler@4.177.0 deploy`.
3. Çıkan `https://…` adresini GitHub'da Settings → Secrets and variables → Actions → Variables altında `PARTY_URL` olarak ekle. Sonraki derlemede özellik görünür.

`PARTY_URL` boşken özellik uygulamada görünmez. Kapatmak için değişkeni silip yeniden derlemek yeterlidir.

## Sınırlar
Oda en fazla 8 kişi ve 12 saat; boş oda 15 dakikada silinir. Mesaj en fazla 4 KB. IP başına dakikada 20 bağlantı.

## Test
`WRANGLER=<wrangler yolu> node tests/party.js` ve `node tests/partyui.js`
