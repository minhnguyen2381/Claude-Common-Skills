package com.example.demo.data

class AdsRepository(
    private val remoteConfigDataSource: RemoteConfigDataSource,
) {
    private var cachedHomeNativeAllowed: Boolean? = null

    fun shouldShowHomeNativeAd(forceReload: Boolean = false): Boolean {
        cachedHomeNativeAllowed?.let { return it }
        val allowed = remoteConfigDataSource.isAdEnabled("native_home")
        cachedHomeNativeAllowed = allowed
        return allowed
    }
}
