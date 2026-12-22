# Naming & KDoc (full reference)

A name states intent; KDoc states the contract. Reading the name at the call site must tell the main behavior without opening the implementation.

## Scope and workflow

Applies to new Kotlin code and to code you are asked to review or refactor. Java follows the same semantic rules but uses Javadoc. Project conventions and names required by a framework win.

1. Read the implementation, its callers and related docs. Pin down the responsibility, inputs, result, errors and side effects.
2. Pick the name from the tables below; keep business terms consistent across the codebase.
3. Write KDoc following the contract below. Describe only what you verified.
4. When editing: update references, imports, file names, tests and KDoc links in scope; run the related build/tests. When only reviewing: propose, don't edit.

## Naming rules

| Element | Rule | Example |
|---|---|---|
| Class / interface / object | `UpperCamelCase`, noun + concrete responsibility | `InvoiceCalculator`, `UserRepository` |
| Function | `lowerCamelCase`, verb + object; add a meaningful condition | `filterTimestampsAtOrAfter` |
| Boolean | Affirmative question / state | `isLoading`, `hasPermission`, `canExtendPlayTime` |
| Parameter / property | Business meaning; plural for collections | `orders`, `retryCount`, `timeoutMillis` |
| Compile-time constant | `UPPER_SNAKE_CASE` | `MAX_RETRY_COUNT` |
| File with one main class | Matches the class name | `InvoiceCalculator.kt` |

Names are English, read naturally and are distinct enough; there is no hard length limit. Don't use `data`, `temp`, `process`, `handle`, `Manager`, `Helper`, `Utils` on their own; add the object or responsibility (`handleUiEvent` is fine, `handle()` is not). Use the suffixes `Repository`, `Factory`, `Validator`, `UseCase` only when the class really plays that role; never create an abstraction just to justify a name.

Data and test names: a DataSource is *type of data* + *source kind* + `DataSource`: `XxxRemoteDataSource` (wraps `ApiInterface`), `XxxLocalDataSource` (wraps the DAO or preferences). Never name the technology (`UserSharedPreferencesDataSource`, `BookmarkRoomDataSource`): the storage can change, the name shouldn't. Repository implementations keep `XxxRepositoryImpl`. Test doubles take the `Fake` prefix: `FakeXxxRepository` (`FakeBookmarkRepository`).

Verb conventions **of this skill** (not guarantees of Kotlin):

- `find...`: a search that may find nothing; document the `null` / empty result.
- `get...`: return a value; check its source, cost and failure modes before using it. UiState extensions `getXxx()` are pure and cheap.
- `fetch...`: read from an external source (network, file); `refresh...`: update data that already exists.
- `observe...`: watch for changes; `save...` / `delete...`: write / remove.
- `validate...`: check validity; KDoc states whether it returns a Boolean, a list of errors, or throws.

Distinguish copy from mutation (`sortedOrders` / `sortOrdersInPlace`) and state the side effect in KDoc. Properties represent values/state; network calls and writes are functions. Extensions use their receiver and don't repeat the type name (`GamesUiState.getContentState()`, not `getGamesUiStateContentState()`). A `@Composable` returning `Unit` uses `UpperCamelCase` (`ProfileScreen`); a constructor-like factory may share the type's name (`UserRepository()`). Keep `override` names as they are; keep familiar acronyms (`userId`, `HttpClient`, `IOStream`).

## Function names for Dialog, UI and ViewModel

These apply to ordinary functions; framework-required names and `@Composable` conventions still win.

| Purpose | Pattern | Example |
|---|---|---|
| Show a Dialog | `show<ContentOrPurpose>Dialog` | `showDeleteAccountConfirmationDialog()` |
| Show a BottomSheet | `show<ContentOrPurpose>BottomSheet` | `showPaymentMethodBottomSheet()` |
| Assign displayed info once (in `initView`) | `set<Subject>Info` | `setUserProfileInfo(profile)` |
| Render displayed data from state (FragmentEx) | `update<Subject>Info` | `updateOrderSummaryInfo(order)`, `updateCountdownInfo(secondsLeft)` |
| Render visibility / enabled / UI state | `update<Subject>State`, `update<Subject>UiState` | `updateMenuPanelState(isVisible)`, `updateContentState(contentState)`, `updateSelectedGamesUiState(uiState)` |
| Private binding helper split out of a render function | `bind<Subject>Content` | `bindPlayTimeGateExtendContent(limitMinutes)` |
| Click handler wiring (FragmentEx) | `<area><Action>Event()` | `menuResetEvent()`, `playTimeGateExtendEvent()`, `backEvent()` |
| ViewModel action | verb + object + purpose/condition when needed | `refreshOrdersByCustomerId(customerId)`, `submitPasswordResetRequest(email)` |

- Functions that **show** a Dialog/BottomSheet start with `show` and end with the UI type. The middle names the content or purpose; avoid `showDialog()` when it is unclear which dialog. A function that only creates an instance names the creation (`newInstance`, `createXxxDialog`), never `show`.
- `set` assigns a value; `update` re-renders from new data/state. `Info` is for displayed information; `State` is for visibility/enabled/mode, never `Info`. Keep `Info`/`State` capitalized at the end to stay `lowerCamelCase`.
- ViewModel function names must explain their purpose at the call site. Avoid short or vague names like `load()`, `getData()`, `submit()`, `process()`, `updateInfo()`; use `loadUserProfile()`, `submitPasswordResetRequest(email)`, `updateUserProfileInfo(profile)` according to the real behavior. Don't abbreviate (`ldUsr()`, `updOrd()`) and don't add words just to make the name longer. Name the source or condition when it distinguishes behavior: `loadOrdersFromLocalStorage()`.

## Clean code in scope

Each function has one main purpose; each class one coherent responsibility. If a name has to join independent actions with `And`, consider splitting by real responsibility. Prefer a clear flow, guard clauses and little nesting; see "Code organization" in `SKILL.md` for when to extract functions and how to group them in regions. Don't create a class/interface for a hypothetical need, and don't change behavior in a rename.

## KDoc contract

Write `/** ... */` right before the declaration. The first line summarizes the meaning; following paragraphs explain what the caller must know, never retell the code line by line.

- Added or changed public/protected API needs KDoc; an `override` that inherits the contract doesn't repeat it. Private/internal code needs KDoc when it carries a non-obvious rule or side effect.
- FragmentEx: every public function gets at least a one-line KDoc naming the UI element or flow it handles (`/** Nút Reset trong Menu. */`).
- Class: responsibility and invariants; `@property` explains constructor properties, `@constructor` when construction needs explaining.
- Function: explain non-obvious parameters with `[parameter]` or `@param`; state unit, valid range and default when verified.
- Result: meaning, `null`/empty, ordering, copy vs mutation. Use `@return` when it clarifies the contract; never for `Unit`.
- `@throws ExceptionType`: the real condition that throws.
- Side effects are mandatory when present: network, storage writes, mutation, logging, analytics. State thread/coroutine, cancellation, ownership/lifecycle when the contract defines them; `suspend` does not by itself guarantee background execution.
- Link with `[Type]`, `[function]`; `@sample` only points to a sample that exists. Prose follows the project language, **default Vietnamese**; identifiers stay English.

If the unit/ordering/thread is unknown: read the source to verify, or say it is unverified in the report. Never invent milliseconds, thread safety or idempotency. Under a tight deadline, shorten the wording but still state the real side effects.

## Kotlin example

Replace `DataManager.getData(x, t)` with the following **in new code or in an API that allows migration**:

```kotlin
/** Chọn các mốc thời gian đạt ngưỡng, không sửa danh sách đầu vào. */
class TimestampFilter {
    /**
     * Chọn các mốc thời gian lớn hơn hoặc bằng [threshold].
     * Ghi số phần tử đầu vào ra standard output mỗi lần gọi hợp lệ.
     *
     * @param timestamps Các mốc thời gian cùng đơn vị với [threshold].
     * @param threshold Ngưỡng không âm, bao gồm giá trị bằng ngưỡng.
     * @return Danh sách mới giữ thứ tự và phần tử trùng; rỗng nếu không có kết quả.
     * @throws IllegalArgumentException Nếu [threshold] âm.
     */
    fun filterTimestampsAtOrAfter(
        timestamps: List<Long>,
        threshold: Long,
    ): List<Long> {
        require(threshold >= 0) { "threshold must be non-negative" }
        println("Filtering ${timestamps.size} timestamps")
        return timestamps.filter { timestamp -> timestamp >= threshold }
    }
}
```

## Common mistakes and final check

| Mistake | Fix |
|---|---|
| KDoc only paraphrases the name | Add the contract, edge cases and side effects |
| `getUser` calls HTTP and caches the result | Propose `refreshUser`; describe the network call and persistence |
| Public API with external users | Keep the current API, propose the target name + migration; when allowed, add the new API and deprecate the old one with a wrapper that keeps signature and behavior |
| Renaming a parameter "can't break anything" | Check named arguments, Kotlin/Java callers and compatibility |
| Comment contradicts code | Trust the verified behavior; fix every related doc |

Check: does the name match the behavior? Does KDoc state the real errors, nullability and side effects? Did you invent any contract? Were references and the build verified? For an SDK, also check binary/source compatibility, serialization and reflection before renaming.

**Output:** code + KDoc when asked to implement; a table `old name → proposed name → reason` when reviewing. Report the changes, the verification you ran and remaining limits briefly; never claim the build passes without running it.

## References

- [Kotlin coding conventions](https://kotlinlang.org/docs/coding-conventions.html)
- [KDoc syntax and tags](https://kotlinlang.org/docs/kotlin-doc.html)
