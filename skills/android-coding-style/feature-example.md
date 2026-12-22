# Worked example: "Bookmarks" feature

A list from Room, delete with a confirm dialog, tap to open the detail screen, and a refresh button that loads API suggestions. Copy this shape for any new feature. `{pkg}` = the app root package.

Layers: data models and sources live in `data/`, everything the screen renders lives in `feature/bookmarks/model/`. The repository uses both Room and the API, so it talks to two DataSources instead of `BookmarkDao` / `ApiInterface` directly. Saved bookmarks and suggestions are different data, so suggestions are not cached in Room; when the API and Room serve the **same** data, Room is the single source of truth (the API writes into Room, the UI only reads Room).

## data/database/entity/BookmarkEntity.kt

```kotlin
@Entity(tableName = BookmarkEntity.TABLE_NAME)
data class BookmarkEntity(
    @PrimaryKey(autoGenerate = true) val id: Long = 0,
    val title: String,
    val url: String,
    val createdAt: Long,
) {
    companion object {
        const val TABLE_NAME = "bookmark"
    }
}

fun BookmarkEntity.toDtoModel(): BookmarkDtoModel =
    BookmarkDtoModel(
        id = id,
        title = title,
        url = url,
        createdAt = createdAt,
    )
```

## data/database/dao/BookmarkDao.kt

```kotlin
@Dao
interface BookmarkDao {
    @Query("SELECT * FROM ${BookmarkEntity.TABLE_NAME} ORDER BY createdAt DESC")
    fun getAll(): Flow<List<BookmarkEntity>>

    @Query("DELETE FROM ${BookmarkEntity.TABLE_NAME} WHERE id = :id")
    suspend fun deleteById(id: Long)
}
```

## data/model/bookmark/BookmarkDtoModel.kt (the only model in data/)

```kotlin
// API DTOs carry @SerializedName
data class BookmarkDtoModel(
    @SerializedName("id")
    val id: Long,
    @SerializedName("title")
    val title: String,
    @SerializedName("url")
    val url: String,
    @SerializedName("created_at")
    val createdAt: Long,
)
```

## feature/bookmarks/model/: UiModel, UiState, ContentState, UiEvent

```kotlin
// BookmarkUiModel.kt: the mapper lives with the UI model
data class BookmarkUiModel(
    val id: Long,
    val title: String,
    val url: String,
    val createdAt: Long,
    val isSuggested: Boolean = false,
)

fun BookmarkDtoModel.toPresentation(isSuggested: Boolean = false): BookmarkUiModel =
    BookmarkUiModel(
        id = id,
        title = title,
        url = url,
        createdAt = createdAt,
        isSuggested = isSuggested,
    )

// BookmarksUiState.kt: one state object per screen holding source data only; combined values as extensions
data class BookmarksUiState(
    val bookmarksUiState: UiState<List<BookmarkUiModel>> = UiState.None,
    val suggestedUiState: UiState<List<BookmarkUiModel>> = UiState.None,
)

/** Danh sách hiển thị: bookmark gợi ý (nếu đã tải) đứng trước bookmark đã lưu. */
fun BookmarksUiState.getDisplayList(): List<BookmarkUiModel> {
    val suggested = (suggestedUiState as? UiState.Success)?.data.orEmpty()
    val saved = (bookmarksUiState as? UiState.Success)?.data.orEmpty()
    return suggested + saved
}

/** `true` khi đang tải bookmark gợi ý từ API. */
fun BookmarksUiState.isRefreshing(): Boolean = suggestedUiState is UiState.Loading

/** Layout đang hiển thị, chỉ dựa vào bookmark đã lưu (gợi ý lỗi không làm màn hình chuyển sang Error). */
fun BookmarksUiState.getContentState(): BookmarksContentState =
    when (bookmarksUiState) {
        is UiState.None, is UiState.Loading -> BookmarksContentState.Loading
        is UiState.Error -> BookmarksContentState.Error
        is UiState.Success ->
            if (getDisplayList().isEmpty()) BookmarksContentState.Empty else BookmarksContentState.Success
    }

// BookmarksContentState.kt: exactly one layout visible at a time
sealed class BookmarksContentState {
    data object Loading : BookmarksContentState()

    data object Error : BookmarksContentState()

    data object Empty : BookmarksContentState()

    data object Success : BookmarksContentState()
}

// BookmarksUiEvent.kt: one-shot effects decided by the ViewModel
sealed class BookmarksUiEvent {
    data object ShowRefreshError : BookmarksUiEvent()

    data object ShowDeleteSuccess : BookmarksUiEvent()
}
```

## data/remote/ApiInterface.kt (add the endpoint)

```kotlin
@GET("api/v1/bookmarks/suggested")
suspend fun getSuggestedBookmarks(): ApiObjectResponseData<List<BookmarkDtoModel>>
```

`ApiObjectResponseData<T>(message, @SerializedName("data") dataResponse: T, status, paging?)` is the standard response wrapper.

## data/datasource/bookmark/ (only because the repository uses both API and Room)

A DataSource wraps exactly one source and returns raw data. Wrapping into `Result` and `.catch` stay in the repository. Name it after the data (`Bookmark…`) plus the source kind (`Remote` / `Local`), never after the technology (`BookmarkRoomDataSource`).

```kotlin
// BookmarkRemoteDataSource.kt
/** Đọc bookmark từ API. */
class BookmarkRemoteDataSource(
    private val apiInterface: ApiInterface,
    private val ioDispatcher: CoroutineDispatcher = Dispatchers.IO,
) {
    /** Gọi API lấy bookmark gợi ý (network, emit 1 lần). */
    fun fetchSuggestedBookmarks(): Flow<List<BookmarkDtoModel>> =
        flow { emit(apiInterface.getSuggestedBookmarks().dataResponse) }
            .flowOn(ioDispatcher)
}

// BookmarkLocalDataSource.kt
/** Đọc/ghi bookmark đã lưu trong Room. */
class BookmarkLocalDataSource(
    private val bookmarkDao: BookmarkDao,
    private val ioDispatcher: CoroutineDispatcher = Dispatchers.IO,
) {
    /** Theo dõi bookmark đã lưu; emit lại mỗi khi bảng thay đổi. */
    fun observeBookmarks(): Flow<List<BookmarkDtoModel>> =
        bookmarkDao.getAll()
            .map { entities -> entities.map { it.toDtoModel() } }
            .flowOn(ioDispatcher)

    /** Xoá bookmark theo [id] khỏi Room (ghi DB). */
    suspend fun deleteBookmark(id: Long) {
        withContext(ioDispatcher) { bookmarkDao.deleteById(id) }
    }
}
```

## data/repository/bookmarkRepository/

```kotlin
interface BookmarkRepository {
    fun getAllBookmarks(): Flow<Result<List<BookmarkDtoModel>>>

    fun getSuggestedBookmarks(): Flow<Result<List<BookmarkDtoModel>>>

    suspend fun deleteBookmark(id: Long)
}
```

```kotlin
// ioDispatcher has a default, so DI passes only the DataSources; tests pass a test dispatcher
class BookmarkRepositoryImpl(
    private val bookmarkLocalDataSource: BookmarkLocalDataSource,
    private val bookmarkRemoteDataSource: BookmarkRemoteDataSource,
    private val ioDispatcher: CoroutineDispatcher = Dispatchers.IO,
) : BookmarkRepository {

    override fun getAllBookmarks(): Flow<Result<List<BookmarkDtoModel>>> =
        bookmarkLocalDataSource.observeBookmarks()
            .map<List<BookmarkDtoModel>, Result<List<BookmarkDtoModel>>> { bookmarks -> Result.Success(bookmarks) }
            .catch { e ->
                if (e is CancellationException) throw e
                emit(Result.Error(e))
            }
            .flowOn(ioDispatcher)

    override fun getSuggestedBookmarks(): Flow<Result<List<BookmarkDtoModel>>> =
        bookmarkRemoteDataSource.fetchSuggestedBookmarks()
            .map<List<BookmarkDtoModel>, Result<List<BookmarkDtoModel>>> { bookmarks ->
                Timber.tag(TAG).d("getSuggestedBookmarks: success ${bookmarks.size}")
                Result.Success(bookmarks)
            }
            .catch { e ->
                if (e is CancellationException) throw e
                Timber.tag(TAG).d("getSuggestedBookmarks: error $e")
                emit(Result.Error(e))
            }
            .flowOn(ioDispatcher)

    override suspend fun deleteBookmark(id: Long) {
        bookmarkLocalDataSource.deleteBookmark(id)
    }

    companion object {
        private const val TAG = "BookmarkRepository"
    }
}
```

## domain/usecase/bookmark/

```kotlin
class GetAllBookmarksUseCase(
    private val repository: BookmarkRepository,
) {
    operator fun invoke(): Flow<Result<List<BookmarkDtoModel>>> = repository.getAllBookmarks()
}

class DeleteBookmarkUseCase(
    private val repository: BookmarkRepository,
) {
    suspend operator fun invoke(id: Long) {
        repository.deleteBookmark(id)
    }
}
```

(A simple feature may inject the repository straight into the ViewModel. Add use cases when logic combines repositories or is reused. A use case holds no state and is main-safe: the repository already moves work to `ioDispatcher`. It may call other use cases.)

## feature/bookmarks/BookmarksViewModel.kt

```kotlin
class BookmarksViewModel(
    private val getAllBookmarksUseCase: GetAllBookmarksUseCase,
    private val deleteBookmarkUseCase: DeleteBookmarkUseCase,
    private val bookmarkRepository: BookmarkRepository,
) : BaseViewModel<BookmarksUiState, BookmarksUiEvent>(BookmarksUiState()) {

    private var refreshJob: Job? = null

    /**
     * Bắt đầu theo dõi bookmark đã lưu trong Room.
     * Bỏ qua nếu đang tải hoặc đã có dữ liệu, trừ khi [forceReload] (nút Retry).
     */
    fun loadBookmarks(forceReload: Boolean = false) {
        // Room Flow keeps emitting: don't stack a second collector when the view is recreated
        val current = getCurrentState().bookmarksUiState
        if (!forceReload && (current is UiState.Loading || current is UiState.Success)) return
        setState { copy(bookmarksUiState = UiState.Loading) }
        handleApiCall(
            apiCall = { getAllBookmarksUseCase() },
            onSuccess = { dtoList ->
                setState { copy(bookmarksUiState = UiState.Success(dtoList.map { it.toPresentation() })) }
            },
            onError = { error ->
                Timber.tag(TAG).e(error, "Failed to load bookmarks")
                setState { copy(bookmarksUiState = UiState.Error(error)) }
            },
        )
    }

    /**
     * Gọi API lấy bookmark gợi ý. Bỏ qua nếu đang tải; lỗi thì bắn [BookmarksUiEvent.ShowRefreshError].
     */
    fun refreshSuggestedBookmarks() {
        if (uiState.value.isRefreshing()) return
        refreshJob?.cancel()
        setState { copy(suggestedUiState = UiState.Loading) }
        refreshJob = launchIO {
            bookmarkRepository.getSuggestedBookmarks().collect { result -> applySuggestedBookmarksResult(result) }
        }
    }

    // Each `when` branch is one line: the work lives in the named function below
    private suspend fun applySuggestedBookmarksResult(result: Result<List<BookmarkDtoModel>>) {
        when (result) {
            is Result.Success -> setState {
                copy(suggestedUiState = UiState.Success(result.data.map { it.toPresentation(isSuggested = true) }))
            }

            is Result.Error -> {
                setState { copy(suggestedUiState = UiState.Error(result.error)) }
                setEvent(BookmarksUiEvent.ShowRefreshError)
            }
        }
    }

    /** Xoá bookmark khỏi Room (Room Flow tự cập nhật danh sách), rồi bắn [BookmarksUiEvent.ShowDeleteSuccess]. */
    fun deleteBookmark(id: Long) {
        launchIO(
            onError = { error ->
                Timber.tag(TAG).e(error, "Failed to delete bookmark")
            },
        ) {
            deleteBookmarkUseCase(id)
            setEvent(BookmarksUiEvent.ShowDeleteSuccess)
        }
    }

    override fun onCleared() {
        super.onCleared()
        refreshJob?.cancel()
    }

    companion object {
        private const val TAG = "BookmarksViewModel"
    }
}
```

## feature/bookmarks/BookmarksFragment.kt: lifecycle wiring + one-line observers only

```kotlin
class BookmarksFragment :
    BaseFragment<FragmentBookmarksBinding, BookmarksViewModel>(
        FragmentBookmarksBinding::inflate,
        BookmarksViewModel::class,
    ),
    BookmarkAdapter.Listener {

    val adapter = BookmarkAdapter()

    override fun init(view: View, savedInstanceState: Bundle?) {
        initView()
        onBackEvent()
        refreshEvent()
        retryEvent()
    }

    override fun subscribeObserver(view: View) {
        viewModel.uiState
            .map { it.getContentState() }
            .distinctUntilChanged()
            .collectFlowOnView(viewLifecycleOwner) { updateContentState(it) }

        viewModel.uiState
            .map { it.getDisplayList() }
            .distinctUntilChanged()
            .collectFlowOnView(viewLifecycleOwner) { updateBookmarksInfo(it) }

        viewModel.uiState
            .map { it.isRefreshing() }
            .distinctUntilChanged()
            .collectFlowOnView(viewLifecycleOwner) { updateRefreshButtonState(it) }

        viewModel.uiEvent.collectFlowOnView(viewLifecycleOwner) { handleUiEvent(it) }
    }

    override fun onClickItem(item: BookmarkUiModel) {
        navigateToDetail(item.id)
    }

    override fun onDeleteItem(item: BookmarkUiModel) {
        showConfirmDeleteDialog(item)
    }
}
```

## feature/bookmarks/BookmarksFragmentEx.kt: view setup, render functions, events, navigation, dialogs

Order: setup + back → one `// region` per screen area (its events, renders and dialogs) → content state + events. Every public function has a one-line KDoc.

```kotlin
/** Gắn adapter cho danh sách và bắt đầu tải bookmark đã lưu. */
fun BookmarksFragment.initView() {
    adapter.setListener(this)
    binding.rvBookmarks.adapter = adapter
    viewModel.loadBookmarks()
}

/** Back của thiết bị và nút ← trên toolbar. */
fun BookmarksFragment.onBackEvent() {
    onSystemBack { backEvent() }
    binding.ivBack.setPreventDoubleClick { backEvent() }
}

/** Rời màn Bookmarks. */
fun BookmarksFragment.backEvent() {
    navigator.navigateUp()
}

// region Bookmark list

/** Đổ danh sách (gợi ý + đã lưu) vào RecyclerView. */
fun BookmarksFragment.updateBookmarksInfo(items: List<BookmarkUiModel>) {
    adapter.submitList(items)
}

/** Nút Retry trên layout lỗi: tải lại bookmark đã lưu. */
fun BookmarksFragment.retryEvent() {
    binding.btnRetry.setPreventDoubleClick { viewModel.loadBookmarks(forceReload = true) }
}

/** Mở màn chi tiết của bookmark được chạm. */
fun BookmarksFragment.navigateToDetail(bookmarkId: Long) {
    navigator.navigateTo(
        R.id.action_bookmarksFragment_to_bookmarkDetailFragment,
        bundleOf(BundleKey.KEY_BOOKMARK_ID to bookmarkId),
    )
}

/** Dialog xác nhận xoá [item]; bấm Delete thì ViewModel xoá. */
fun BookmarksFragment.showConfirmDeleteDialog(item: BookmarkUiModel) {
    val dialog = ConfirmDeleteBookmarkDialog.newInstance(onConfirm = { viewModel.deleteBookmark(item.id) })
    safeShowDialog(dialog)
}

// endregion

// region Refresh suggestions

/** Nút Refresh: tải bookmark gợi ý từ API. */
fun BookmarksFragment.refreshEvent() {
    binding.btnRefresh.setPreventDoubleClickScaleView { viewModel.refreshSuggestedBookmarks() }
}

/** Khoá nút Refresh trong lúc đang tải gợi ý. */
fun BookmarksFragment.updateRefreshButtonState(isRefreshing: Boolean) {
    binding.btnRefresh.isEnabled = !isRefreshing
}

// endregion

/** Chỉ một layout hiển thị: loading / lỗi / rỗng / danh sách. */
fun BookmarksFragment.updateContentState(contentState: BookmarksContentState) {
    binding.progressBarLoading.isVisible = contentState is BookmarksContentState.Loading
    binding.layoutError.isVisible = contentState is BookmarksContentState.Error
    binding.layoutEmpty.isVisible = contentState is BookmarksContentState.Empty
    binding.rvBookmarks.isVisible = contentState is BookmarksContentState.Success
}

/** Xử lý hiệu ứng một lần từ ViewModel. */
fun BookmarksFragment.handleUiEvent(event: BookmarksUiEvent) {
    when (event) {
        is BookmarksUiEvent.ShowRefreshError -> displayToast(getString(R.string.cannot_load_suggested_bookmarks))
        is BookmarksUiEvent.ShowDeleteSuccess -> displayToast(getString(R.string.bookmark_deleted))
    }
}
```

The detail screen reads the id in its own `initView()`, not through constructor or Koin params:

```kotlin
fun BookmarkDetailFragment.initView() {
    val bookmarkId = arguments?.getLong(BundleKey.KEY_BOOKMARK_ID) ?: return
    viewModel.loadBookmark(bookmarkId)
}
```

## feature/bookmarks/adapter/BookmarkAdapter.kt

```kotlin
class BookmarkAdapter :
    BaseListAdapter<BookmarkUiModel, LayoutItemBookmarkBinding>(
        createDiffCallback(
            areItemsTheSame = { oldItem, newItem -> oldItem.id == newItem.id && oldItem.isSuggested == newItem.isSuggested },
            areContentsTheSame = { oldItem, newItem -> oldItem == newItem },
        ),
    ) {
    interface Listener {
        fun onClickItem(item: BookmarkUiModel)

        fun onDeleteItem(item: BookmarkUiModel)
    }

    private var listener: Listener? = null

    fun setListener(listener: Listener) {
        this.listener = listener
    }

    override fun inflateBinding(
        inflater: LayoutInflater,
        parent: ViewGroup,
        viewType: Int,
    ): LayoutItemBookmarkBinding = LayoutItemBookmarkBinding.inflate(inflater, parent, false)

    override fun bindView(
        binding: LayoutItemBookmarkBinding,
        item: BookmarkUiModel,
        position: Int,
    ) {
        binding.tvTitle.text = item.title
        binding.tvUrl.text = item.url
        // Format display values in the adapter, not in the UiModel
        binding.tvCreatedAt.text = DATE_TIME_FORMAT.format(Date(item.createdAt))
        binding.ivDelete.isVisible = !item.isSuggested

        binding.root.setPreventDoubleClick {
            listener?.onClickItem(item)
        }

        binding.ivDelete.setPreventDoubleClick {
            listener?.onDeleteItem(item)
        }
    }

    companion object {
        private val DATE_TIME_FORMAT = SimpleDateFormat("dd/MM/yyyy HH:mm", Locale.getDefault())
    }
}
```

For mixed row types (content + section header), use a `sealed class XxxItem { data class Content(..); data class Header(..) }`, `BaseListAdapter<XxxItem, ViewBinding>`, `getItemViewType` with `ITEM_VIEW_TYPE_*` constants, and `when (binding) { is LayoutItemXBinding -> … }` in `bindView`.

## feature/bookmarks/dialog/ConfirmDeleteBookmarkDialog.kt

Custom layout `dialog_confirm_delete_bookmark.xml`: a root `ConstraintLayout` with the card as its first child, plus `tvTitle`, `btnCancel` and `btnDelete`.

```kotlin
class ConfirmDeleteBookmarkDialog :
    BaseDialogFragment<DialogConfirmDeleteBookmarkBinding>(DialogConfirmDeleteBookmarkBinding::inflate) {

    private var onConfirm: (() -> Unit)? = null

    override fun addEvent(savedInstanceState: Bundle?) {
        super.addEvent(savedInstanceState)

        binding.btnCancel.setPreventDoubleClick {
            dismiss()
        }

        binding.btnDelete.setPreventDoubleClickScaleView {
            onConfirm?.invoke()
            dismiss()
        }
    }

    companion object {
        fun newInstance(onConfirm: () -> Unit): ConfirmDeleteBookmarkDialog =
            ConfirmDeleteBookmarkDialog().apply {
                this.onConfirm = onConfirm
            }
    }
}
```

If the dialog must survive recreation or talk back to its host often, use `interface Listener` + `setListener()` and resolve it via `(parentFragment as? Listener) ?: listener`.

## DI registration

```kotlin
// DatabaseModule
single<BookmarkDao> { get<AppDatabase>().bookmarkDao() }

// DataSourceModule: lambda form, so the default ioDispatcher is kept (no dispatcher bean in Koin)
single { BookmarkRemoteDataSource(apiInterface = get()) }
single { BookmarkLocalDataSource(bookmarkDao = get()) }

// RepositoryModule: lambda form for the same reason
single<BookmarkRepository> {
    BookmarkRepositoryImpl(
        bookmarkLocalDataSource = get(),
        bookmarkRemoteDataSource = get(),
    )
}

// UseCaseModule: use cases are stateless, so a new instance per injection (factory)
val bookmarkUseCaseModule =
    module {
        factoryOf(::GetAllBookmarksUseCase)
        factoryOf(::DeleteBookmarkUseCase)
    }

// ViewModelModule
viewModelOf(::BookmarksViewModel)
```

Don't register a class whose constructor has a default `ioDispatcher` with `singleOf(::X)`: the constructor-reference DSL resolves every parameter with `get()` and fails at runtime with no `CoroutineDispatcher` definition.

## test/{pkg}/feature/bookmarks/: Fake repository + ViewModel test

JUnit4 + `kotlinx-coroutines-test`. Prefer a Fake (a small working implementation) over a mock.

```kotlin
// FakeBookmarkRepository.kt
/** Repository giả cho test: dữ liệu nằm trong bộ nhớ, kết quả gợi ý đặt trước qua [suggestedResult]. */
class FakeBookmarkRepository : BookmarkRepository {
    val bookmarks = MutableStateFlow<List<BookmarkDtoModel>>(emptyList())
    var suggestedResult: Result<List<BookmarkDtoModel>> = Result.Success(emptyList())

    override fun getAllBookmarks(): Flow<Result<List<BookmarkDtoModel>>> =
        bookmarks.map { Result.Success(it) }

    override fun getSuggestedBookmarks(): Flow<Result<List<BookmarkDtoModel>>> = flowOf(suggestedResult)

    override suspend fun deleteBookmark(id: Long) {
        bookmarks.update { list -> list.filterNot { it.id == id } }
    }
}

// BookmarksViewModelTest.kt
class BookmarksViewModelTest {
    private val repository = FakeBookmarkRepository()
    private lateinit var viewModel: BookmarksViewModel

    @Before
    fun setUp() {
        Dispatchers.setMain(UnconfinedTestDispatcher()) // viewModelScope needs Dispatchers.Main
        viewModel =
            BookmarksViewModel(
                getAllBookmarksUseCase = GetAllBookmarksUseCase(repository),
                deleteBookmarkUseCase = DeleteBookmarkUseCase(repository),
                bookmarkRepository = repository,
            )
    }

    @After
    fun tearDown() {
        Dispatchers.resetMain()
    }

    @Test
    fun loadBookmarks_showsSavedBookmarks() = runTest {
        repository.bookmarks.value = listOf(BookmarkDtoModel(id = 1, title = "Kotlin", url = "https://kotlinlang.org", createdAt = 0))

        viewModel.loadBookmarks()

        // launchIO runs on the real Dispatchers.IO: wait for the state instead of reading .value right away
        val state = viewModel.uiState.first { it.bookmarksUiState is UiState.Success }
        assertEquals(listOf(1L), (state.bookmarksUiState as UiState.Success).data.map { it.id })
    }

    @Test
    fun refreshSuggestedBookmarks_error_sendsShowRefreshError() = runTest {
        repository.suggestedResult = Result.Error(IOException("offline"))

        viewModel.refreshSuggestedBookmarks()

        assertEquals(BookmarksUiEvent.ShowRefreshError, viewModel.uiEvent.first())
    }
}
```

A repository or DataSource test passes the test dispatcher as `ioDispatcher` (`BookmarkLocalDataSource(fakeDao, ioDispatcher = UnconfinedTestDispatcher(testScheduler))`) instead of patching `Dispatchers.IO`.

## Navigation + resources

- `nav_main.xml`: `<action android:id="@+id/action_bookmarksFragment_to_bookmarkDetailFragment" app:destination="@id/bookmarkDetailFragment" />`
- `BundleKey.KEY_BOOKMARK_ID`
- Layout `fragment_bookmarks.xml` ids: `ivBack`, `btnRefresh`, `rvBookmarks`, `progressBarLoading`, `layoutEmpty`, `layoutError`, `btnRetry`. Every text is `@string/…`, every color `@color/…`, every size `@dimen/_Xdp`.
