package com.example.demo.home

import android.view.View

class HomeFragment(
    private val viewModel: HomeViewModel,
) {
    var isAdded: Boolean = true
    var view: View? = null
    private var isReturningFromSettings: Boolean = false

    fun openSettings() {
        isReturningFromSettings = true
        viewModel.onLeaveHome()
    }

    fun onResume() {
        if (!isAdded || view == null) return
        if (isReturningFromSettings) {
            isReturningFromSettings = false
        }
        viewModel.refreshNativeAdOnResume()
        renderNativeAd(viewModel.uiState.value.isNativeAdVisible)
    }

    private fun renderNativeAd(visible: Boolean) {
        // Render native ad container visibility = visible
    }
}
