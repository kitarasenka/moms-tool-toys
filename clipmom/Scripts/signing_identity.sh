#!/bin/zsh
# Печатает SHA-1 локального сертификата подписи кода «Moms Tool Toys Local» и при первом запуске создаёт его
# в связке ключей «Вход» (самоподписанный, 20 лет, ключ доступен только codesign).
#
# Зачем: ad-hoc подпись с требованием «identifier "local.keymom"» подделывается — любая программа может
# подписать себя тем же bundle id и получить выданный KeyMom или ClipMom «Универсальный доступ». С этим сертификатом
# требование подписи = bundle id + хеш сертификата: оно не меняется между сборками (разрешения сохраняются),
# а подделать его без закрытого ключа из связки ключей нельзя.
#
# Одинаковые копии: keymom/Scripts/ и clipmom/Scripts/ (инструменты собираются независимо) — правьте обе.
# Удалить сертификат: «Связка ключей» → «Вход» → «Мои сертификаты» → Moms Tool Toys Local.
set -euo pipefail

NAME="Moms Tool Toys Local"
KC="$HOME/Library/Keychains/login.keychain-db"

find_id() {
    # Без -v: самоподписанный сертификат не «доверенный» (CSSMERR_TP_NOT_TRUSTED), но codesign им подписывает.
    security find-identity -p codesigning "$KC" 2>/dev/null \
        | awk -v n="\"$NAME\"" 'index($0, n) { print $2; exit }'
}

id="$(find_id)"
if [[ -z "$id" ]]; then
    echo "▸ Создаю сертификат подписи «$NAME» в связке ключей (один раз)…" >&2
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT
    chmod 700 "$tmp"
    cat > "$tmp/cert.cnf" <<EOF
[req]
distinguished_name = dn
prompt = no
x509_extensions = ext
[dn]
CN = $NAME
[ext]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
subjectKeyIdentifier = hash
EOF
    # Системный LibreSSL: его PKCS#12 (3DES) понимает `security import`, у OpenSSL 3 по умолчанию — нет.
    /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 7300 -config "$tmp/cert.cnf" \
        -keyout "$tmp/key.pem" -out "$tmp/cert.pem" 2>/dev/null
    pass="$(/usr/bin/openssl rand -hex 16)"
    /usr/bin/openssl pkcs12 -export -inkey "$tmp/key.pem" -in "$tmp/cert.pem" -name "$NAME" \
        -out "$tmp/id.p12" -passout "pass:$pass"
    # -T: закрытый ключ без запроса отдаётся только codesign.
    security import "$tmp/id.p12" -k "$KC" -P "$pass" -T /usr/bin/codesign >/dev/null
    id="$(find_id)"
    [[ -n "$id" ]] || { echo "Не удалось создать сертификат подписи." >&2; exit 1; }
fi
echo "$id"
