package com.example.demo.home

import com.example.demo.data.PromoRepository
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update

data class HomeUiState(
    val isPromoVisible: Boolean = true,
    val reloadCount: Int = 0,
)

class HomeViewModel(
    private val promoRepository: PromoRepository,
) {
    private val _uiState = MutableStateFlow(HomeUiState())
    val uiState: StateFlow<HomeUiState> = _uiState.asStateFlow()

    private var hasNavigatedAway: Boolean = false

    fun onLeaveHome() {
        hasNavigatedAway = true
    }

    fun refreshPromoOnResume() {
        if (!hasNavigatedAway) {
            promoRepository.shouldShowHomePromo(forceReload = false)
            return
        }
        val canShow = promoRepository.shouldShowHomePromo(forceReload = true)
        _uiState.update { state ->
            state.copy(
                isPromoVisible = canShow,
                reloadCount = state.reloadCount + 1,
            )
        }
    }
}
