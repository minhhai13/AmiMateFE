#!/bin/bash
# Tạo khóa ký để tải app lên Google Play. Chạy một lần: bash tool/make_upload_key.sh
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."

KEYSTORE=${KEYSTORE:-$HOME/.ssh/amimate-upload.jks}
CONFIG=android/key.properties
KEYTOOL="/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/keytool"
[ -x "$KEYTOOL" ] || KEYTOOL=keytool

# Không bao giờ ghi đè khóa đang dùng.
for file in "$KEYSTORE" "$CONFIG"; do
    if [ -e "$file" ]; then echo "Đã có $file, không tạo lại."; exit 1; fi
done

read -rsp "Đặt mật khẩu (ít nhất 12 ký tự, chỉ gồm chữ không dấu và số): " PASSWORD; echo
if ! [[ $PASSWORD =~ ^[A-Za-z0-9]{12,}$ ]]; then echo "Mật khẩu chưa đúng yêu cầu, chưa tạo gì."; exit 1; fi
read -rsp "Nhập lại mật khẩu: " AGAIN; echo
if [ "$PASSWORD" != "$AGAIN" ]; then echo "Hai lần nhập không giống nhau, chưa tạo gì."; exit 1; fi

export PASSWORD   # truyền qua biến môi trường để không hiện trong danh sách tiến trình
"$KEYTOOL" -genkeypair -keystore "$KEYSTORE" -storetype PKCS12 -alias upload -keyalg RSA -keysize 4096 \
    -validity 10950 -dname "CN=AmiMate" -storepass:env PASSWORD
printf 'storeFile=%s\npassword=%s\n' "$KEYSTORE" "$PASSWORD" > "$CONFIG"
echo "Xong. Khóa: $KEYSTORE"
