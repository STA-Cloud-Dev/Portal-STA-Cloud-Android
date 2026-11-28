# Portal STA Cloud Android

Repository: https://github.com/STA-Cloud-Dev/Portal-STA-Cloud-Android

Ứng dụng Android độc lập bằng Rust + Tauri 2, mở https://portal.stacloud.eu.cc.
Tên ứng dụng: **Portal STA Cloud**. Package ID: `vn.stacloud.portal`.
Dùng Android 8.0+; bản build mặc định dành cho thiết bị ARM64.

Giao diện, tài khoản và dữ liệu lấy từ website. App cần Internet. Backend Laravel
vẫn chạy trên server; source và bí mật của backend không được đóng gói trong APK.

## Chức năng

- Mở Portal bằng Android System WebView, giữ cookie/phiên theo chính sách website.
- Back theo lịch sử trang, vùng hiển thị tránh thanh hệ thống, tai thỏ và bàn phím.
- Chọn file bằng bộ chọn Android do Tauri cung cấp.
- Tải HTTPS bằng Android Download Manager khi WebView phát sinh download.
- Liên kết ngoài mở bằng trình duyệt/ứng dụng phù hợp.
- Khi mất kết nối: thông báo và nút thử lại/mở trình duyệt.
- Không bỏ qua lỗi TLS, không cấp quyền IPC/Rust cho trang web, tắt Android backup.

Đăng nhập/2FA, Cloudflare challenges, console WebSocket, tải file từ Wings,
thanh toán và liên kết ngoài cần kiểm tra trên thiết bị thực. Không cam kết mọi
cơ chế xác thực đều hỗ trợ WebView. Download bằng blob/data URL chưa hỗ trợ;
liên kết tới host khác có thể mở trình duyệt. Bản này chưa có cập nhật APK trong app.

## Build

Cần Node.js, Rust stable MSVC/rustup. Chạy:

```bat
install-package.bat
build-apk.bat
```

Bộ cài chuẩn bị LLVM + Microsoft CRT/SDK cho compiler chạy trên Windows,
JDK 21, Android SDK 36, build-tools 36.0.0 và NDK 27.2.12479018 trong `.tools`.
Chỉ biên dịch target ARM64 Android khi build. Không cần bật Developer Mode.

Đặt `PORTAL_TOOLS_DIR` nếu muốn dùng bộ công cụ có sẵn ở nơi khác.
`JAVA_HOME`, `ANDROID_HOME`, `NDK_HOME` được ưu tiên khi đã đặt.
Đường dẫn STA-Edge không được hardcode vào source/build của Portal.

```bat
build-apk.bat -NoPause -CheckOnly
build-apk.bat -NoPause -ReuseTools -ReuseDependencies -JavaTcpPipes
check-version.bat -NoPause -ShowOnly
install-package.bat -NoPause -CheckOnly
Clean.bat -NoPause -WhatIf
```

`-NoPause` luôn đứng đầu. `-ReuseTools` bỏ bước cài công cụ;
`-ReuseDependencies` dùng node_modules hiện có; `-JavaTcpPipes` bật workaround
Java loopback chỉ cho tiến trình build. Mặc định build chạy test, npm audit,
rustfmt và Clippy. `-SkipChecks` dành cho phát triển, bỏ các kiểm tra đó.

Đầu ra: `output/Portal-STA-Cloud-Android-arm64-V<version>.apk`,
`.apk.idsig`, `.apk.sig` (nếu có key updater), `SHA256SUMS-Android.txt`.
Log: `output/android-build.log`; trạng thái: `output/android-build-state.json`.

## Key và phiên bản

Giữ nguyên cặp `.private-signing/android-release.jks` và
`android-release-password.dpapi`. Alias hiện có là `sta-edge`; password DPAPI
cần đúng tài khoản Windows giải mã được. Build không tự sinh key thay thế.
Key updater `updater.key.dpapi` chỉ dùng ký file `.sig`, không nằm trong APK.

Chạy `check-version.bat` để xem/đổi phiên bản Android. Lệnh đồng bộ
`verapk.txt`, npm, Tauri, Cargo và lockfiles; mỗi phần phiên bản từ 0 đến 999.
Giữ package ID và signer, tăng versionCode khi phát hành bản cập nhật.

## Kiểm tra và giấy phép

```text
npm ci
npm test
cargo fmt --manifest-path src-tauri/Cargo.toml -- --check
cargo test --manifest-path src-tauri/Cargo.toml --lib --locked
```

Kiểm tra Rust trên Windows cần môi trường compiler phù hợp;
pipeline APK tự cấu hình compiler portable.
Giữ project Android đã tùy chỉnh trong Git; không chạy lại `android init`
để ghi đè MainActivity hoặc cấu hình ký.

Clean giữ source, Git và `.private-signing`, nhưng xóa `output`.
Deep clean xóa thêm công cụ/cache. Key, mật khẩu, `.env`, log và cache đã
được loại khỏi Git; không dùng `git add -f` với các file này.

Xem [PRIVACY.md](PRIVACY.md), [CODE_SIGNING_POLICY.md](CODE_SIGNING_POLICY.md)
và [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). Bản APK kèm các tài liệu
và thông báo dependency trong assets/legal.

Sau khi đổi dependency, chạy lệnh sau để làm mới inventory trước khi build lại;
thêm `-JavaTcpPipes` nếu máy cần workaround Java.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/update-notices.ps1
```
