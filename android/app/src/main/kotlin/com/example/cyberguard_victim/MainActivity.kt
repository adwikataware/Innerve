package com.example.cyberguard_victim

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.accessibilityservice.AccessibilityServiceInfo
import android.view.accessibility.AccessibilityManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.cyberguard.victim/accessibility"
    private var methodChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        
        methodChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "isAccessibilityEnabled" -> {
                    result.success(isAccessibilityServiceEnabled())
                }
                "openAccessibilitySettings" -> {
                    openAccessibilitySettings()
                    result.success(true)
                }
                "isOverlayPermissionGranted" -> {
                    result.success(Settings.canDrawOverlays(this))
                }
                "requestOverlayPermission" -> {
                    requestOverlayPermission()
                    result.success(true)
                }
                "getLatestIncident" -> {
                    result.success(getLatestIncident())
                }
                "clearLatestIncident" -> {
                    clearLatestIncident()
                    result.success(true)
                }
                else -> {
                    result.notImplemented()
                }
            }
        }
        
        // Check for new incidents periodically
        checkForNewIncidents()
    }
    
    private fun isAccessibilityServiceEnabled(): Boolean {
        val accessibilityManager = getSystemService(Context.ACCESSIBILITY_SERVICE) as AccessibilityManager
        val enabledServices = accessibilityManager.getEnabledAccessibilityServiceList(
            AccessibilityServiceInfo.FEEDBACK_ALL_MASK
        )
        
        for (service in enabledServices) {
            if (service.resolveInfo.serviceInfo.packageName == packageName) {
                return true
            }
        }
        return false
    }
    
    private fun openAccessibilitySettings() {
        val intent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        startActivity(intent)
    }
    
    private fun requestOverlayPermission() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            if (!Settings.canDrawOverlays(this)) {
                val intent = Intent(
                    Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                    Uri.parse("package:$packageName")
                )
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(intent)
            }
        }
    }
    
    private fun getLatestIncident(): Map<String, Any?>? {
        val prefs = getSharedPreferences("cyberguard_incidents", Context.MODE_PRIVATE)
        
        if (!prefs.getBoolean("has_new_incident", false)) {
            return null
        }
        
        return mapOf(
            "sender" to prefs.getString("latest_sender", ""),
            "message" to prefs.getString("latest_message", ""),
            "platform" to prefs.getString("latest_platform", ""),
            "severity" to prefs.getString("latest_severity", ""),
            "screenshotPath" to prefs.getString("latest_screenshot", ""),
            "timestamp" to prefs.getLong("latest_timestamp", 0)
        )
    }
    
    private fun clearLatestIncident() {
        val prefs = getSharedPreferences("cyberguard_incidents", Context.MODE_PRIVATE)
        prefs.edit().putBoolean("has_new_incident", false).apply()
    }
    
    private fun checkForNewIncidents() {
        // This runs when app resumes to check if there are new incidents
        val prefs = getSharedPreferences("cyberguard_incidents", Context.MODE_PRIVATE)
        
        if (prefs.getBoolean("has_new_incident", false)) {
            val incident = getLatestIncident()
            if (incident != null) {
                methodChannel?.invokeMethod("onIncidentDetected", incident)
                clearLatestIncident()
            }
        }
    }
    
    override fun onResume() {
        super.onResume()
        checkForNewIncidents()
    }
}