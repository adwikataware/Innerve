package com.example.cyberguard_victim

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.AccessibilityServiceInfo
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.PixelFormat
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import java.io.File
import java.io.FileOutputStream
import java.text.SimpleDateFormat
import java.util.*

class CyberGuardAccessibilityService : AccessibilityService() {
    
    companion object {
        private const val TAG = "CyberGuardService"
        var instance: CyberGuardAccessibilityService? = null
        
        // Harmful keywords
        private val HIGH_KEYWORDS = listOf(
            "die", "kill", "death", "suicide", "disappear", "end your life",
            "nobody would care", "better off without", "burden", "worthless",
            "useless", "hate yourself", "kys", "neck yourself", "jump off",
            "cut yourself", "nobody loves", "waste of space", "should die"
        )
        
        private val MEDIUM_KEYWORDS = listOf(
            "ugly", "fat", "stupid", "dumb", "idiot", "hate you", "loser",
            "pathetic", "nobody likes you", "no friends", "disgusting",
            "freak", "weirdo", "retard", "trash", "garbage", "pig",
            "cow", "slut", "whore", "bitch", "bastard"
        )
        
        private val LOW_KEYWORDS = listOf(
            "weird", "awkward", "cringe", "lol you", "just kidding", "jk",
            "lame", "boring", "annoying", "shut up", "go away", "leave"
        )
        
        // Target apps
        private val TARGET_PACKAGES = listOf(
            "com.whatsapp",
            "com.instagram.android",
            "com.facebook.orca",
            "com.facebook.katana"
        )
    }
    
    private var windowManager: WindowManager? = null
    private var overlayView: View? = null
    private var isOverlayShowing = false
    private var lastDetectedMessage = ""
    private var lastDetectionTime = 0L
    private val detectionCooldown = 5000L // 5 seconds cooldown
    
    override fun onCreate() {
        super.onCreate()
        instance = this
        windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        Log.d(TAG, "CyberGuard Accessibility Service Created")
    }
    
    override fun onServiceConnected() {
        super.onServiceConnected()
        
        val info = AccessibilityServiceInfo().apply {
            eventTypes = AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED or
                        AccessibilityEvent.TYPE_VIEW_TEXT_CHANGED or
                        AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED
            feedbackType = AccessibilityServiceInfo.FEEDBACK_GENERIC
            flags = AccessibilityServiceInfo.FLAG_REPORT_VIEW_IDS or
                    AccessibilityServiceInfo.FLAG_RETRIEVE_INTERACTIVE_WINDOWS
            notificationTimeout = 100
        }
        serviceInfo = info
        
        Log.d(TAG, "CyberGuard Accessibility Service Connected")
    }
    
    // Data class to hold extracted chat info
    data class ChatInfo(
        val senderName: String,
        val lastMessage: String,
        val platform: String
    )
    
    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return
        
        val packageName = event.packageName?.toString() ?: return
        
        // Only monitor target apps
        if (!TARGET_PACKAGES.any { packageName.contains(it) }) return
        
        // Check cooldown
        val currentTime = System.currentTimeMillis()
        if (currentTime - lastDetectionTime < detectionCooldown) return
        
        // Get root node
        val rootNode = rootInActiveWindow ?: return
        
        // Extract chat info based on platform
        val platform = getPlatformName(packageName)
        val chatInfo = when {
            packageName.contains("whatsapp") -> extractWhatsAppInfo(rootNode)
            packageName.contains("instagram") -> extractInstagramInfo(rootNode)
            else -> extractGenericInfo(rootNode, platform)
        }
        
        rootNode.recycle()
        
        if (chatInfo == null) return
        
        // Skip if same message already processed
        if (chatInfo.lastMessage == lastDetectedMessage) return
        
        // Check for harmful content in the last message only
        val harmfulKeyword = findHarmfulKeyword(chatInfo.lastMessage)
        if (harmfulKeyword != null) {
            lastDetectedMessage = chatInfo.lastMessage
            lastDetectionTime = currentTime
            val severity = classifySeverity(chatInfo.lastMessage)
            
            Log.d(TAG, "=== HARMFUL CONTENT DETECTED ===")
            Log.d(TAG, "Platform: ${chatInfo.platform}")
            Log.d(TAG, "Sender: ${chatInfo.senderName}")
            Log.d(TAG, "Message: ${chatInfo.lastMessage}")
            Log.d(TAG, "Severity: $severity")
            Log.d(TAG, "================================")
            
            // Take screenshot and show overlay
            Handler(Looper.getMainLooper()).post {
                takeScreenshotAndShowOverlay(
                    chatInfo.senderName,
                    chatInfo.lastMessage,
                    chatInfo.platform,
                    severity
                )
            }
        }
    }
    
    // ==================== WHATSAPP EXTRACTION ====================
    
    private fun extractWhatsAppInfo(rootNode: AccessibilityNodeInfo): ChatInfo? {
        var senderName = ""
        var lastMessage = ""
        val messages = mutableListOf<String>()
        
        // Find sender name - usually in toolbar/header with specific resource IDs
        val conversationContactName = findNodesByResourceId(rootNode, "com.whatsapp:id/conversation_contact_name")
        if (conversationContactName.isNotEmpty()) {
            senderName = conversationContactName[0].text?.toString()?.trim() ?: ""
        }
        
        // Fallback: Look for header/toolbar text
        if (senderName.isEmpty()) {
            val toolbarNodes = findNodesByResourceId(rootNode, "com.whatsapp:id/conversation_contact")
            for (node in toolbarNodes) {
                val text = node.text?.toString()?.trim()
                if (!text.isNullOrEmpty() && text.length in 1..40) {
                    senderName = text
                    break
                }
            }
        }
        
        // Find messages - WhatsApp uses specific IDs for message text
        val messageNodes = findNodesByResourceId(rootNode, "com.whatsapp:id/message_text")
        for (node in messageNodes) {
            val text = node.text?.toString()?.trim()
            if (!text.isNullOrEmpty() && text.length > 1) {
                messages.add(text)
            }
        }
        
        // Fallback: Find all TextView content that looks like messages
        if (messages.isEmpty()) {
            val allTexts = extractTextViewContents(rootNode)
            messages.addAll(allTexts.filter { isLikelyMessage(it) })
        }
        
        // Get the last message (most recent)
        lastMessage = messages.lastOrNull() ?: ""
        
        // Clean up sender name
        senderName = cleanSenderName(senderName)
        
        // Fallback sender name
        if (senderName.isEmpty()) {
            senderName = "WhatsApp Contact"
        }
        
        if (lastMessage.isEmpty()) return null
        
        return ChatInfo(senderName, lastMessage, "WhatsApp")
    }
    
    // ==================== INSTAGRAM EXTRACTION ====================
    
    private fun extractInstagramInfo(rootNode: AccessibilityNodeInfo): ChatInfo? {
        var senderName = ""
        var lastMessage = ""
        val messages = mutableListOf<String>()
        
        // Find username - Instagram shows it in the header
        // Look for nodes that contain @ or are in the header area
        val headerTexts = mutableListOf<String>()
        findHeaderTexts(rootNode, headerTexts, 0)
        
        // Find the username (usually starts with letters, short text)
        for (text in headerTexts) {
            val cleaned = text.trim()
            if (cleaned.length in 2..30 && 
                !cleaned.contains(" ") &&
                cleaned.matches(Regex("^[a-zA-Z0-9._]+$"))) {
                senderName = "@$cleaned"
                break
            }
        }
        
        // Find messages - look for message bubbles
        val allTexts = extractTextViewContents(rootNode)
        messages.addAll(allTexts.filter { isLikelyMessage(it) })
        
        // Get the last message
        lastMessage = messages.lastOrNull() ?: ""
        
        // Fallback sender name
        if (senderName.isEmpty()) {
            senderName = "@instagram_user"
        }
        
        if (lastMessage.isEmpty()) return null
        
        return ChatInfo(senderName, lastMessage, "Instagram")
    }
    
    // ==================== GENERIC EXTRACTION ====================
    
    private fun extractGenericInfo(rootNode: AccessibilityNodeInfo, platform: String): ChatInfo? {
        val allTexts = extractTextViewContents(rootNode)
        val messages = allTexts.filter { isLikelyMessage(it) }
        
        val lastMessage = messages.lastOrNull() ?: return null
        val senderName = "Unknown Sender"
        
        return ChatInfo(senderName, lastMessage, platform)
    }
    
    // ==================== HELPER FUNCTIONS ====================
    
    private fun findNodesByResourceId(root: AccessibilityNodeInfo, resourceId: String): List<AccessibilityNodeInfo> {
        val results = mutableListOf<AccessibilityNodeInfo>()
        
        try {
            val nodes = root.findAccessibilityNodeInfosByViewId(resourceId)
            if (nodes != null) {
                results.addAll(nodes)
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error finding nodes: ${e.message}")
        }
        
        return results
    }
    
    private fun extractTextViewContents(node: AccessibilityNodeInfo): List<String> {
        val texts = mutableListOf<String>()
        extractTextsRecursive(node, texts)
        return texts
    }
    
    private fun extractTextsRecursive(node: AccessibilityNodeInfo, texts: MutableList<String>) {
        // Get text from this node
        val text = node.text?.toString()?.trim()
        if (!text.isNullOrEmpty() && text.length > 1) {
            texts.add(text)
        }
        
        // Recurse children
        for (i in 0 until node.childCount) {
            val child = node.getChild(i)
            if (child != null) {
                extractTextsRecursive(child, texts)
                child.recycle()
            }
        }
    }
    
    private fun findHeaderTexts(node: AccessibilityNodeInfo, texts: MutableList<String>, depth: Int) {
        // Only look at top-level nodes (header area)
        if (depth > 3) return
        
        val text = node.text?.toString()?.trim()
        if (!text.isNullOrEmpty() && text.length in 2..40) {
            texts.add(text)
        }
        
        for (i in 0 until node.childCount) {
            val child = node.getChild(i)
            if (child != null) {
                findHeaderTexts(child, texts, depth + 1)
                child.recycle()
            }
        }
    }
    
    private fun isLikelyMessage(text: String): Boolean {
        val trimmed = text.trim()
        
        // Skip if too short or too long
        if (trimmed.length < 2 || trimmed.length > 500) return false
        
        // Skip timestamps (e.g., "10:30 AM", "Yesterday")
        if (trimmed.matches(Regex("^\\d{1,2}:\\d{2}.*"))) return false
        if (trimmed.matches(Regex("^(Today|Yesterday|Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday).*", RegexOption.IGNORE_CASE))) return false
        
        // Skip common UI elements
        val uiElements = listOf(
            "type a message", "message", "send", "camera", "gallery",
            "voice", "attach", "emoji", "online", "offline", "typing",
            "last seen", "delivered", "read", "sent", "search",
            "video call", "voice call", "mute", "block", "report"
        )
        if (uiElements.any { trimmed.lowercase() == it }) return false
        
        // Skip phone numbers
        if (trimmed.matches(Regex("^[+]?[0-9\\s\\-()]+$"))) return false
        
        // Likely a message if it has words
        return trimmed.split(" ").size >= 1
    }
    
    private fun cleanSenderName(name: String): String {
        var cleaned = name.trim()
        
        // Remove common suffixes
        cleaned = cleaned.replace(Regex("\\s*(online|offline|typing|last seen.*)$", RegexOption.IGNORE_CASE), "")
        
        // Remove emojis at the end
        cleaned = cleaned.replace(Regex("[\\uD83C-\\uDBFF\\uDC00-\\uDFFF]+$"), "").trim()
        
        // Limit length
        if (cleaned.length > 30) {
            cleaned = cleaned.take(30)
        }
        
        return cleaned
    }
    
    private fun findHarmfulKeyword(message: String): String? {
        val lowerMessage = message.lowercase()
        
        for (keyword in HIGH_KEYWORDS) {
            if (lowerMessage.contains(keyword)) return keyword
        }
        
        for (keyword in MEDIUM_KEYWORDS) {
            if (lowerMessage.contains(keyword)) return keyword
        }
        
        for (keyword in LOW_KEYWORDS) {
            if (lowerMessage.contains(keyword)) return keyword
        }
        
        return null
    }
    
    private fun classifySeverity(message: String): String {
        val lowerMessage = message.lowercase()
        
        for (keyword in HIGH_KEYWORDS) {
            if (lowerMessage.contains(keyword)) return "HIGH"
        }
        
        for (keyword in MEDIUM_KEYWORDS) {
            if (lowerMessage.contains(keyword)) return "MEDIUM"
        }
        
        for (keyword in LOW_KEYWORDS) {
            if (lowerMessage.contains(keyword)) return "LOW"
        }
        
        return "MEDIUM"
    }
    
    private fun getPlatformName(packageName: String): String {
        return when {
            packageName.contains("whatsapp") -> "WhatsApp"
            packageName.contains("instagram") -> "Instagram"
            packageName.contains("facebook") -> "Facebook"
            else -> "Unknown"
        }
    }
    
    // ==================== SCREENSHOT & OVERLAY ====================
    
    private fun takeScreenshotAndShowOverlay(sender: String, message: String, platform: String, severity: String) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            // Android 11+ - use takeScreenshot API
            takeScreenshot(
                0,
                mainExecutor,
                object : TakeScreenshotCallback {
                    override fun onSuccess(screenshot: ScreenshotResult) {
                        val bitmap = Bitmap.wrapHardwareBuffer(
                            screenshot.hardwareBuffer,
                            screenshot.colorSpace
                        )
                        val path = saveBitmap(bitmap)
                        screenshot.hardwareBuffer.close()
                        showOverlay(sender, message, platform, severity, path)
                    }
                    
                    override fun onFailure(errorCode: Int) {
                        Log.e(TAG, "Screenshot failed: $errorCode")
                        showOverlay(sender, message, platform, severity, "")
                    }
                }
            )
        } else {
            // Older Android - just show overlay without screenshot
            showOverlay(sender, message, platform, severity, "")
        }
    }
    
    private fun saveBitmap(bitmap: Bitmap?): String {
        if (bitmap == null) return ""
        
        try {
            val timeStamp = SimpleDateFormat("yyyyMMdd_HHmmss", Locale.getDefault()).format(Date())
            val fileName = "CG_Evidence_$timeStamp.png"
            val file = File(filesDir, fileName)
            
            FileOutputStream(file).use { out ->
                bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
            }
            
            Log.d(TAG, "Screenshot saved: ${file.absolutePath}")
            return file.absolutePath
        } catch (e: Exception) {
            Log.e(TAG, "Failed to save screenshot: ${e.message}")
            return ""
        }
    }
    
    private fun showOverlay(sender: String, message: String, platform: String, severity: String, screenshotPath: String) {
        if (isOverlayShowing) return
        if (!Settings.canDrawOverlays(this)) {
            Log.e(TAG, "No overlay permission")
            return
        }
        
        isOverlayShowing = true
        
        // Create overlay view programmatically
        val layout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(0xF0000000.toInt())
            gravity = Gravity.CENTER
            setPadding(50, 100, 50, 100)
        }
        
        // Warning icon
        val warningText = TextView(this).apply {
            text = "⚠️"
            textSize = 60f
            gravity = Gravity.CENTER
        }
        layout.addView(warningText)
        
        // Title
        val titleText = TextView(this).apply {
            text = "HARMFUL MESSAGE DETECTED"
            textSize = 24f
            setTextColor(0xFFFFFFFF.toInt())
            gravity = Gravity.CENTER
            setPadding(0, 30, 0, 30)
        }
        layout.addView(titleText)
        
        // Severity
        val severityColor = when (severity) {
            "HIGH" -> 0xFFFF0000.toInt()
            "MEDIUM" -> 0xFFFF9800.toInt()
            else -> 0xFFFFEB3B.toInt()
        }
        
        val severityText = TextView(this).apply {
            text = "Severity: $severity"
            textSize = 20f
            setTextColor(severityColor)
            gravity = Gravity.CENTER
            setPadding(0, 20, 0, 20)
        }
        layout.addView(severityText)
        
        // Platform and Sender - CLEAN
        val infoText = TextView(this).apply {
            text = "From: $sender\non $platform"
            textSize = 18f
            setTextColor(0xFFFFFFFF.toInt())
            gravity = Gravity.CENTER
            setPadding(0, 10, 0, 30)
        }
        layout.addView(infoText)
        
        // Message preview - Show the actual harmful message
        val displayMessage = if (message.length > 80) message.take(80) + "..." else message
        val msgText = TextView(this).apply {
            text = "\"$displayMessage\""
            textSize = 16f
            setTextColor(0xCCFFFFFF.toInt())
            gravity = Gravity.CENTER
            setPadding(40, 20, 40, 30)
        }
        layout.addView(msgText)
        
        // Recommended action
        val actionLabel = when (severity) {
            "HIGH" -> "📞 Contact your Guardian IMMEDIATELY"
            "MEDIUM" -> "💬 Talk to Buddy for support"
            else -> "📝 Logged for monitoring"
        }
        val actionText = TextView(this).apply {
            text = actionLabel
            textSize = 18f
            setTextColor(0xFFFFFFFF.toInt())
            gravity = Gravity.CENTER
            setPadding(0, 30, 0, 50)
        }
        layout.addView(actionText)
        
        // Dismiss button
        val dismissButton = Button(this).apply {
            text = "✓ DISMISS & SAVE"
            textSize = 16f
            setPadding(60, 30, 60, 30)
            setOnClickListener {
                hideOverlay()
                // Save incident to shared preferences for Flutter to pick up
                saveIncidentData(sender, message, platform, severity, screenshotPath)
            }
        }
        layout.addView(dismissButton)
        
        // Layout params for overlay
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            else
                WindowManager.LayoutParams.TYPE_PHONE,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                    WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT
        )
        params.gravity = Gravity.CENTER
        
        try {
            windowManager?.addView(layout, params)
            overlayView = layout
            Log.d(TAG, "Overlay shown successfully")
        } catch (e: Exception) {
            Log.e(TAG, "Failed to show overlay: ${e.message}")
            isOverlayShowing = false
        }
    }
    
    private fun hideOverlay() {
        try {
            overlayView?.let {
                windowManager?.removeView(it)
                overlayView = null
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error hiding overlay: ${e.message}")
        }
        isOverlayShowing = false
    }
    
    private fun saveIncidentData(sender: String, message: String, platform: String, severity: String, screenshotPath: String) {
        val prefs = getSharedPreferences("cyberguard_incidents", Context.MODE_PRIVATE)
        val editor = prefs.edit()
        
        // Save latest incident
        editor.putString("latest_sender", sender)
        editor.putString("latest_message", message)
        editor.putString("latest_platform", platform)
        editor.putString("latest_severity", severity)
        editor.putString("latest_screenshot", screenshotPath)
        editor.putLong("latest_timestamp", System.currentTimeMillis())
        editor.putBoolean("has_new_incident", true)
        editor.apply()
        
        Log.d(TAG, "Incident saved - Sender: $sender, Message: $message")
    }
    
    override fun onInterrupt() {
        Log.d(TAG, "CyberGuard Accessibility Service Interrupted")
    }
    
    override fun onDestroy() {
        super.onDestroy()
        hideOverlay()
        instance = null
        Log.d(TAG, "CyberGuard Accessibility Service Destroyed")
    }
}