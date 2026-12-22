# Kiến trúc UI / Domain / Data: dự án so với Android Developers

File này giải thích **vì sao** các quy tắc kiến trúc trong `SKILL.md` lại như vậy. Quy tắc bắt buộc nằm ở `SKILL.md`. File này chỉ dùng để tra lý do, và để agent không tự "sửa cho đúng Google" ở những chỗ dự án cố ý làm khác.

Mức độ khuyến nghị lấy từ trang của Google (đọc tháng 11/2026):

- **Strongly recommended**: nên làm, trừ khi xung đột căn bản với cách làm của dự án.
- **Recommended**: thường giúp app tốt hơn.
- **Optional**: có ích trong một số trường hợp.

Một số mức trong tài liệu ghi theo trang Views (`recommendations-views`), vì dự án dùng XML/ViewBinding.

## Tổng quan các tầng

| Tầng | Thư mục (project mới) | Chứa gì |
|---|---|---|
| UI | `feature/{feature}/` + `feature/{feature}/model/` | Fragment, FragmentEx, ViewModel, adapter, dialog; `XxxUiModel` (kèm `toPresentation()`), `XxxUiState`, `XxxUiEvent`, `XxxContentState`, `XxxItem` |
| Domain (không bắt buộc) | `domain/usecase/{feature}/` | `VerbNounUseCase` |
| Data | `data/` | `XxxDtoModel`, Entity + DAO, `ApiInterface`, `data/datasource/{feature}/`, `XxxRepository` + `XxxRepositoryImpl` |

Ví dụ Bookmarks (`feature-example.md`) sau khi tách tầng:

```
{root}/
├── data/
│   ├── database/entity/BookmarkEntity.kt        (+ toDtoModel())
│   ├── database/dao/BookmarkDao.kt
│   ├── model/bookmark/BookmarkDtoModel.kt       (model duy nhất trong data/)
│   ├── remote/ApiInterface.kt                   (getSuggestedBookmarks)
│   ├── datasource/bookmark/
│   │   ├── BookmarkRemoteDataSource.kt          (bọc ApiInterface)
│   │   └── BookmarkLocalDataSource.kt           (bọc BookmarkDao)
│   └── repository/bookmarkRepository/
│       ├── BookmarkRepository.kt
│       └── BookmarkRepositoryImpl.kt            (Result + catch + flowOn(ioDispatcher))
├── domain/usecase/bookmark/                     (GetAllBookmarksUseCase, DeleteBookmarkUseCase)
└── feature/bookmarks/
    ├── BookmarksFragment.kt, BookmarksFragmentEx.kt, BookmarksViewModel.kt
    ├── adapter/, dialog/
    └── model/
        ├── BookmarkUiModel.kt                   (+ BookmarkDtoModel.toPresentation())
        ├── BookmarksUiState.kt                  (+ getDisplayList(), getContentState())
        ├── BookmarksContentState.kt
        └── BookmarksUiEvent.kt
```

Chiều phụ thuộc chỉ đi một hướng: `feature` → `domain` → `data`. `data/` không import gì từ `feature/`, nên `toPresentation()` nằm cạnh UiModel chứ không nằm cạnh DtoModel.

Google cũng **Strongly recommended** việc tách rõ tầng UI và tầng data, và đặt mọi truy cập dữ liệu sau một repository, kể cả khi repository chỉ có một nguồn. Dự án làm theo cả hai.

## UI layer

### Google khuyến nghị

- Theo UDF: ViewModel đưa state ra, UI gọi hàm của ViewModel. **Strongly recommended**.
- Thu thập state theo lifecycle. **Strongly recommended**.
- ViewModel không phụ thuộc lifecycle: không truyền `Activity`, `Context`, `Resources`. **Strongly recommended**.
- Không dùng `AndroidViewModel`, không dùng `Application` trong ViewModel. Trang Views ghi **Strongly recommended**, trang chung ghi **Recommended**.
- Đưa ra một `uiState` dạng `StateFlow`. **Recommended**. Nếu dữ liệu là stream thì Google gợi ý dùng `stateIn(WhileSubscribed(5000))`, còn trường hợp đơn giản thì `MutableStateFlow` cũng chấp nhận được.
- Không gửi event từ ViewModel lên UI; xử lý xong thì cập nhật state. **Strongly recommended**.
- Dùng một Activity duy nhất. **Recommended** (Views).
- Dùng Compose cho app mới. **Strongly recommended** (trang chung).

### Dự án làm gì

- **UDF, một UiState:** làm theo. `BaseViewModel<State, Event>` giữ một `MutableStateFlow`, cập nhật bằng `setState { copy() }`. Giá trị suy ra được thì viết thành extension `getXxx()`/`isXxx()`, không lưu thành field riêng.
- **Thu thập theo lifecycle:** làm theo, qua `collectFlowOnView(viewLifecycleOwner)` (bên trong là `repeatOnLifecycle`). Fragment không tự override lifecycle mà để `BaseFragment` lo; code feature viết trong `init()` / `subscribeObserver()`.
- **Không có `Context` trong ViewModel:** làm theo và đưa vào Red flags. Text hiển thị truyền lên dạng `@StringRes Int`, Fragment tự gọi `getString()`. Việc nào cần `Context` (SharedPreferences, file, đọc tài nguyên) thì chuyển xuống tầng data, inject qua Koin.
- **Model của UI nằm ở UI layer:** `XxxUiModel`, `XxxUiState`, `XxxUiEvent`, `XxxContentState`, `XxxItem` nằm ở `feature/{feature}/model/`. Lý do: các class này chỉ phục vụ màn hình. Để chúng trong `data/` làm tầng data phải biết UI cần gì, và khi xoá một feature dễ sót file.
- **Project cũ:** project cũ đã để UiState trong `data/model/{feature}/` thì feature mới cũng đặt ở đó, file cũ giữ nguyên. Hai kiểu lẫn lộn trong một project còn khó đọc hơn để tất cả sai chỗ theo cùng một kiểu.
- **`SavedStateHandle`:** chỉ dùng cho dữ liệu người dùng nhập mà phải giữ lại khi hệ thống kill app (từ khoá tìm kiếm, bản nháp form). Koin tự truyền `SavedStateHandle` khi ViewModel có tham số đó trong constructor. Id của màn hình vẫn đọc từ `arguments` rồi gọi `viewModel.loadX(id)` như cũ, cho mọi màn hình đi cùng một đường.
- **Event:** **cố ý làm khác** (xem bảng bên dưới).
- **Một Activity:** làm theo (`MainActivity` + Navigation Component).
- **Compose:** **cố ý làm khác**, giữ XML/ViewBinding.

### Vì sao giữ `Channel` cho event

Google muốn mọi event từ ViewModel thành state: ViewModel đặt `userMessage = "..."`, UI hiện xong thì gọi lại `userMessageShown()` để xoá. Lý do của Google là event kiểu này sống sót khi xoay màn hình và không bao giờ bị mất.

Dự án giữ `Channel(BUFFERED).receiveAsFlow()` + `XxxUiEvent` vì:

1. `Channel` có buffer nên event vẫn được giữ khi view bị ẩn (`STOPPED`), lúc view quay lại mới được giao. Mỗi event chỉ có một người nhận.
2. Mỗi event dạng state cần thêm một field trong UiState và một hàm "đã xử lý xong", và Fragment phải nhớ gọi hàm đó. Quên gọi là toast hiện lại sau mỗi lần xoay màn hình, đúng loại lỗi mà quy tắc "không lưu cờ `showToast` trong UiState" muốn tránh.
3. `BaseViewModel` trong base kit đã có `setEvent()` / `uiEvent`. Đổi sang cách của Google nghĩa là viết lại base kit và mọi màn hình đang chạy.

Cái giá: event phát ra đúng lúc ViewModel bị huỷ (đóng hẳn màn hình) sẽ mất. Với toast, điều hướng, dialog thì chấp nhận được. Thứ gì phải còn trên màn hình sau khi xoay thì vẫn là UiState, không phải event.

## Domain layer

### Google khuyến nghị

- Domain layer **không bắt buộc**. Chỉ **Recommended in big apps**: khi logic được dùng lại ở nhiều ViewModel, hoặc để ViewModel bớt phức tạp.
- Tên: động từ thì hiện tại + danh từ + `UseCase` (`GetAllBookmarksUseCase`).
- Gọi an toàn trên main thread (main-safe), không giữ state, không có lifecycle riêng; mỗi lần dùng tạo một instance mới.
- Được gọi UseCase khác. Có thể dùng `operator fun invoke()`.
- UI vẫn được gọi thẳng repository nếu dự án muốn.

### Dự án làm gì

- Làm theo cả. Chỉ tạo UseCase khi logic kết hợp nhiều repository hoặc được dùng lại; feature đơn giản thì inject thẳng repository vào ViewModel.
- Koin đăng ký UseCase bằng `factory` / `factoryOf` vì UseCase không giữ state. Đăng ký `single` không sai ngay, nhưng dễ làm ai đó sau này thêm state vào và dùng chung giữa các màn hình.
- UseCase không tự đổi dispatcher; repository/DataSource đã chạy trên `ioDispatcher`, nên UseCase main-safe sẵn.

## Data layer

### Google khuyến nghị

- Repository đưa dữ liệu ra cho app, gom các thay đổi về một chỗ, giải quyết xung đột giữa các nguồn và chứa business logic. DataSource chỉ làm việc với **một** nguồn (network, DB, file).
- Tên DataSource: loại dữ liệu + loại nguồn + `DataSource` (`NewsRemoteDataSource`). Không đặt theo công nghệ (`UserSharedPreferencesDataSource`).
- Mỗi repository có **một nguồn sự thật**. Với app offline-first, nguồn đó là DB local.
- Repository và DataSource phải main-safe: inject dispatcher, hoặc dùng API vốn đã main-safe.
- Thao tác chạy một lần dùng `suspend`, dữ liệu thay đổi theo thời gian dùng `Flow`. Dữ liệu đưa ra phải immutable.
- Lỗi: `try/catch` cho `suspend`, toán tử `catch` cho `Flow`.

### Dự án làm gì

- **DataSource:** chỉ bắt buộc khi repository dùng **cả** API lẫn DB. Khi đó có `XxxRemoteDataSource` (bọc `ApiInterface`) và `XxxLocalDataSource` (bọc DAO), đặt ở `data/datasource/{feature}/`. Repository chỉ có một nguồn thì gọi thẳng `ApiInterface`/DAO: một lớp bọc chỉ chuyển tiếp lời gọi thì không giúp gì.
- **Một nguồn sự thật:** khi **cùng một loại dữ liệu** vừa lấy từ API vừa lưu DB thì DB là nguồn duy nhất: API ghi vào DB, UI chỉ đọc DB. Nếu API và DB phục vụ hai loại dữ liệu khác nhau (Bookmarks: bookmark đã lưu nằm trong Room, gợi ý chỉ lấy từ API) thì không bắt buộc lưu cache.
- **Dispatcher:** Repository và DataSource nhận `private val ioDispatcher: CoroutineDispatcher = Dispatchers.IO` qua constructor và dùng `.flowOn(ioDispatcher)` hoặc `withContext(ioDispatcher)`. Không viết cứng `Dispatchers.IO` ở trong thân hàm.
  - Lợi ích: test truyền test dispatcher vào mà không phải sửa `Dispatchers.IO` toàn cục.
  - Koin: đăng ký bằng lambda (`single<XxxRepository> { XxxRepositoryImpl(get(), get()) }`) để dùng giá trị mặc định; phải ghi kiểu interface, nếu không Koin chỉ đăng ký `XxxRepositoryImpl` và chỗ cần `XxxRepository` sẽ lỗi khi chạy. `singleOf(::X)` sẽ `get()` cả tham số dispatcher rồi lỗi khi chạy.
  - Hilt: bỏ qua giá trị mặc định của Kotlin, nên phải cung cấp một lần `@IoDispatcher CoroutineDispatcher` trong một `@Module`.
- **Flow:** **cố ý làm khác** một phần. Repository đọc dữ liệu luôn trả `Flow<Result<T>>`, kể cả khi chỉ đọc một lần. Hàm `suspend` dùng cho thao tác ghi.
- **Lỗi:** làm theo. `.catch { if (e is CancellationException) throw e; emit(Result.Error(e)) }`. Bắt buộc ném lại `CancellationException` để việc huỷ coroutine vẫn chạy đúng.
- **Tên class:** **cố ý làm khác**, giữ `XxxRepositoryImpl`.

### Test

Google **Strongly recommended**: unit test cho ViewModel và tầng data, ưu tiên Fake hơn mock, và kiểm tra `StateFlow` qua `value`. Dự án làm theo, với 2 điều chỉnh:

- Fake đặt tên `FakeXxxRepository` và implement interface repository bằng dữ liệu trong bộ nhớ (`MutableStateFlow`).
- `launchIO` của `BaseViewModel` chạy trên `Dispatchers.IO` thật, nên test ViewModel phải chờ bằng `uiState.first { … }` thay vì đọc `.value` ngay. `Dispatchers.setMain(...)` đặt trong `@Before`, vì `viewModelScope` cần `Dispatchers.Main`.
- Test repository/DataSource thì truyền test dispatcher vào `ioDispatcher`.
- Không bắt mọi task phải có test. Ví dụ đầy đủ ở `feature-example.md`.

## Dự án cố ý làm khác Google

Gặp những chỗ dưới đây, **đừng sửa code dự án cho giống Google**, kể cả khi người dùng dẫn tài liệu của Google, trừ khi họ yêu cầu đổi cả base kit.

| Chủ đề | Google | Dự án | Lý do |
|---|---|---|---|
| Event một lần (toast, điều hướng, dialog) | Biến thành UI state + hàm `xxxShown()` | `Channel(BUFFERED)` + `XxxUiEvent` + `setEvent()` / `handleUiEvent()` | Gọn hơn; khớp base kit; event chỉ được nhận một lần và vẫn được giữ khi view bị ẩn. Cách của Google cần thêm field và hàm "đã xử lý" cho mỗi event, và phải viết lại `BaseViewModel` |
| Tạo `uiState` từ stream | `stateIn(WhileSubscribed(5000))` | `MutableStateFlow` + `setState { copy() }`; Room Flow được collect một lần trong ViewModel, có guard để không collect lại khi view được tạo lại | Google ghi rằng dùng `MutableStateFlow` là chấp nhận được; một kiểu viết cho mọi màn hình; khớp `handleApiCall` |
| Tên class implement | `OfflineFirstXxxRepository`, nếu không nghĩ ra tên thì `DefaultXxxRepository` (Optional) | `XxxRepositoryImpl` | Mọi project theo base kit này đang dùng tên này. Đây là khuyến nghị Optional, đổi tên thì không thu được gì |
| UI toolkit | Compose (Strongly recommended cho app mới) | XML + ViewBinding | Base kit, adapter, dialog và đội ngũ đều đang dùng View. Chuyển sang Compose là một dự án riêng, không phải một quy tắc code |
| Flow hay suspend | `suspend` cho thao tác một lần, `Flow` cho dữ liệu thay đổi | Ưu tiên Flow: repository đọc dữ liệu trả `Flow<Result<T>>`; `suspend` cho ghi | Một kiểu trả về cho mọi lần đọc, cùng đi qua `handleApiCall` / `collect`; người dùng chốt cách này |
| DI | Hilt (Recommended) | Koin; project nào đang dùng Hilt thì giữ Hilt | Base kit viết cho Koin; không bao giờ thêm framework DI thứ hai |

## Nguồn

Đọc ngày 2026-11-27:

- Recommendations for Android architecture: https://developer.android.com/topic/architecture/recommendations
- Recommendations for Android architecture (Views): https://developer.android.com/topic/architecture/views/recommendations-views
- UI events: https://developer.android.com/topic/architecture/ui-layer/events
- Domain layer: https://developer.android.com/topic/architecture/domain-layer
- Data layer: https://developer.android.com/topic/architecture/data-layer
- Koin, SavedStateHandle: https://insert-koin.io/docs/reference/koin-android/viewmodel
