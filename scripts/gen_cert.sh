#!/bin/bash
# 一次性环境准备:生成本机自签代码签名证书「macStill Dev」并导入登录钥匙串。
# 固定用系统自带 /usr/bin/openssl(LibreSSL;PATH 上的 OpenSSL 3.x 产出的 p12 security 读不了)。
# 证书与私钥只进登录钥匙串;pem/p12 仅存在于 mktemp 临时目录,用后即删,不落仓库。
# 注:CLI 导入后 cert+key 虽都在,还需「信任设置」才成可用 identity(见 PROGRESS.md 已知坑)。
set -euo pipefail
cd "$(dirname "$0")"
NAME="macStill Dev"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"
OSSL="/usr/bin/openssl"

if security find-certificate -c "$NAME" "$KEYCHAIN" >/dev/null 2>&1; then
  echo "证书条目已存在,跳过生成(若 find-identity 仍为 0,补信任设置即可)"
  echo "$NAME" > signing-identity.txt; chmod 600 signing-identity.txt
  security find-identity -v -p codesigning | grep -F "$NAME" || true
  exit 0
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# LibreSSL 兼容写法:扩展走 config 文件(不用 -addext)
cat > "$TMP/cert.cnf" <<EOF
[req]
distinguished_name = dn
x509_extensions = v3
prompt = no
[dn]
CN = ${NAME}
O = macStill
[v3]
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, 1.2.840.113635.100.6.1.13
EOF

"$OSSL" req -x509 -newkey rsa:2048 -sha256 -nodes -days 3650 \
  -keyout "$TMP/key.pem" -out "$TMP/cert.pem" -config "$TMP/cert.cnf" >/dev/null 2>&1

"$OSSL" pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" \
  -out "$TMP/macstill.p12" -password pass:macstill-tmp >/dev/null 2>&1

security import "$TMP/macstill.p12" -k "$KEYCHAIN" -P macstill-tmp -T /usr/bin/codesign

echo "$NAME" > signing-identity.txt; chmod 600 signing-identity.txt
echo "== 导入完成;identity 是否可见 =="
security find-identity -v -p codesigning | grep -F "$NAME" || echo "(0 identity:需信任设置,见 PROGRESS.md)"
