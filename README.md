# AmiMate App

App Flutter cho người dùng: liên kết robot bằng PIN và xem các cuộc trò chuyện với robot.
App chỉ gọi [Backend AmiMate](../AmiMateBE/README.md), không gọi máy chủ robot hay dịch vụ AI nào.

## Địa chỉ Backend

Chọn lúc chạy hoặc build bằng `AMIMATE_BASE_URL`, gồm cả `/api/v1`. Không truyền thì app dùng địa chỉ mặc
định trong `lib/core/network/api_configuration.dart`, hiện là server AWS `https://amimate-api.mywire.org/api/v1`.

| Chạy ở đâu | Địa chỉ |
|---|---|
| iPhone ảo | `http://localhost:8080/api/v1` |
| Android ảo | `http://10.0.2.2:8080/api/v1` |
| Điện thoại thật cùng Wi-Fi | `http://<IP máy Mac>:8080/api/v1` |

```bash
flutter run --dart-define=AMIMATE_BASE_URL=http://localhost:8080/api/v1
```

Muốn bấm Run trong Xcode thì chạy lệnh này trước. Địa chỉ được lưu lại đến lần chạy lệnh `flutter` kế tiếp:

```bash
flutter build ios --simulator --debug --config-only --dart-define=AMIMATE_BASE_URL=http://localhost:8080/api/v1
```

## Kiểm tra

```bash
flutter analyze
```

```bash
flutter test
```

## Bản Android cho Google Play

Lần đầu, tạo khóa ký. Lệnh hỏi mật khẩu rồi tạo `~/.ssh/amimate-upload.jks` và `android/key.properties`. Cả hai không
đưa lên Git, cần cất bản sao ở nơi an toàn:

```bash
bash tool/make_upload_key.sh
```

Mỗi lần đưa bản mới lên, tăng số sau dấu `+` của `version` trong `pubspec.yaml`, rồi:

```bash
flutter build appbundle --release
```

File nằm ở `build/app/outputs/bundle/release/app-release.aab`.
