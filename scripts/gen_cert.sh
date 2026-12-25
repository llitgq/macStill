#!/bin/bash
# 一次性环境准备:生成本机自签代码签名证书「macStill Dev」并导入登录钥匙串。
# 证书与私钥只进登录钥匙串;pem/p12 仅存在于 mktemp 临时目录,用后即删,不落仓库。
set -euo pipefail
cd "$(dirname "$0")"
NAME="macStill Dev"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-identity -v -p codesigning | grep -qF "$NAME"; then
  echo "证书已存在,跳过生成"
  echo "$NAME" > signing-identity.txt; chmod 600 signing-identity.txt
  security find-identity -v -p codesigning | grep -F "$NAME"
  exit 0
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# 本机 openssl 是 LibreSSL,不支持 -addext,参数走 config 文件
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

openssl req -x509 -newkey rsa:2048 -sha256 -nodes -days 3650 \
  -keyout "$TMP/key.pem" -out "$TMP/cert.pem" -config "$TMP/cert.cnf" >/dev/null 2>&1

openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" \
  -out "$TMP/macstill.p12" -password pass:macstill-tmp >/dev/null 2>&1

security import "$TMP/macstill.p12" -k "$KEYCHAIN" -P macstill-tmp -T /usr/bin/codesign

echo "$NAME" > signing-identity.txt; chmod 600 signing-identity.txt
echo "== 导入完成,当前可用身份 =="
security find-identity -v -p codesigning | grep -F "$NAME"
