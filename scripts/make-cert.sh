#!/bin/sh
# 이 맥에서만 쓰는 자체 서명 인증서를 로그인 키체인에 만든다(한 번만).
# install.sh 가 이 인증서로 서명하면, 다시 빌드해도 macOS 권한이 유지된다.
# 지우기: 키체인 접근 → 로그인 → 인증서 "hhkb-tap-switch Local Signing" 삭제
set -eu

NAME="hhkb-tap-switch Local Signing"
if security find-identity -p codesigning | grep -q "\"$NAME\""; then
  echo "이미 있음: $NAME"; exit 0
fi

DIR=$(mktemp -d)
trap 'rm -rf "$DIR"' EXIT
cat > "$DIR/cert.cnf" <<EOF
[req]
distinguished_name=dn
x509_extensions=ext
prompt=no
[dn]
CN=$NAME
[ext]
basicConstraints=critical,CA:false
keyUsage=critical,digitalSignature
extendedKeyUsage=critical,codeSigning
EOF
openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$DIR/cert.cnf" \
  -keyout "$DIR/key.pem" -out "$DIR/cert.pem" 2>/dev/null
PASS=$(openssl rand -hex 12)
# macOS 키체인은 최신 OpenSSL 의 기본 p12 암호화를 못 읽어서 -legacy 를 먼저 시도한다.
openssl pkcs12 -export -legacy -inkey "$DIR/key.pem" -in "$DIR/cert.pem" -out "$DIR/id.p12" -passout "pass:$PASS" 2>/dev/null \
  || openssl pkcs12 -export -inkey "$DIR/key.pem" -in "$DIR/cert.pem" -out "$DIR/id.p12" -passout "pass:$PASS"
security import "$DIR/id.p12" -k "$HOME/Library/Keychains/login.keychain-db" -P "$PASS" -T /usr/bin/codesign
echo "만듦: $NAME — 이제 ./scripts/install.sh 를 실행하세요."
