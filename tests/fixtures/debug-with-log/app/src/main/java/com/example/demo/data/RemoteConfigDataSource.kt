package com.example.demo.data

class RemoteConfigDataSource {
    private var fetchCompleted: Boolean = false
    private val rawFlags = mutableMapOf<String, Boolean>()

    fun onRemoteLoaded(flags: Map<String, Boolean>) {
        rawFlags.clear()
        rawFlags.putAll(flags)
        fetchCompleted = true
    }

    fun isFeatureEnabled(configKey: String): Boolean {
        if (!fetchCompleted) return false
        return rawFlags[configKey] ?: true
    }
}
