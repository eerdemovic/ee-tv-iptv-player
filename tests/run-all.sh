#!/usr/bin/env bash
# Tüm testleri sırayla çalıştırır; biri başarısız olursa çıkış kodu 1 olur.
cd "$(dirname "$0")/.." || exit 1
rc=0
for t in smoke engine flows migration features tvui faz2 epggrid faz3 watchparty secure dilim gorsel akicilik ekran eski; do
  echo "=== $t"; node "tests/$t.js" || rc=1
done
bash -n proje.sh || { echo "FAIL proje.sh sözdizimi"; rc=1; }
exit $rc
