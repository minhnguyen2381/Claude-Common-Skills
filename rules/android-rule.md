## BẮT BUỘC: android-coding-style (chỉ Android & Compose Multiplatform)

- **Phạm vi:** CHỈ áp dụng cho dự án **Android** (`com.android.application`/`library`, `AndroidManifest.xml`) hoặc **Jetpack Compose Multiplatform** (`org.jetbrains.compose` + KMP, `composeApp/`/`commonMain`).
- **Dự án khác:** KHÔNG thuộc hai loại trên (Web, Backend, Python, Node.js, Flutter, React Native, iOS thuần, Kotlin/JVM backend, repo tài liệu/script…), **BỎ QUA hoàn toàn rule này**, không nạp `android-coding-style`.
- **Khi thuộc phạm vi:** Với MỌI task về code (viết, sửa, refactor, review, lập kế hoạch, giải đáp), PHẢI nạp và làm theo `android-coding-style` TRƯỚC KHI làm việc khác, kể cả "làm nhanh". Nếu thiếu skill, dừng lại và báo cài lại Common Skills.

## Android CLI (máy có lệnh `android`)

- Test/thao tác trên máy Android hoặc emulator: ưu tiên `android` (`emulator`, `install`, `run`, `layout`, `screen`, `input`); `adb` chỉ cho việc CLI chưa có (logcat, `settings`, `dumpsys`, `am`/`pm`).
- Cần tài liệu Android: `android docs search "<từ khoá>"` → `android docs fetch kb://…` trước khi search web.
- Chưa có lệnh `android`: dùng `adb`/web như cũ và gợi ý dev cài (skill `android-cli`).
