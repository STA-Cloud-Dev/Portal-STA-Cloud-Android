# Verification - 2026-11-29

Pre-push source version is now 0.0.1. Its metadata consistency, three Node
regression tests, rustfmt, PowerShell syntax and npm audit passed. The APK
build evidence below belongs to the earlier 0.1.0 build; a 0.0.1 APK has not
been verified in this session.

Built Portal STA Cloud Android 0.1.0 locally with the existing signing key.
Tools were reused through PORTAL_TOOLS_DIR and Android environment variables;
a completely fresh toolchain installation was not tested.

- Package: vn.stacloud.portal; versionCode 1000.
- Android minimum API 26; target/compile API 36; ABI arm64-v8a.
- Release APK build passed. Artifact: output/Portal-STA-Cloud-Android-arm64-V0-1-0.apk.
- SDK verifier: verified=true, V2=true, V3=true, V4=true, V1=false, V3.1=false.
- Detached updater .sig generated; no in-app update feed is implemented.
- All SHA256SUMS-Android.txt entries match exported artifacts.
- Rust navigation unit tests: 2 passed.
- Version/lockfile tests: 2 passed, including invalid-update rollback.
- Android cargo check, Clippy with warnings denied, and rustfmt check passed.
- npm audit: 0 vulnerabilities.
- PowerShell scripts parse successfully.
- APK manifest: backup disabled, cleartext disabled, release not debuggable.
- APK contains legal assets and no keystore/DPAPI/build helper files.
- Git ignores private signing, environment files, tools, cache and output.
- Required Android gradle.properties remains included in source candidates.

No Android device/emulator was connected. Application launch, keyboard/safe
insets, Back navigation, login/2FA/Cloudflare, WebSocket console, uploads,
downloads and payments have not been verified on a device. Website contents
could not be inspected with the web tool in this session. Source and compile
checks do not establish production website compatibility.

Upstream Android build warnings remain for legacy AGP DSL, Java 8 compilation
and deprecated Tauri/Wry APIs. The Windows CRT linker also reported missing
vendor PDB debug files during host unit tests; both tests passed.

APK SHA-256: b9d7a3c3e44a675ee261c31ee40e1e674e21ace295f1fc8301a52b752c716742
