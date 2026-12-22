---
name: android-coding-style
description: Use ONLY in Android or Jetpack Compose Multiplatform (CMP) projects when writing, generating, scaffolding, refactoring or reviewing Kotlin code (Fragment, Composable, ViewModel, UiState, UiEvent, RecyclerView adapter, DialogFragment, BottomSheet, Room, Retrofit/Ktor, repository, use case, Koin/Hilt module), including brand-new or empty Android/CMP projects. Also use in Android/CMP projects when naming or renaming Kotlin functions, classes or properties, writing/reviewing KDoc, splitting long or nested functions, or grouping code with // region. Skip for non-Android, non-CMP projects.
---

# Android Coding Style

## Overview

Every Android screen is built on one **base kit** (BaseFragment, BaseViewModel, BaseListAdapter, BaseDialogFragment, Navigator, Result/UiState, coroutine launchers, click/flow helpers) and one **feature recipe** (Fragment + FragmentEx + ViewModel + UiState). Code that skips the kit is wrong even if it works.

**Violating the letter of these rules is violating the spirit.** "The project is empty", "the PM wants it today", and "plain AndroidX is more standard" are not exceptions.

**Requirements first:** if `requirements/acceptance.json` (from `android-requirement-audit`) exists, implement exactly its acceptance criteria (AC); behavior with no AC → ask, don't decide.

## Step 0: Bootstrap the base kit (mandatory in every project)

Look for `BaseFragment`, `BaseViewModel`, `BaseListAdapter`, `BaseDialogFragment`, `Navigator`, `Result`, `UiState`, `launchIO`, `collectFlowOnView` and `setPreventDoubleClick`.

- **All of them exist** → use them as they are. Don't rewrite them.
- **Any of them is missing** → create the missing files first, copied from `base-kit.md` (only the package name changes), then write the feature.

Never fall back to raw `Fragment`, `ViewModel`, `ListAdapter` or `DialogFragment` because "there is no base class yet". Creating the base class is the fix.

- **`BaseViewModel` exists but has no `<State, Event>` generics** (legacy projects) → don't rewrite it, other screens depend on it. Inside the feature's ViewModel declare the same members the generic base would give, with the same names: `private val _uiState = MutableStateFlow(XxxUiState())` / `val uiState = _uiState.asStateFlow()`, `private fun setState(reduce: XxxUiState.() -> XxxUiState)`, and, if the screen has events, `private val _uiEvent = Channel<XxxUiEvent>(Channel.BUFFERED)` / `val uiEvent = _uiEvent.receiveAsFlow()` / `private suspend fun setEvent(event: XxxUiEvent)`.
- **Where UI-layer models go**: if the project already keeps them in `data/model/{feature}/XxxUiState` (legacy), put the new feature's `XxxUiModel` / `XxxUiState` / `XxxUiEvent` / `XxxContentState` there too and don't move existing files. Otherwise (new project, or no feature yet) use `feature/{feature}/model/`.
- **DI**: use what the project already uses. Hilt → `@HiltViewModel class XxxViewModel @Inject constructor(...)`, `@AndroidEntryPoint` on the Fragment, `XxxViewModel::class.java`. Koin → the modules below. Never add a second DI framework.

## Package layout

```
{root}/
├── app/            MyApplication (startKoin), MainActivity, CommonViewModel (app-wide state, optional)
├── base/           BaseFragment, BaseViewModel, BaseListAdapter, BaseDialogFragment,
│   └── navigator/  BaseBottomSheetDialogFragment, LoadingDialog, Navigator, NavigatorImpl
├── data/
│   ├── database/   AppDatabase, dao/, entity/, converter/
│   ├── datasource/{feature}/   XxxRemoteDataSource, XxxLocalDataSource (only when a repository uses API + DB)
│   ├── model/{feature}/   XxxDtoModel (API/DB models only)
│   ├── remote/     ApiInterface, HeaderInterceptor
│   └── repository/{feature}Repository/   XxxRepository + XxxRepositoryImpl
├── di/             AppModule (list), CoreModule, NetworkModule, DatabaseModule, DataSourceModule,
│                   RepositoryModule, UseCaseModule, ViewModelModule
├── domain/usecase/{feature}/   VerbNounUseCase
├── feature/{feature}/   XxxFragment, XxxFragmentEx, XxxViewModel, adapter/, dialog/, bottomSheet/
│   └── model/      XxxUiModel, XxxUiState, XxxUiEvent, XxxContentState, XxxItem (sealed rows)
└── util/           Result, ApiExtensions (UiState, handleApiCall), Utils, ViewExtensions,
                    BundleKey, Constant, ParcelableEx
```

## Feature recipe (write files in this order)

1. **Entity + DAO** (if local data): `XxxEntity` with `companion object { const val TABLE_NAME }` and `fun XxxEntity.toDtoModel()` in the same file.
2. **DtoModel + UiModel**: `XxxDtoModel` (API models carry `@SerializedName`) lives in `data/model/{feature}/`. `XxxUiModel` and `fun XxxDtoModel.toPresentation(): XxxUiModel` live in the **UiModel file** in `feature/{feature}/model/` (`data/` never imports `feature/`). Synthetic items the API doesn't send (an "All" tab, a "None" option) are built in the UiModel's `companion object { const val ALL_XXX_ID; fun createAllXxx() }`, never in the Fragment (see "Synthetic items" below).
3. **Repository**: an interface plus an `Impl`. Reads return `Flow<Result<T>>` built as `flow {}` / `.map {}` → `.catch { if (e is CancellationException) throw e; emit(Result.Error(e)) }` → `.flowOn(ioDispatcher)`.
   - Repository and DataSource constructors end with `private val ioDispatcher: CoroutineDispatcher = Dispatchers.IO`; never hardcode `Dispatchers.IO` in a body. Koin: register them with the lambda form `single<XxxRepository> { XxxRepositoryImpl(xxxLocalDataSource = get(), xxxRemoteDataSource = get()) }` (typed with the interface, or `XxxRepository` has no definition; `singleOf(::X)` would try to inject the dispatcher). Hilt: provide one `@IoDispatcher CoroutineDispatcher` in a module and inject it.
   - Uses **both** API and DB → `XxxRemoteDataSource` (wraps `ApiInterface`) + `XxxLocalDataSource` (wraps the DAO) in `data/datasource/{feature}/`; the repository never touches `ApiInterface`/DAO directly. When the **same** data comes from both, the DB is the single source of truth: the API writes into the DB and the UI only reads the DB. One source only → call `ApiInterface`/DAO directly, no DataSource.
4. **UseCase** (only when logic combines repositories or is reused): `class VerbNounUseCase(private val repo: XxxRepository) { operator fun invoke(...) }`. Stateless and main-safe, may call other use cases, registered with Koin `factory` / `factoryOf`.
5. **UiState**: `data class XxxUiState(val itemsUiState: UiState<List<XxxUiModel>> = UiState.None, val selectedXxxId: String = …)`. Store only **source data + user selections**. Everything the UI shows that can be computed from them (filtered list, visible layout, flags) is an extension function `fun XxxUiState.getXxx()` / `isXxx()` that combines the fields, never a stored field (see "UiState: source data + combined extensions" below).
6. **ContentState** (when the screen swaps whole layouts: loading / error / empty / content): `sealed class XxxContentState { data object Loading; data object Error; data object Empty; data object Success }`, produced by `fun XxxUiState.getContentState()`.
7. **UiEvent** (one-shot, optional): `sealed class XxxUiEvent { data class ShowX(..) : XxxUiEvent(); data object NavigateToY : XxxUiEvent() }`. Use `Nothing` as the Event type when the screen has no events. Rules in "UiEvent" below.
8. **ViewModel**: `class XxxViewModel(useCases…) : BaseViewModel<XxxUiState, XxxUiEvent>(XxxUiState())`. Use `setState { copy(...) }`, `setEvent(...)`, `handleApiCall(...)`, `launchIO {}`, and keep `Job?` fields for cancellable work, cancelled in `onCleared`. A load writes source data once; selecting a tab/filter only changes the selection field and never reloads.
   - No `Context` / `Activity` / `Resources` / `Application` in the constructor or state, and never `AndroidViewModel`: pass texts as `@StringRes Int` and let the Fragment call `getString()`; work that needs a `Context` belongs in the data layer.
   - `SavedStateHandle` (constructor parameter, Koin injects it) only for user input that must survive process death (search keyword, form draft). Screen ids still come from `arguments` → `viewModel.loadX(id)`.
9. **Adapter**: `BaseListAdapter<Item, Binding>(createDiffCallback(...))`, with `interface Listener` + `setListener()` inside the adapter, and display formatting (dates, counts) done in `bindView`.
10. **Dialog / BottomSheet**: `BaseDialogFragment<XBinding>(XBinding::inflate)`. Callbacks go through `companion fun newInstance(onConfirm: () -> Unit)` or a `Listener` + `setListener()`. Show it with `safeShowDialog(dialog)` / `safeShowBottomSheet(dialog)`.
11. **Fragment**: extends `BaseFragment<FragmentXBinding, XViewModel>(FragmentXBinding::inflate, XViewModel::class)` and implements `XAdapter.Listener`. It holds public `val adapter = XAdapter()` plus screen vars. `init()` only calls FragmentEx functions. `subscribeObserver()` holds every flow collection, and each collection is one line that delegates: `.map { it.getXxx() }.distinctUntilChanged().collectFlowOnView(viewLifecycleOwner) { updateXxx(it) }`, plus `viewModel.uiEvent.collectFlowOnView(viewLifecycleOwner) { handleUiEvent(it) }`.
12. **FragmentEx**: top-level `fun XFragment.initView()`, `fun XFragment.onBackEvent()`, `fun XFragment.xxxEvent()` (one per clickable area), `fun XFragment.backEvent()`, render functions `fun XFragment.updateXxxInfo(value)` / `updateXxxState(value)` (one per collected value), `fun XFragment.updateContentState(contentState)`, `fun XFragment.handleUiEvent(event)`, navigation helpers, `showXxxDialog()` helpers. Group functions by screen area in `// region`s and give each public function a one-line KDoc (see "Code organization").
13. **DI + nav + resources**: register in the DI modules, add `action_xFragment_to_yFragment` to the nav graph, add keys to `BundleKey` and texts to `strings.xml`.

A complete worked feature is in `feature-example.md`. Copy its shape. Why each layer rule exists, and where this style intentionally differs from Google's architecture guide, is in `architecture-layers.md`.

## UiState: source data + combined extensions

The ViewModel stores what it loaded and what the user picked. The screen reads **combined** values through extension functions on the UiState, so related values always change together and a selection change never refetches.

```kotlin
data class GamesUiState(
    val gamesUiState: UiState<List<GameUiModel>> = UiState.None,          // source: everything loaded
    val categoriesUiState: UiState<List<CategoryUiModel>> = UiState.None,
    val selectedCategoryId: String = CategoryUiModel.ALL_CATEGORIES_ID,   // selection
)

// Combines source + selection into the list the RecyclerView shows. Non-Success states pass through.
fun GamesUiState.getSelectedGamesUiState(): UiState<List<GameUiModel>> =
    when (gamesUiState) {
        is UiState.Success ->
            if (selectedCategoryId == CategoryUiModel.ALL_CATEGORIES_ID) {
                gamesUiState
            } else {
                UiState.Success(gamesUiState.data.filter { it.categoryId == selectedCategoryId })
            }

        else -> gamesUiState
    }

// Which layout is visible. Use `when` (not handleUiState) because it returns a value.
fun GamesUiState.getContentState(): GamesContentState =
    when (gamesUiState) {
        is UiState.None, is UiState.Loading -> GamesContentState.Loading
        is UiState.Error -> GamesContentState.Error
        is UiState.Success -> if (gamesUiState.data.isEmpty()) GamesContentState.Empty else GamesContentState.Success
    }

// ViewModel: selecting only changes the selection
fun selectCategory(categoryId: String) {
    setState { copy(selectedCategoryId = categoryId) }
}
```

- Don't store `filteredGames` next to `games`, and don't keep separate `isLoading` / `isEmpty` / `showError` booleans. Two fields that must agree will eventually disagree.
- Name derived extensions `getXxx()` (values) / `isXxx()` (flags). Keep them pure and in the UiState file.

### ContentState: one sealed class for mutually exclusive layouts

```kotlin
sealed class GamesContentState {
    data object Loading : GamesContentState()
    data object Error : GamesContentState()
    data object Empty : GamesContentState()
    data object Success : GamesContentState()
}

// FragmentEx: exactly one layout visible, one line each
fun GamesFragment.updateContentState(contentState: GamesContentState) {
    binding.includeLoading.root.isVisible = contentState is GamesContentState.Loading
    binding.includeError.root.isVisible = contentState is GamesContentState.Error
    binding.includeEmpty.root.isVisible = contentState is GamesContentState.Empty
    binding.groupContent.isVisible = contentState is GamesContentState.Success
}

// FragmentEx: data render functions only handle Success; visibility belongs to updateContentState
fun GamesFragment.updateSelectedGamesUiState(selectedGamesUiState: UiState<List<GameUiModel>>) {
    selectedGamesUiState.handleUiState(onSuccess = { games -> adapter.submitList(games) })
}
```

## Synthetic items come from the UiModel

Items the API doesn't send but the UI needs (an "All" tab, a "None" option, a default entry) are created by the UiModel and added to the list by the ViewModel. The Fragment renders the list as-is.

```kotlin
data class CategoryUiModel(
    val id: String,
    val name: String,
    @StringRes val nameRes: Int? = null, // localized name for synthetic items; wins over `name`
) {
    companion object {
        const val ALL_CATEGORIES_ID = "all_categories"

        fun createAllCategories(): CategoryUiModel =
            CategoryUiModel(id = ALL_CATEGORIES_ID, name = "", nameRes = R.string.all_games)
    }
}

// ViewModel, in onSuccess
val categoryTabs = listOf(CategoryUiModel.createAllCategories()) + categories
```

When rebuilding a `TabLayout` / `ChipGroup` from state: `clearOnTabSelectedListeners()` → `removeAllTabs()` → add each item, pre-selected from `uiState.value.selectedXxxId` → attach the listener **last**, so the pre-selection doesn't call back into the ViewModel.

## UiEvent: one-shot effects

A UiEvent is something that must happen **once** after the ViewModel decides it: a toast/snackbar, navigation after a save, opening a dialog, scrolling to top. Anything that must still be on screen after rotation is UiState, not an event.

```kotlin
// feature/games/model/GamesUiEvent.kt
sealed class GamesUiEvent {
    data object ShowLoadMoreError : GamesUiEvent()
    data class NavigateToDemo(val gameId: String) : GamesUiEvent()
    data class ShowUnlockDialog(val game: GameUiModel) : GamesUiEvent()
}

// ViewModel: setEvent is suspend, so call it inside a coroutine
fun launchDemo(game: GameUiModel) {
    launchIO {
        if (unlockRepository.isUnlocked(game.id)) {
            setEvent(GamesUiEvent.NavigateToDemo(game.id))
        } else {
            setEvent(GamesUiEvent.ShowUnlockDialog(game))
        }
    }
}

// Inside handleApiCall callbacks (plain lambdas) wrap it: onError = { launchIO { setEvent(GamesUiEvent.ShowLoadMoreError) } }

// Fragment.subscribeObserver
viewModel.uiEvent.collectFlowOnView(viewLifecycleOwner) { handleUiEvent(it) }

// FragmentEx: exhaustive `when`, no `else`, so a new event fails to compile until it is handled
fun GamesFragment.handleUiEvent(event: GamesUiEvent) {
    when (event) {
        is GamesUiEvent.ShowLoadMoreError -> displayToast(getString(R.string.cannot_load_more_games))
        is GamesUiEvent.NavigateToDemo -> navigateToDemo(event.gameId)
        is GamesUiEvent.ShowUnlockDialog -> showUnlockDialog(event.game)
    }
}
```

- Name events as what the UI does: `ShowXxx`, `NavigateToXxx`, `ScrollToTop`. `data object` without payload, `data class` with payload (ids or UiModels, never Views or Context).
- A click whose result the Fragment already knows (back, open a static screen) goes straight to FragmentEx (`xxxEvent()` → `navigator.navigateTo`). Round-trip through the ViewModel only when it decides (validation, async result, data lookup).
- The base `Channel(BUFFERED).receiveAsFlow()` delivers each event once, buffered while the view is stopped. Don't replace it with `SharedFlow`, `SingleLiveEvent`, or a `showToast: Boolean` in UiState that the Fragment resets.
- Google's guide models ViewModel events as UI state plus an `xxxShown()` callback. This style intentionally keeps the `Channel` + `XxxUiEvent`, even when someone quotes that guide; the reasons are in `architecture-layers.md`.
- No events on the screen → `BaseViewModel<XxxUiState, Nothing>` and no `uiEvent` collector.

## Quick reference: instead of → use

| Instead of | Use |
|---|---|
| `Fragment()`, `_binding!!`, `onViewCreated` logic | `BaseFragment` + `init()` / `subscribeObserver()` |
| `ViewModel()`, `MutableStateFlow` per field | `BaseViewModel<State, Event>` + one `XxxUiState` + `setState { copy() }` |
| `viewModelScope.launch`, `lifecycleScope.launch`, `launchIn` | `launchIO {}` / `launchMain {}` / `launchDefault {}` |
| Collecting `Result` by hand for a one-shot load | `handleApiCall(apiCall = {…}, onSuccess = {…}, onError = {…})` |
| Cancellable work (search, refresh) | `searchJob?.cancel(); searchJob = launchIO { useCase(k).collect { result -> when (result) { is Result.Success -> …; is Result.Error -> … } } }` |
| Re-collecting a Room Flow each time the view is recreated | Guard `loadX()`: return early if the state is already `Loading`/`Success` (reuse loaded data) |
| `repeatOnLifecycle` boilerplate | `.map { it.field }.distinctUntilChanged().collectFlowOnView(viewLifecycleOwner) {}` |
| `when (uiState)` on UiState | `uiState.handleUiState(onLoading = {}, onSuccess = {}, onError = {})` (use `when` only inside a `getXxx()` that returns a value) |
| `handleUiState` toggling 3–4 layouts in every branch | `XxxContentState` sealed class + `getContentState()` + one `updateContentState()` |
| Storing a filtered list / `isEmpty` flag next to the source list | Source + selection in UiState, combined by `fun XxxUiState.getSelectedXxxUiState()` |
| Selecting a tab/filter reloads data | `setState { copy(selectedXxxId = id) }`; the combined extension recomputes |
| Fragment adds an "All" tab / default item itself | `XxxUiModel.createAllXxx()` in the companion, prepended by the ViewModel |
| Rendering logic inline in `subscribeObserver` | `{ updateXxx(it) }` / `{ handleUiEvent(it) }` delegating to FragmentEx |
| One render function taking the whole `XxxUiState` or a bundle of several views | One collector + one `updateXxx(slice)` per UI component, each with `distinctUntilChanged()` |
| `SharedFlow`, `SingleLiveEvent`, `showToast: Boolean` in UiState | `XxxUiEvent` sealed class + `setEvent()` + `handleUiEvent()` |
| `ListAdapter` + `DiffUtil` object + ViewHolder class | `BaseListAdapter` + `createDiffCallback` + `bindView` |
| `AlertDialog` / `MaterialAlertDialogBuilder` / Fragment Result API | Custom-layout `BaseDialogFragment` + `newInstance(callback)` |
| `setOnClickListener` | `setPreventDoubleClick {}` (primary CTA: `setPreventDoubleClickScaleView {}`) |
| `findNavController().navigate/navigateUp` | `navigator.navigateTo(R.id.action_…, bundleOf(BundleKey.KEY_X to v))` / `navigator.navigateUp()` |
| `requireActivity().onBackPressedDispatcher…` | `onSystemBack { backEvent() }`. On the start destination (Home), `backEvent()` shows an exit dialog or finishes the activity, never `navigateUp()` |
| Constructor params on Fragment/Dialog/Adapter | `arguments` Bundle (`BundleKey`), `newInstance()`, `setListener()` |
| Passing an object between screens | `@Parcelize data class XxxUiModel(...) : Parcelable`, then `bundleOf(BundleKey.KEY_X to model)` and `arguments?.parcelable<XxxUiModel>(BundleKey.KEY_X)` |
| Dialog lambda that must survive rotation | `interface Listener`, resolved as `(parentFragment as? Listener) ?: listener`, with data passed in `arguments` |
| Koin `parametersOf(id)` into the VM | Read `arguments` in `initView()`, then call `viewModel.loadX(id)` |
| `.flowOn(Dispatchers.IO)` / `withContext(Dispatchers.IO)` in a repository or DataSource | Constructor `ioDispatcher: CoroutineDispatcher = Dispatchers.IO` + `.flowOn(ioDispatcher)` |
| `Context` / `getString()` / `AndroidViewModel` in a ViewModel | `@StringRes Int` in UiState / UiEvent, resolved by the Fragment |
| A repository calling both `ApiInterface` and a DAO | `XxxRemoteDataSource` + `XxxLocalDataSource` injected into the repository |
| Mocking a repository in a ViewModel test | `FakeXxxRepository` holding data in memory |
| `Log.d` | `Timber.tag(TAG).d(...)`, with `companion object { private const val TAG = "Xxx" }` |
| Magic strings / numbers | `BundleKey`, `Constant`, `companion object` constants |
| Hardcoded text / color / dp | `@string/`, `@color/`, `@dimen/_16dp` / `@dimen/_16sp`. If the project has no auto-dimens plugin (htkien.autodimens / sdp), declare these `_Xdp` names in `dimens.xml` |

## Naming & KDoc

The full rules (verb meanings, Dialog/UI/ViewModel name patterns, KDoc contract, rename/migration checks, review output format) are in `naming-kdoc.md`. **Read it before naming, renaming or reviewing names/KDoc.** The must-follow core:

- A name states intent, a KDoc states the contract. The call site must reveal the main behavior without opening the implementation. English names, no vague words alone (`data`, `temp`, `process`, `handle`, `Manager`, `Helper`, `Utils`), no abbreviations (`ldUsr()`).
- Booleans read as questions: `isXxx`, `hasXxx`, `canXxx`. Collections are plural. Constants `UPPER_SNAKE_CASE`.
- Verbs mean something: `find` (may be null/empty), `get` (cheap value), `fetch` (external source), `refresh` (update existing data), `observe`, `save`, `delete`, `validate`. A `getXxx()` that hits the network is a lie.
- ViewModel actions are verb + object (+ condition): `loadBookmarks()`, `refreshSuggestedBookmarks()`, `submitPasswordResetRequest(email)`, never `load()` / `getData()` / `submit()`.
- KDoc on every added/changed public function and class (FragmentEx: one line naming the UI element or flow; ViewModel: what it changes, guards and side effects). Prose in **Vietnamese** by default, identifiers in English. Document only verified behavior; side effects (network, DB write, analytics, logging) are mandatory. No `@return` for `Unit`; overrides don't repeat the contract.

Base-kit names:

- Files and classes: `XxxFragment`, `XxxFragmentEx.kt`, `XxxViewModel`, `XxxUiState`, `XxxUiEvent`, `XxxContentState`, `XxxDtoModel`, `XxxUiModel`, `XxxEntity`, `XxxDao`, `XxxRepository`/`XxxRepositoryImpl`, `GetAllXxxUseCase`/`DeleteXxxUseCase`/`SaveXxxUseCase`.
- Mappers: `toDtoModel()` (entity → dto, kept in the entity file; ui → dto, kept in the UiModel file), `toEntity()` (dto → entity, kept in the entity file), `toPresentation()` (dto → ui, kept in the UiModel file).
- View ids: `tvTitle`, `ivBack`, `btnRetry`, `rvItems`, `layoutEmpty`, `layoutAdsBottom`, `includeEmpty`, `progressBarLoading`.
- Layouts: `fragment_x`, `dialog_x`, `layout_item_x`, `layout_bottom_sheet_x`.
- UiState fields that hold async state end in `UiState` (`historiesUiState`). Selections are `selectedXxxId`.
- UiState extensions: `getXxx()` / `isXxx()`. Event dispatcher: `handleUiEvent()`. Synthetic item factories: `createAllXxx()` with `const val ALL_XXX_ID`.
- Fragment with several lists: one adapter per list, named after it (`controllerAdapter`, `genreTabAdapter`); a single list keeps `adapter`.
- FragmentEx: input wiring `<area><Action>Event()` (`menuResetEvent()`, `retryEvent()`, also for SeekBar/Switch/EditText listeners: `audioVolumeEvent()`); render content the user reads (text, list, progress value) `update<Subject>Info(value)` (`updateBookmarksInfo`, `updateCountdownInfo`, `updateVolumeInfo`); render visibility/enabled/checked/mode `update<Subject>State(value)` / `update<Subject>UiState(value)` (`updateContentState`, `updateMenuPanelState`, `updateSelectedGamesUiState`); one-time assignment in `initView` `set<Subject>Info()`; private helpers split from a render function `bind<Subject>Content()`; dialogs `show<Purpose>Dialog()` / `show<Purpose>BottomSheet()`.

## Code organization: regions & function splitting

Code should read top-down like a table of contents: a public function lists its steps, each step is a named function, and related functions sit together under a region named after the screen area they serve.

### Regions

```kotlin
fun PlayGameDemoFragment.initView() { … }
fun PlayGameDemoFragment.onBackEvent() { … }

// region Menu In-Game

/** Nút ≡ mở panel Menu. */
fun PlayGameDemoFragment.menuEvent() { … }

/** Nút Reset trong Menu. */
fun PlayGameDemoFragment.menuResetEvent() { … }

/** Hiện/ẩn panel Menu (Reset / Exit). */
fun PlayGameDemoFragment.updateMenuPanelState(isMenuPanelVisible: Boolean) { … }

// endregion

// region Play Time Gate (overlay hết giờ chơi: xem ad hoặc mua Premium)
…
// endregion

fun PlayGameDemoFragment.updateContentState(contentState: PlayGameDemoContentState) { … }
fun PlayGameDemoFragment.handleUiEvent(event: PlayGameDemoUiEvent) { … }
private fun PlayGameDemoFragment.navigateToDownloadTutorial(game: GameUIModel) { … }
```

- Use `// region <Screen area or flow>` … `// endregion` (Android Studio folds them). Name the region after the area on the layout or the user flow (`Menu In-Game`, `Play Time Gate`, `Search`), optionally with a short explanation in parentheses.
- One region = everything for that area: its click events, its render functions, and the private helpers only it uses.
- FragmentEx order: `initView()` / `onBackEvent()` / `backEvent()` → one region per screen area → `updateContentState()` / `handleUiEvent()` → shared navigation and private helpers at the bottom.
- ViewModel, Manager, long adapter: regions by user flow (`Load`, `Selection`, `Play Time Gate`), public actions first, then their private helpers.
- Add regions when a file has 2+ screen areas/flows or more than ~8 functions; a region holds at least 2 functions. Don't nest regions.
- **Never put a region inside a function body.** A function that needs sections is a function that needs splitting (below).
- No banner comments (`// ======`, `// ------`, `// LOG 1: …`) and no temporary debug tags (`Timber.tag("check_xxx")`). Log with `Timber.tag(TAG)` and delete debug traces before committing.

### Splitting functions

```kotlin
// Before: one function, sections marked by comments, branches inline
private fun GameInformationFragment.updateActionButtonsState(state: ActionButtonsUiState) {
    // region Play Demo
    binding.layoutPlayDemo.isVisible = state.playDemoButton.isVisible
    binding.viewPlayDemo.isEnabled = state.playDemoButton.isEnabled
    binding.viewPlayDemo.alpha = state.playDemoButton.alpha
    // endregion
    // region Download
    binding.btnDownload.isVisible = state.downloadButton.isVisible
    binding.tvDownload.setText(state.getDownloadLabelRes())
    // endregion
}

// After: one collector per UI component, each with distinctUntilChanged()
// Fragment.subscribeObserver
viewModel.uiState
    .map { it.getPlayDemoButtonUiState() }
    .distinctUntilChanged()
    .collectFlowOnView(viewLifecycleOwner) { updatePlayDemoButtonState(it) }

viewModel.uiState
    .map { it.getDownloadLabelRes() }
    .distinctUntilChanged()
    .collectFlowOnView(viewLifecycleOwner) { updateDownloadLabelInfo(it) }

// FragmentEx: one small render function per UI component
/** Ô Play Demo (trái): hiện/ẩn, bật/tắt, mờ khi chưa sẵn sàng, màu nền từ remote config. */
fun GameInformationFragment.updatePlayDemoButtonState(button: ActionButtonUiState) {
    binding.viewPlayDemo.isVisible = button.isVisible
    binding.viewPlayDemo.isEnabled = button.isEnabled
    binding.viewPlayDemo.alpha = button.alpha
    button.backgroundColor?.let { binding.viewPlayDemo.backgroundTintList = ColorStateList.valueOf(it) }
}

/** Nhãn nút Download (Download / Update / Resume). */
fun GameInformationFragment.updateDownloadLabelInfo(@StringRes labelRes: Int) {
    binding.tvDownload.setText(labelRes)
}
```

### Render per UI component

Each UI component (a Button, a TextView, a RecyclerView, an included layout) is rendered by **its own collector** and **its own render function**. A render runs only when its component's slice changes, and no component is redrawn because an unrelated field changed.

- One collector per component: `viewModel.uiState.map { it.getXxx() }.distinctUntilChanged().collectFlowOnView(viewLifecycleOwner) { updateXxx(it) }`. `distinctUntilChanged()` is mandatory.
- The slice holds **everything that one component needs**: visibility, enabled, alpha, color and text of the same view go together in one `data class XxxButtonUiState` (or a single `Boolean` / `@StringRes Int` / `String` when that is all it needs). Don't split one view into one collector per property.
- A render function takes only that slice, never the whole `XxxUiState` or an object bundling several components (`ActionButtonsUiState` for the whole row).
- When the slice combines several UiState fields, build it with a UiState extension `getXxx()` / `isXxx()` in the UiState file, so `distinctUntilChanged()` compares a stable value.
- Exception: views that must change together atomically (the mutually exclusive layouts of `ContentState`) share one collector and one `updateContentState()`.

```kotlin
// A branch body becomes a named function; a compound condition becomes canXxx()/isXxx()
private fun PlayGameDemoFragment.updatePlayTimeGateContentInfo() {
    val canShowAds = canShowPlayTimeGateAds()
    binding.includePlayTimeGate.btnPlayFreeWithAds.isVisible = canShowAds
    if (canShowAds) bindPlayTimeGateAdsContent(AppRemoteConfig.gameDemoPlayTimeMinutes) else bindPlayTimeGateNoAdsContent()
}

fun PlayGameDemoFragment.canShowPlayTimeGateAds(): Boolean =
    getDisplayConfig(DEMO_PLAY_TIME_REWARD_CONFIG)?.isOn == true || getDisplayConfig(DEMO_PLAY_TIME_INTER_CONFIG)?.isOn == true
```

- **One level of abstraction per function.** A public function reads as a list of steps; details live in private functions named after their result (`bindPlayTimeGateAdsContent`, not `doPart2`).
- **Split when** the function is longer than ~30 lines, nests deeper than 2 levels, needs a comment to separate sections, or does two things you'd join with `And`. A ViewModel `importFolder()` of 200 lines becomes `importFolder()` → `findGameFiles()` → `importGameFile()` → `publishImportResult()`.
- **Branches:** an `if`/`when` branch longer than ~3 lines, or doing a different job, becomes its own function. A compound condition (`&&` / `||`, null checks on config) becomes `canXxx()` / `isXxx()` / `hasXxx()`.
- **Guard clauses** with early `return` instead of wrapping the body in `if`.
- Helpers are `private` and placed right after their caller inside the same region; only functions the Fragment/other classes call stay public.
- Don't split a 2–3 line function just to have more functions, and don't extract a helper that hides a single obvious line. Splitting is for reading, not for counting.

## Jetpack Compose & Compose Multiplatform (CMP)

When the project uses Jetpack Compose or **Compose Multiplatform (`commonMain` / `androidMain` / `iosMain`)** instead of XML Views:

- **Still mandatory:** layer split (`feature` → `domain` → `data`), `BaseViewModel<State, Event>` (or equivalent MVI base in `commonMain`) with one `XxxUiState` holding source data + selections + pure `getXxx()`/`isXxx()` extensions, `XxxContentState`, `Channel(BUFFERED)` + `XxxUiEvent`, `Repository` returning `Flow<Result<T>>` with constructor-injected `ioDispatcher`, stateless `UseCase` (`factory`), **Naming & KDoc**, **`// region` organization & function splitting**, and **unit tests with `FakeXxxRepository`**.
- **Skip XML/Android-View specifics:** do not create `BaseFragment`, `FragmentEx`, `BaseListAdapter`, XML `BaseDialogFragment`, or XML nav graphs. Keep `commonMain` free of `android.*` imports (use Compose Multiplatform `StringResource` / `Res.string.*` instead of `@StringRes Int`). Screen Composables stay stateless via state hoisting (`state` + action lambdas), collecting flows lifecycle-safely with `collectAsStateWithLifecycle()`.

## Testing

Tests are not required on every task; when you write them (JUnit4 + `kotlinx-coroutines-test`, example in `feature-example.md`):

- Fakes over mocks: `FakeXxxRepository` implements the repository interface with in-memory data (`MutableStateFlow`).
- ViewModel tests: `Dispatchers.setMain(UnconfinedTestDispatcher())` in `@Before`, `resetMain()` in `@After`. `launchIO` runs on the real `Dispatchers.IO`, so wait with `viewModel.uiState.first { … }` / `viewModel.uiEvent.first()` instead of reading `.value` right after the call.
- Repository / DataSource tests pass a test dispatcher as `ioDispatcher`; never patch `Dispatchers.IO`.

## Kotlin formatting

- Trailing commas. Named arguments whenever a call has 2 or more params. Expression bodies for one-liners.
- `when` lists the remaining cases as `else -> { // Do nothing }`, except over your own sealed classes (`XxxUiEvent`, `XxxContentState`): list every case with no `else`. Use `runCatching {}` around risky parsing or binding.
- Functions that change state are verbs: `loadHistory()`, `deleteHistoryItem()`, `updateSearchKeyword()`, `clearSearch()`.
- Commits use Conventional Commits: `feat(scope): …`, `fix(scope): …`, `chore(scope): …`.

## Red flags: stop and fix

- You typed `: Fragment()`, `: ViewModel()`, `: ListAdapter<`, `: DialogFragment()` or `viewModelScope.launch`
- "No base classes exist, so I'll use plain AndroidX": bootstrap from `base-kit.md` instead
- "The Fragment Result API / AlertDialog is more robust": use the dialog pattern here anyway
- Click handlers or navigation written inside `init()` instead of FragmentEx
- `.catch { emit(Result.Error(it)) }` without rethrowing `CancellationException`
- `AndroidViewModel`, or a `Context` / `Resources` / `Application` reaching a ViewModel
- `flowOn(Dispatchers.IO)` hardcoded in a repository/DataSource instead of the injected `ioDispatcher`
- In a new project, a `XxxUiState` / `XxxUiEvent` / `XxxUiModel` file created under `data/` instead of `feature/{feature}/model/`
- Several `MutableStateFlow`s in a ViewModel instead of one UiState
- Formatting dates or counts in the UiModel or ViewModel instead of the adapter
- A UiState field that can be computed from other fields (`filteredItems`, `isEmpty`, `showError`)
- A Fragment that builds list items or tabs the data didn't contain
- A toast, navigation or dialog driven by a UiState flag instead of a `XxxUiEvent`
- `when (event)` with an `else` branch
- A function longer than ~30 lines, nested more than 2 levels, or split into sections by comments / `// region` / `// =====` banners
- A FragmentEx with several screen areas and no regions, or a public function with no KDoc
- A collector without `distinctUntilChanged()`, or a render function that takes `XxxUiState` / several UI components at once
- Vague names: `load()`, `getData()`, `process()`, `showDialog()`, `updateInfo()`, or a `getXxx()` that calls the network
