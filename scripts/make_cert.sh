#!/bin/bash
# Tạo chứng chỉ ký code tự ký "Tabby Dev" trong login keychain (chỉ cần chạy 1 lần).
# Ký bằng chứng chỉ cố định giúp macOS nhớ quyền Accessibility / Ghi màn hình qua các lần build lại.
set -euo pipefail
NAME="Tabby Dev"
for N in "$NAME" "GhostTab Dev"; do
  if security find-certificate -c "$N" >/dev/null 2>&1; then echo "Đã có chứng chỉ $N"; exit 0; fi
done
TMP=$(mktemp -d)
cat > "$TMP/cert.cnf" <<CNF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CNF
openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -keyout "$TMP/key.pem" -out "$TMP/cert.pem" -config "$TMP/cert.cnf" 2>/dev/null
openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" -out "$TMP/cert.p12" -passout pass:ghosttab -legacy 2>/dev/null \
  || openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" -out "$TMP/cert.p12" -passout pass:ghosttab
security import "$TMP/cert.p12" -k ~/Library/Keychains/login.keychain-db -P ghosttab -T /usr/bin/codesign
rm -rf "$TMP"
echo "Đã tạo chứng chỉ $NAME"
