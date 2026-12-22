#!/usr/bin/env bash
# Kiểm tra skill android-coding-style theo kiến trúc UI / Domain / Data
# (spec: docs/superpowers/specs/2026-11-27-android-coding-style-architecture-design.md).
set -u
D="$(cd "$(dirname "$0")/.." && pwd)/skills/android-coding-style"
fail=0
check() { eval "$2" || { echo "LỖI: $1"; fail=1; }; }

# Task 2: feature-example.md
E="$D/feature-example.md"
check "heading model UI ở feature/bookmarks/model/" 'grep -q "^## feature/bookmarks/model/" "$E"'
check "data/model/bookmark/ chỉ còn DtoModel" 'grep -q "^## data/model/bookmark/BookmarkDtoModel.kt" "$E" && ! grep -q "^## data/model/bookmark/:" "$E"'
check "có 2 DataSource" 'grep -q "class BookmarkRemoteDataSource(" "$E" && grep -q "class BookmarkLocalDataSource(" "$E"'
check "ioDispatcher ở repo + 2 DataSource" '[ "$(grep -c "ioDispatcher: CoroutineDispatcher = Dispatchers.IO" "$E")" -ge 3 ]'
check "không viết cứng flowOn(Dispatchers.IO)" '! grep -q "flowOn(Dispatchers.IO)" "$E"'
check "Impl dùng DataSource" 'grep -q "private val bookmarkLocalDataSource: BookmarkLocalDataSource" "$E"'
check "Koin repo/DataSource dạng lambda" '! grep -qE "singleOf\(::Bookmark(RepositoryImpl|RemoteDataSource|LocalDataSource)\)" "$E"'
check "UseCase đăng ký factory" 'grep -q "factoryOf(::GetAllBookmarksUseCase)" "$E"'
check "có Fake + test ViewModel" 'grep -q "class FakeBookmarkRepository : BookmarkRepository" "$E" && grep -q "class BookmarksViewModelTest" "$E"'

# Task 3: base-kit.md + naming-kdoc.md
B="$D/base-kit.md"; N="$D/naming-kdoc.md"
check "appModules có dataSourceModule" 'grep -q "dataSourceModule," "$B"'
check "UseCase dùng factory trong base-kit" 'grep -qE "factory(Of)?[ ({]" "$B"'
check "ghi chú lambda cho ioDispatcher" 'grep -q "ioDispatcher" "$B"'
check "ví dụ SavedStateHandle inject qua constructor" 'grep -q "savedStateHandle: SavedStateHandle," "$B" && ! grep -q "parametersOf" "$B"'
check "naming có DataSource + Fake" 'grep -q "XxxRemoteDataSource" "$N" && grep -q "XxxLocalDataSource" "$N" && grep -q "FakeXxx" "$N"'

# Task 4: architecture-layers.md
A="$D/architecture-layers.md"
check "architecture-layers.md tồn tại" '[ -f "$A" ]'
check "150–220 dòng" 'n=$(wc -l <"$A" 2>/dev/null || echo 0); [ "$n" -ge 150 ] && [ "$n" -le 220 ]'
check "đủ 5 heading" '( for h in "UI layer" "Domain layer" "Data layer" "Dự án cố ý làm khác Google" "Nguồn"; do grep -q "^## $h" "$A" || exit 1; done )'
check "bảng khác Google nhắc đủ D1 D2 C6 C8 + XML" '( for k in Channel stateIn RepositoryImpl Compose Flow; do grep -q "$k" "$A" || exit 1; done )'
check "đủ 5 link nguồn" '( for u in architecture/recommendations views/recommendations-views ui-layer/events domain-layer data-layer; do grep -q "developer.android.com/.*$u" "$A" || exit 1; done )'

# Task 5: SKILL.md
S="$D/SKILL.md"
check "SKILL.md ≤ 425 dòng" '[ "$(wc -l <"$S")" -le 425 ]'
check "trỏ tới architecture-layers.md" 'grep -q "architecture-layers.md" "$S"'
check "layout có feature/{feature}/model/ và data/datasource/" 'grep -q "feature/{feature}/model/" "$S" && grep -q "data/datasource/{feature}/" "$S"'
check "Step 0 nhận biết project cũ để UiState trong data/model" 'grep -q "data/model/{feature}/XxxUiState" "$S"'
check "data/model/...Ui... chỉ còn ở Step 0 + Red flags" '[ "$(grep -cE "data/model/[^ ]*Ui(State|Event|Model)" "$S")" -le 2 ]'
check "ioDispatcher + Hilt @IoDispatcher" 'grep -q "ioDispatcher" "$S" && grep -q "@IoDispatcher" "$S"'
check "không viết cứng flowOn(Dispatchers.IO) trong code mẫu của skill" '! grep -rqE "(^|[^\`])\.flowOn\(Dispatchers\.IO\)" "$D"'

check "cấm Context/AndroidViewModel" 'grep -q "AndroidViewModel" "$S"'
check "SavedStateHandle chỉ cho dữ liệu người dùng nhập" 'grep -q "SavedStateHandle" "$S"'
check "UseCase factory" 'grep -q "factory" "$S"'
check "mục Testing + FakeXxxRepository" 'grep -q "^## Testing" "$S" && grep -q "FakeXxxRepository" "$S"'
check "mục Jetpack Compose & Compose Multiplatform (CMP)" 'grep -q "^## Jetpack Compose & Compose Multiplatform (CMP)" "$S"'
check "Channel là lựa chọn cố ý" 'grep -q "intentionally" "$S"'

# Final review fixes
check "Koin lambda của repository luôn có kiểu interface" '! grep -rqE "single \{ *[A-Za-z]*RepositoryImpl\(" "$D"'
check "heading synthetic items không gán cho data layer" '! grep -q "^## Synthetic items come from the data layer" "$S"'
check "mapper ui → dto nằm trong file UiModel" 'grep -q "ui → dto, kept in the UiModel file" "$S"'

[ "$fail" -eq 0 ] && echo OK
exit "$fail"
