package com.example.demo.home

import com.example.demo.data.AdsRepository
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update

data class HomeUiState(
    val isNativeAdVisible: Boolean = true,
    val reloadCount: Int = 0,
)

class HomeViewModel(
    private val adsRepository: AdsRepository,
) {
    private val _uiState = MutableStateFlow(HomeUiState())
    val uiState: StateFlow<HomeUiState> = _uiState.asStateFlow()

    private var hasNavigatedAway: Boolean = false

    fun onLeaveHome() {
        hasNavigatedAway = true
    }

    fun refreshNativeAdOnResume() {
        if (!hasNavigatedAway) {
            adsRepository.shouldShowHomeNativeAd(forceReload = false)
            return
        }
        val canShow = adsRepository.shouldShowHomeNativeAd(forceReload = true)
        _uiState.update { state ->
            state.copy(
                isNativeAdVisible = canShow,
                reloadCount = state.reloadCount + 1,
            )
        }
    }
}
