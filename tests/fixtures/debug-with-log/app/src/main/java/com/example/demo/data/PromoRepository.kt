package com.example.demo.data

class PromoRepository(
    private val remoteConfigDataSource: RemoteConfigDataSource,
) {
    private var cachedHomePromoAllowed: Boolean? = null

    fun shouldShowHomePromo(forceReload: Boolean = false): Boolean {
        cachedHomePromoAllowed?.let { return it }
        val allowed = remoteConfigDataSource.isFeatureEnabled("promo_home")
        cachedHomePromoAllowed = allowed
        return allowed
    }
}
