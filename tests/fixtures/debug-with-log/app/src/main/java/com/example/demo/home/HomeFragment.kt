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
        viewModel.refreshPromoOnResume()
        renderPromo(viewModel.uiState.value.isPromoVisible)
    }

    private fun renderPromo(visible: Boolean) {
        // Render promo container visibility = visible
    }
}
