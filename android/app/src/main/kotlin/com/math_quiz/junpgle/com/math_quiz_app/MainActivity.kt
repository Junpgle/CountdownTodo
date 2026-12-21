package com.math_quiz.junpgle.com.math_quiz_app

import android.Manifest
import android.app.*
import android.app.usage.UsageStatsManager
import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.ContentUris
import android.content.ComponentName
import android.content.Context
import android.content.ContentValues
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.content.res.Configuration
import android.graphics.drawable.Icon
import android.location.Geocoder
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.Environment
import android.os.Process
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.CalendarContract
import android.provider.MediaStore
import android.provider.Settings
import android.util.Log
import android.view.MotionEvent
import androidx.annotation.NonNull
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import androidx.core.graphics.drawable.IconCompat
import es.antonborri.home_widget.HomeWidgetPlugin
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.RenderMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.*
import org.json.JSONArray as KJSONArray
import java.io.File
import java.io.FileInputStream
import java.util.concurrent.Executors
import java.util.concurrent.ExecutorService
import java.util.concurrent.ConcurrentHashMap

// 导入 HyperIsland Kit 的核心类
import io.github.d4viddf.hyperisland_kit.HyperAction
import io.github.d4viddf.hyperisland_kit.HyperIslandNotification
import io.github.d4viddf.hyperisland_kit.HyperPicture

// 导入 Shizuku 核心类
import rikka.shizuku.Shizuku
import com.math_quiz.junpgle.com.math_quiz_app.minors.MinorModeManager

class MainActivity: FlutterActivity(), Shizuku.OnRequestPermissionResultListener, Shizuku.OnBinderReceivedListener, Shizuku.OnBinderDeadListener {
    private val CHANNEL = "com.math_quiz.junpgle.com.math_quiz_app/notifications"
    private val DEEP_LINK_CHANNEL = "com.math_quiz_app/deep_links"
    private val SCREEN_TIME_CHANNEL = "com.math_quiz_app/screen_time"
    private val STRICT_FOCUS_HAPTICS_CHANNEL = "countdown_todo/strict_focus_haptics"
    private val BAND_CHANNEL = "com.math_quiz_app/band_communication"
    private val BACKGROUND_NOTIFICATION_CHANNEL = "com.math_quiz_app/background_notifications"
    private val APP_UPDATE_CHANNEL = "com.math_quiz.junpgle.com.math_quiz_app/app_update"
    private val DEVICE_CALENDAR_READ_CHANNEL = "countdown_todo/device_calendar_read"
    private val DEVICE_IDENTITY_CHANNEL = "countdown_todo/device_identity"
    private val DEVICE_CONTEXT_CHANNEL = "com.math_quiz_app/device_context"
    private val CALENDAR_PERMISSION_REQUEST = 2407
    private val LOCAL_NETWORK_PERMISSION_REQUEST = 2408
    private val CALENDAR_READ_PERMISSION_REQUEST = 2409
    private val ACCESS_LOCAL_NETWORK_PERMISSION = "android.permission.ACCESS_LOCAL_NETWORK"
    private val CALENDAR_APP_MARKER = "CountDownTodo"
    private val CALENDAR_EXT_NAME = "countdowntodo_source"
    private val CALENDAR_EXT_VALUE = "CountDownTodo"
    private val CALENDAR_SOURCE_ID_EXT_NAME = "countdowntodo_source_id"
    private val CALENDAR_SOURCE_TYPE_EXT_NAME = "countdowntodo_source_type"
    private val NOTIFICATION_CHANNEL_ID = "live_updates_official_v2"
    // 🍅 番茄钟专属低功耗频道：IMPORTANCE_LOW 不唤醒屏幕、不振动
    private val POMODORO_CHANNEL_ID = "pomodoro_timer_low"
    // 🔔 普通提醒频道：IMPORTANCE_DEFAULT，有声音/震动，可同步手环，仅上岛时伴随触发一次
    private val ALERT_CHANNEL_ID = "event_alert_v1"
    private val NOTIFICATION_ID = 12345          // 主通知 ID（待办/测验）
    private val POMODORO_NOTIFICATION_ID = 12346 // 🍅 番茄钟独立通知 ID
    private val COURSE_NOTIFICATION_ID   = 12347 // 📚 课程提醒独立通知 ID
    private val SPECIAL_TODO_NOTIFICATION_ID = 12352 // 🚴 特殊待办独立通知 ID
    private val TODO_RECOGNIZE_NOTIFICATION_ID = 12353 // 📸 图片识别待办通知 ID
    private val UPDATE_NOTIFICATION_ID = 12354 // 🚀 版本更新通知 ID
    private val QUIZ_NOTIFICATION_ID = 12355 // 🧮 测验进度通知 ID
    private val ALERT_COURSE_ID   = 12348 // 🔔 课程普通提醒
    private val ALERT_TODO_ID     = 12349 // 🔔 待办普通提醒
    private val ALERT_POMO_START_ID = 12350 // 🔔 番茄开始普通提醒
    private val ALERT_POMO_END_ID   = 12351 // 🔔 番茄结束普通提醒
    private val TODO_ISLAND_BIZ_TAG     = "math_quiz_todo"     // 待办独立岛 bizTag
    private val COURSE_ISLAND_BIZ_TAG   = "math_quiz_course"   // 📚 课程独立岛 bizTag
    private val POMODORO_ISLAND_BIZ_TAG = "math_quiz_pomodoro" // 🍅 番茄钟独立岛 bizTag
    private val SPECIAL_TODO_ISLAND_BIZ_TAG = "math_quiz_special_todo" // 🚴 特殊待办独立岛 bizTag
    private val UPDATE_ISLAND_BIZ_TAG = "math_quiz_update" // 🚀 版本更新独立岛 bizTag
    private val TAG = "MathQuizApp"

    // HyperOS 的自由窗回调不一定把 isInMultiWindowMode 置为 true。
    // 保存系统传入的 Configuration，使用其 windowing mode 作为可靠的
    // freeform 信号；当前/最大 WindowMetrics 则作为没有该厂商字段时的兜底。
    private var isFreeformWindow = false

    private fun updateWindowModeFromConfiguration(configuration: Configuration?) {
        val configurationText = configuration?.toString() ?: return
        isFreeformWindow =
            configurationText.contains("mWindowingMode=freeform", ignoreCase = true) ||
                configurationText.contains("windowingMode=freeform", ignoreCase = true)
    }

    private fun isCompactWindow(flutterView: android.view.View? = null): Boolean {
        if (isInMultiWindowMode || isFreeformWindow) return true
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return false

        return try {
            val currentBounds = windowManager.currentWindowMetrics.bounds
            val maximumBounds = windowManager.maximumWindowMetrics.bounds
            val currentWidth = currentBounds.width()
            val currentHeight = currentBounds.height()
            val maximumWidth = maximumBounds.width()
            val maximumHeight = maximumBounds.height()

            if (maximumWidth <= 0 || maximumHeight <= 0) return false

            val metricsAreCompact =
                currentWidth < maximumWidth * 0.85f ||
                    currentHeight < maximumHeight * 0.85f
            val viewIsCompact = flutterView != null &&
                (flutterView.width < maximumWidth * 0.85f ||
                    flutterView.height < maximumHeight * 0.85f)
            metricsAreCompact || viewIsCompact
        } catch (error: RuntimeException) {
            Log.w(TAG, "Unable to query current window metrics", error)
            false
        }
    }

    private fun isHyperOsMiniWindow(flutterView: android.view.View? = null): Boolean {
        return Build.VERSION.SDK_INT >= 37 &&
            Build.MANUFACTURER.equals("Xiaomi", ignoreCase = true) &&
            isCompactWindow(flutterView)
    }

    private fun windowRenderingInfo(flutterView: android.view.View? = null): Map<String, Any> {
        return mapOf(
            "androidSdkInt" to Build.VERSION.SDK_INT,
            "isAndroid17" to (Build.VERSION.SDK_INT >= 37),
            "manufacturer" to Build.MANUFACTURER,
            "isInMultiWindowMode" to isInMultiWindowMode,
            "isFreeformWindow" to isFreeformWindow,
            "isCompactWindow" to isCompactWindow(flutterView),
            "isHyperOsMiniWindow" to isHyperOsMiniWindow(flutterView),
            "width" to (flutterView?.width ?: 0),
            "height" to (flutterView?.height ?: 0),
            "hasWindowFocus" to hasWindowFocus()
        )
    }

    private fun keepFlutterDrawingInMiniWindow() {
        if (!isHyperOsMiniWindow()) return

        // HyperOS 的迷你窗可以在 Activity 仍处于 RESUMED 时移除窗口焦点。
        // Flutter embedding 会据此发送 inactive，部分 Android 17 版本随后
        // 不再把新的 Flutter scene 提交给 TextureView。迷你窗仍是可见窗口，
        // 因此恢复为 resumed/focused，确保它继续绘制而不是停在壁纸中间帧。
        flutterEngine?.lifecycleChannel?.appIsResumed()
        flutterEngine?.lifecycleChannel?.aWindowIsFocused()
    }

    private val restoreWindowAfterResizeRunnable = Runnable {
        // 交给 Flutter embedding 恢复已缓存的系统栏标志，避免直接修改
        // decor fitting 时与 HyperOS 的自由窗 Surface 缩放事务发生竞争。
        updateSystemUiOverlays()
        findViewById<android.view.View>(FlutterActivity.FLUTTER_VIEW_ID)?.let { flutterView ->
            flutterView.requestLayout()
            flutterView.invalidate()

            // HyperOS 迷你窗会先改变 FlutterView，再异步提交 0.25 倍的
            // SurfaceControl 事务。尺寸稳定后重新通知引擎，避免画面停在
            // 只有壁纸的中间帧。
            if (flutterView.width > 0 && flutterView.height > 0) {
                flutterEngine?.renderer?.surfaceChanged(
                    flutterView.width,
                    flutterView.height
                )
            }

            keepFlutterDrawingInMiniWindow()

            methodChannel?.invokeMethod(
                "windowConfigurationChanged",
                windowRenderingInfo(flutterView)
            )
        }
    }

    private val releaseHighRefreshRatePreferenceRunnable = Runnable {
        releaseHighRefreshRatePreference()
    }

    private val notificationExecutor: ExecutorService = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "notification-worker").apply {
            priority = Thread.NORM_PRIORITY - 1
        }
    }

    private data class NotificationFingerprint(
        val title: String,
        val text: String,
        val subText: String,
        val progress: Int,
        val isOngoing: Boolean,
        val color: Int,
        val currentStep: Int,
        val totalSteps: Int,
        val isTodo: Boolean,
        val shortText: String?,
        val islandTitle: String?,
        val islandContent: String?,
        val iconResId: Int,
        val largeIconResId: Int?,
        val channelId: String,
        val islandBizTag: String,
        val imagePath: String?,
        val originalText: String?,
        val timerAnchorMs: Long?,
        val timerCountsDown: Boolean,
        val countdownId: String? = null,
        val countdownDateStr: String? = null
    )

    /**
     * Android 17 的 HyperOS 迷你窗会单独缩放 SurfaceView 的 SurfaceControl；
     * Flutter 默认 SurfaceView 因而可能被重复缩放，只剩黑底和极小内容。
     * TextureView 跟随 Activity 视图树统一变换，可避开该厂商组合问题。
     */
    override fun getRenderMode(): RenderMode {
        val isXiaomi = Build.MANUFACTURER.equals("Xiaomi", ignoreCase = true)
        return if (Build.VERSION.SDK_INT >= 37 && isXiaomi) {
            RenderMode.texture
        } else {
            super.getRenderMode()
        }
    }

    /**
     * Deep links are routed by the Dart service so widget intents can share
     * one authenticated navigation path across Android and desktop. Flutter's
     * automatic route handling would otherwise also push the custom URI as a
     * Navigator route, which can cover the page opened by the widget.
     */
    override fun shouldHandleDeeplinking(): Boolean = false

    private val lastNotificationFingerprint = ConcurrentHashMap<Int, NotificationFingerprint>()
    private val largeIconCache = ConcurrentHashMap<Int, Icon>()

    // 全局保存 MethodChannel 实例，以便在广播中调用 Flutter
    private var methodChannel: MethodChannel? = null
    private var deepLinkChannel: MethodChannel? = null
    private var minorModeManager: MinorModeManager? = null
    private var powerSaveModeManager: AndroidPowerSaveModeManager? = null
    private var pendingDeepLink: String? = null
    private var pendingDeepLinkId: String? = null
    // 保存待处理的番茄钟动作（在methodChannel初始化前）
    private var pendingPomodoroAction: String? = null
    // 保存待处理的待办确认动作（在methodChannel初始化前）
    private var pendingTodoConfirm = false
    // 保存待处理的图片查看路径（在methodChannel初始化前）
    private var pendingAnalysisImagePath: String? = null
    // 保存待处理的规划块通知 ID（在methodChannel初始化前）
    private var pendingPlanBlockNotifId: Int? = null
    private var pendingPlanBlockId: String? = null
    private var pendingPlanBlockTodoId: String? = null
    private val pendingCalendarPermissionResults = mutableListOf<MethodChannel.Result>()
    private val pendingCalendarReadPermissionResults = mutableListOf<MethodChannel.Result>()
    private val pendingLocalNetworkPermissionResults = mutableListOf<MethodChannel.Result>()
    // 手环通信插件，全局可访问
    private var bandPlugin: BandCommunicationPlugin? = null

    // 专门接收"点击完成"按钮的广播接收器
    private val todoActionReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent?.action == "com.math_quiz.MARK_DONE") {
                val notifId = intent.getIntExtra("notificationId", -1)
                val countdownId = intent.getStringExtra("countdownId")
                if (notifId in 70001..71999) {
                    lastNotificationFingerprint.remove(notifId)
                }
                val args = mutableMapOf<String, Any>()
                if (notifId != -1) args["notificationId"] = notifId
                if (!countdownId.isNullOrBlank()) args["countdownId"] = countdownId
                methodChannel?.invokeMethod("markCurrentTodoDone", args.ifEmpty { null })
            }
        }
    }

    // 接收来自 CountdownReminderReceiver 的完成/手动划掉事件，同步通知 Dart 与清理缓存指纹
    private val countdownReminderEventReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            when (intent?.action) {
                CountdownReminderReceiver.INTERNAL_ACTION_COMPLETED -> {
                    val notifId = intent.getIntExtra(
                        CountdownReminderReceiver.EXTRA_NOTIFICATION_ID,
                        -1
                    )
                    val notifIds = intent.getIntArrayExtra(
                        CountdownReminderReceiver.EXTRA_NOTIFICATION_IDS
                    )
                    val countdownId = intent.getStringExtra(
                        CountdownReminderReceiver.EXTRA_COUNTDOWN_ID
                    )
                    if (notifId != -1) lastNotificationFingerprint.remove(notifId)
                    notifIds?.forEach { lastNotificationFingerprint.remove(it) }
                    val args = mutableMapOf<String, Any>()
                    if (notifId != -1) args["notificationId"] = notifId
                    if (!countdownId.isNullOrBlank()) args["countdownId"] = countdownId
                    methodChannel?.invokeMethod("markCurrentTodoDone", args.ifEmpty { null })
                }

                CountdownReminderReceiver.INTERNAL_ACTION_DISMISSED -> {
                    val notifId = intent.getIntExtra(
                        CountdownReminderReceiver.EXTRA_NOTIFICATION_ID,
                        -1
                    )
                    val countdownId = intent.getStringExtra(
                        CountdownReminderReceiver.EXTRA_COUNTDOWN_ID
                    )
                    val dateStr = intent.getStringExtra(
                        CountdownReminderReceiver.EXTRA_DATE_STR
                    )
                    if (notifId != -1) lastNotificationFingerprint.remove(notifId)
                    val args = mutableMapOf<String, Any>()
                    if (notifId != -1) args["notificationId"] = notifId
                    if (!countdownId.isNullOrBlank()) args["countdownId"] = countdownId
                    if (!dateStr.isNullOrBlank()) args["dateStr"] = dateStr
                    methodChannel?.invokeMethod(
                        "countdownReminderDismissed",
                        args.ifEmpty { null }
                    )
                }
            }
        }
    }

    // 专门接收番茄钟按钮事件的广播接收器
    private val pomodoroActionReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            Log.d(TAG, "🍅 pomodoroActionReceiver received: ${intent?.action}")

            if (context == null) {
                Log.e(TAG, "🍅 Context is null, cannot start activity")
                return
            }

            // 打开 App
            val openAppIntent = Intent(context, MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                putExtra("pomodoro_action", intent?.action)
            }
            context.startActivity(openAppIntent)
            Log.d(TAG, "🍅 Started MainActivity with action: ${intent?.action}")
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        updateWindowModeFromConfiguration(resources.configuration)

        // ── 在 super.onCreate 之前恢复 pending 状态 ──
        // configureFlutterEngine 在 super.onCreate 内部执行，必须在此之前恢复，
        // 否则 pendingDeepLink/pendingTodoConfirm 等标志在 channel 初始化时仍为空。
        if (savedInstanceState != null) {
            pendingOpenPomodoro = savedInstanceState.getBoolean(STATE_PENDING_POMODORO, false)
            pendingOpenTodoList = savedInstanceState.getBoolean(STATE_PENDING_TODO_LIST, false)
            pendingPomodoroAction = savedInstanceState.getString(STATE_PENDING_POMODORO_ACTION)
            pendingTodoConfirm = savedInstanceState.getBoolean(STATE_PENDING_TODO_CONFIRM, false)
            pendingAnalysisImagePath = savedInstanceState.getString(STATE_PENDING_ANALYSIS_IMAGE)
            val planNotifId = savedInstanceState.getInt(STATE_PENDING_PLAN_NOTIF_ID, -1)
            pendingPlanBlockNotifId = if (planNotifId != -1) planNotifId else null
            pendingPlanBlockId = savedInstanceState.getString(STATE_PENDING_PLAN_ID)
            pendingPlanBlockTodoId = savedInstanceState.getString(STATE_PENDING_PLAN_TODO_ID)
            pendingShortcut = savedInstanceState.getString(STATE_PENDING_SHORTCUT)
            val savedDeepLinkId = savedInstanceState.getString(STATE_PENDING_DEEP_LINK_ID)
            if (savedDeepLinkId != null && savedDeepLinkId != lastDeliveredDeepLinkId()) {
                pendingDeepLink = savedInstanceState.getString(STATE_PENDING_DEEP_LINK)
                pendingDeepLinkId = savedDeepLinkId
            }
            // 上次已处理过通知 extras，但进程被杀后系统会恢复旧 intent（extras 仍在）。
            // 清除这些 extras 防止重复触发（例如从图标打开 App 时莫名开始专注）。
            clearNotificationExtras(intent)
            Log.d(TAG, "📦 Restored pending state from savedInstanceState")
        }

        // 恢复 Activity 时 intent 可能仍是上次从小部件打开的 VIEW intent。
        // 深链接是一次性导航请求，不能把旧 intent 或 saved state 当成新点击。
        // 恢复之后真正的新点击仍会通过 onNewIntent 到达。
        val launchDeepLink = if (savedInstanceState == null) {
            extractDeepLinkFromIntent(intent)
        } else {
            null
        }
        if (launchDeepLink != null) {
            pendingDeepLink = launchDeepLink
            pendingDeepLinkId = UUID.randomUUID().toString()
            Log.d(TAG, "🔗 Saved launch deep link before FlutterActivity init")
        }

        requestHighestSupportedRefreshRate()
        super.onCreate(savedInstanceState)
        scheduleHighRefreshRateRelease()
        // 确保每日更新检查已注册。任务由 WorkManager 持久化，App 退出后仍可执行。
        AppUpdateScheduler.scheduleDailyCheck(applicationContext)
        HomeWidgetPlugin.getData(this)

        // 每个 handler 自行检查对应 extra 并在缺失时 early return，
        // 所以无条件调用是安全的。savedInstanceState 恢复路径已在上方 clearNotificationExtras，
        // 这里不会重复处理。处理后再清除 extras 兜底。
        processNotificationExtras(intent)
        clearNotificationExtras(intent)

        // 处理 App Shortcuts 导航（检查 action，不受 deep link 影响）
        handleShortcutFromIntent(intent)

        // 通知 extras 已提取完毕，现在可以安全清理 deep link 数据
        if (extractDeepLinkFromIntent(intent) != null) {
            sanitizeDeepLinkIntent(intent)
            setIntent(intent)
        }

        // 注册 Shizuku 权限请求与生命周期监听器
        Shizuku.addRequestPermissionResultListener(this)
        Shizuku.addBinderReceivedListener(this)
        Shizuku.addBinderDeadListener(this)

        // 动态注册广播接收器
        val filter = IntentFilter("com.math_quiz.MARK_DONE")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            // PendingIntent 发送的广播需要使用 RECEIVER_EXPORTED
            registerReceiver(todoActionReceiver, filter, Context.RECEIVER_EXPORTED)
        } else {
            registerReceiver(todoActionReceiver, filter)
        }

        val countdownEventFilter = IntentFilter().apply {
            addAction(CountdownReminderReceiver.INTERNAL_ACTION_COMPLETED)
            addAction(CountdownReminderReceiver.INTERNAL_ACTION_DISMISSED)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(
                countdownReminderEventReceiver,
                countdownEventFilter,
                Context.RECEIVER_NOT_EXPORTED
            )
        } else {
            registerReceiver(countdownReminderEventReceiver, countdownEventFilter)
        }

        // 注册番茄钟按钮接收器
        val pomodoroFilter = IntentFilter().apply {
            addAction("com.math_quiz.POMODORO_FINISH_EARLY")
            addAction("com.math_quiz.POMODORO_ABANDON")
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(pomodoroActionReceiver, pomodoroFilter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(pomodoroActionReceiver, pomodoroFilter)
        }

        Log.d(TAG, "🚀 Broadcast receiver registered: ${todoActionReceiver::class.java.simpleName}, ${pomodoroActionReceiver::class.java.simpleName}")
    }

    override fun onStart() {
        super.onStart()
        AndroidAppVisibility.onActivityStarted()
    }

    override fun onStop() {
        AndroidAppVisibility.onActivityStopped()
        window.decorView.removeCallbacks(releaseHighRefreshRatePreferenceRunnable)
        releaseHighRefreshRatePreference()
        super.onStop()
    }

    override fun dispatchTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                window.decorView.removeCallbacks(releaseHighRefreshRatePreferenceRunnable)
                requestHighestSupportedRefreshRate()
            }

            MotionEvent.ACTION_UP,
            MotionEvent.ACTION_CANCEL -> scheduleHighRefreshRateRelease()
        }
        return super.dispatchTouchEvent(event)
    }

    /**
     * Prefer the highest refresh-rate mode at the device's current resolution.
     *
     * Some Android vendors keep a Flutter SurfaceView at the 60 Hz mode that
     * was active during engine startup even when the user selected 120 Hz.
     * A window-level mode preference lets Flutter receive the real high-rate
     * VSync stream. The preference is now temporary: it is active during
     * touch interaction and released after a short idle period so the system
     * can return static pages to its adaptive/low refresh-rate policy.
     */
    private fun requestHighestSupportedRefreshRate() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return

        val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
        val isThermallyConstrained =
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
                powerManager.currentThermalStatus >= PowerManager.THERMAL_STATUS_MODERATE
        if (!AndroidEnergyPolicy.shouldRequestHighRefreshRate(
                isPowerSaveMode = powerManager.isPowerSaveMode,
                isThermallyConstrained = isThermallyConstrained
            )
        ) {
            releaseHighRefreshRatePreference()
            return
        }

        @Suppress("DEPRECATION")
        val currentDisplay = windowManager.defaultDisplay ?: return
        val currentMode = currentDisplay.mode
        val preferredMode = currentDisplay.supportedModes
            .asSequence()
            .filter {
                it.physicalWidth == currentMode.physicalWidth &&
                    it.physicalHeight == currentMode.physicalHeight
            }
            .maxByOrNull { it.refreshRate }
            ?: return

        if (window.attributes.preferredDisplayModeId == preferredMode.modeId) return
        window.attributes = window.attributes.apply {
            preferredDisplayModeId = preferredMode.modeId
        }
        Log.i(
            TAG,
            "Requested high refresh mode ${preferredMode.modeId}: " +
                "${preferredMode.refreshRate} Hz"
        )
    }

    private fun scheduleHighRefreshRateRelease() {
        window.decorView.removeCallbacks(releaseHighRefreshRatePreferenceRunnable)
        window.decorView.postDelayed(
            releaseHighRefreshRatePreferenceRunnable,
            AndroidEnergyPolicy.HIGH_REFRESH_IDLE_TIMEOUT_MS
        )
    }

    private fun releaseHighRefreshRatePreference() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        if (window.attributes.preferredDisplayModeId == 0) return

        window.attributes = window.attributes.apply {
            preferredDisplayModeId = 0
        }
        Log.d(TAG, "Released high refresh preference to Android display policy")
    }

    private fun scheduleEdgeToEdgeRestore() {
        window.decorView.removeCallbacks(restoreWindowAfterResizeRunnable)
        // 首次尺寸回调早于 HyperOS 的缩放事务，稍后再补一次稳定帧。
        window.decorView.postDelayed(restoreWindowAfterResizeRunnable, 80L)
        window.decorView.postDelayed(restoreWindowAfterResizeRunnable, 320L)
    }

    override fun onMultiWindowModeChanged(
        isInMultiWindowMode: Boolean,
        newConfig: Configuration
    ) {
        super.onMultiWindowModeChanged(isInMultiWindowMode, newConfig)
        updateWindowModeFromConfiguration(newConfig)
        scheduleEdgeToEdgeRestore()
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        updateWindowModeFromConfiguration(newConfig)
        scheduleEdgeToEdgeRestore()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (isHyperOsMiniWindow()) {
            // 迷你窗通常没有焦点，但仍应持续绘制；焦点切换后补发稳定帧。
            keepFlutterDrawingInMiniWindow()
            scheduleEdgeToEdgeRestore()
        }
    }

    override fun onPostResume() {
        super.onPostResume()
        if (Build.VERSION.SDK_INT >= 37 &&
            Build.MANUFACTURER.equals("Xiaomi", ignoreCase = true)
        ) {
            // When the Activity is restored directly into a freeform window,
            // HyperOS may skip the multi-window callback. Query again after
            // FlutterView has been attached so Dart receives the real bounds.
            scheduleEdgeToEdgeRestore()
        }
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putBoolean(STATE_PENDING_POMODORO, pendingOpenPomodoro)
        outState.putBoolean(STATE_PENDING_TODO_LIST, pendingOpenTodoList)
        outState.putString(STATE_PENDING_POMODORO_ACTION, pendingPomodoroAction)
        outState.putBoolean(STATE_PENDING_TODO_CONFIRM, pendingTodoConfirm)
        outState.putString(STATE_PENDING_ANALYSIS_IMAGE, pendingAnalysisImagePath)
        pendingPlanBlockNotifId?.let { outState.putInt(STATE_PENDING_PLAN_NOTIF_ID, it) }
        outState.putString(STATE_PENDING_PLAN_ID, pendingPlanBlockId)
        outState.putString(STATE_PENDING_PLAN_TODO_ID, pendingPlanBlockTodoId)
        outState.putString(STATE_PENDING_SHORTCUT, pendingShortcut)
        outState.putString(STATE_PENDING_DEEP_LINK, pendingDeepLink)
        outState.putString(STATE_PENDING_DEEP_LINK_ID, pendingDeepLinkId)
    }

    override fun onNewIntent(intent: Intent) {
        val deepLink = extractDeepLinkFromIntent(intent)

        super.onNewIntent(intent)

        // 通知 extras 与 deep link 互不干扰，始终处理
        processNotificationExtras(intent)

        // 处理 App Shortcuts 导航
        handleShortcutFromIntent(intent)

        if (deepLink != null) {
            sanitizeDeepLinkIntent(intent)
            setIntent(intent)
            val deliveryId = UUID.randomUUID().toString()
            dispatchDeepLink(deepLink, deliveryId)
            // A Flutter isolate can still be paused while onNewIntent is
            // delivered from the launcher. Retry after the Activity has had
            // time to reach the resumed state; the pending value is cleared
            // by the MethodChannel acknowledgement when the first delivery
            // succeeds.
            Handler(Looper.getMainLooper()).postDelayed({
                if (pendingDeepLinkId == deliveryId) {
                    dispatchDeepLink(deepLink, deliveryId)
                }
            }, 600)
        }
    }

    private fun extractDeepLinkFromIntent(intent: Intent?): String? {
        val data = intent?.data?.toString() ?: return null
        return if (data.startsWith("countdowntodo://")) data else null
    }

    private fun sanitizeDeepLinkIntent(intent: Intent?) {
        intent ?: return
        intent.action = null
        intent.setDataAndType(null, null)
        intent.clipData = null
        intent.replaceExtras(Bundle())
        intent.removeCategory(Intent.CATEGORY_BROWSABLE)
        intent.removeCategory(Intent.CATEGORY_DEFAULT)
    }

    /// 清除所有通知相关的 extras，防止进程恢复时重复处理
    private fun clearNotificationExtras(intent: Intent?) {
        intent ?: return
        intent.removeExtra("pomodoro_resume")
        intent.removeExtra("todo_resume")
        intent.removeExtra("pomodoro_action")
        intent.removeExtra("open_todo_confirm")
        intent.removeExtra("analysis_image_path")
        intent.removeExtra("original_analysis_text")
        intent.removeExtra("open_plan_block")
        intent.removeExtra("plan_block_notif_id")
        intent.removeExtra("plan_block_id")
        intent.removeExtra("todo_id")
        intent.removeExtra("open_habit_center")
        intent.removeExtra("habit_notif_id")
    }

    private fun lastDeliveredDeepLinkId(): String? =
        getSharedPreferences(DEEP_LINK_DELIVERY_PREFS, MODE_PRIVATE)
            .getString(LAST_DELIVERED_DEEP_LINK_ID, null)

    private fun finishDeepLinkDelivery(deliveryId: String?) {
        if (deliveryId == null || pendingDeepLinkId != deliveryId) return
        getSharedPreferences(DEEP_LINK_DELIVERY_PREFS, MODE_PRIVATE)
            .edit().putString(LAST_DELIVERED_DEEP_LINK_ID, deliveryId).commit()
        pendingDeepLink = null
        pendingDeepLinkId = null
    }

    private fun dispatchDeepLink(data: String, deliveryId: String) {
        Log.d(TAG, "🔗 dispatchDeepLink: $data")
        // Keep a copy until Flutter acknowledges the message. When the
        // Activity is resumed from the launcher, the Flutter isolate can be
        // paused for a short window and a one-shot platform message may be
        // delivered too early. Dart can fetch this value on resume.
        pendingDeepLink = data
        pendingDeepLinkId = deliveryId
        val channel = deepLinkChannel
        if (channel != null) {
            channel.invokeMethod("openDeepLink", data, object : MethodChannel.Result {
                override fun success(result: Any?) {
                    finishDeepLinkDelivery(deliveryId)
                }

                override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                    Log.w(TAG, "🔗 Flutter deep link delivery failed: $errorCode")
                }

                override fun notImplemented() {
                    Log.w(TAG, "🔗 Flutter deep link handler is not ready")
                }
            })
            Log.d(TAG, "🔗 Invoked openDeepLink to Flutter")
        } else {
            Log.d(TAG, "🔗 Saved pending deep link")
        }
    }

    private fun handleAnalysisImageFromIntent(intent: Intent?) {
        val path = intent?.getStringExtra("analysis_image_path") ?: return
        Log.d(TAG, "📸 handleAnalysisImageFromIntent: $path")
        // 清除 extra，防止重复处理
        intent.removeExtra("analysis_image_path")
        intent.removeExtra("original_analysis_text")

        if (methodChannel != null) {
            methodChannel?.invokeMethod("viewAnalysisImage", path)
            Log.d(TAG, "📸 Invoked viewAnalysisImage to Flutter with path: $path")
        } else {
            // methodChannel还未初始化，保存待处理状态
            pendingAnalysisImagePath = path
            Log.d(TAG, "📸 Saved pending analysis image path")
        }
    }

    private fun handlePlanBlockFromIntent(intent: Intent?) {
        if (intent?.getBooleanExtra("open_plan_block", false) != true) return
        val notifId = intent.getIntExtra("plan_block_notif_id", -1)
        val planBlockId = intent.getStringExtra("plan_block_id")
        val todoId = intent.getStringExtra("todo_id")
        if (notifId < 0) return
        Log.d(TAG, "📅 handlePlanBlockFromIntent: notifId=$notifId, planBlockId=$planBlockId")
        // 清除 extra，防止重复处理
        intent.removeExtra("open_plan_block")
        intent.removeExtra("plan_block_notif_id")
        intent.removeExtra("plan_block_id")
        intent.removeExtra("todo_id")

        val payload = mutableMapOf<String, Any>("notifId" to notifId)
        if (!planBlockId.isNullOrBlank()) payload["planBlockId"] = planBlockId
        if (!todoId.isNullOrBlank()) payload["todoId"] = todoId

        if (methodChannel != null) {
            methodChannel?.invokeMethod("openPlanBlock", payload)
            Log.d(TAG, "📅 Invoked openPlanBlock to Flutter with payload: $payload")
        } else {
            pendingPlanBlockNotifId = notifId
            pendingPlanBlockId = planBlockId
            pendingPlanBlockTodoId = todoId
            Log.d(TAG, "📅 Saved pending plan block payload: $payload")
        }
    }

    private fun handleOriginalTextFromIntent(intent: Intent?) {
        val text = intent?.getStringExtra("original_analysis_text") ?: return
        val preview = if (text.length > 120) text.take(120) + "..." else text
        Log.d(TAG, "📄 handleOriginalTextFromIntent: $preview")
        // 清除 extra，防止重复处理
        intent.removeExtra("original_analysis_text")

        if (methodChannel != null) {
            methodChannel?.invokeMethod("viewOriginalText", text)
            Log.d(TAG, "📄 Invoked viewOriginalText to Flutter")
        }
    }

    private fun handleTodoConfirmFromIntent(intent: Intent?) {
        val openTodoConfirm = intent?.getBooleanExtra("open_todo_confirm", false) ?: false
        if (!openTodoConfirm) return
        
        Log.d(TAG, "📋 handleTodoConfirmFromIntent: open_todo_confirm=true")
        // 清除 extra，防止重复处理
        intent?.removeExtra("open_todo_confirm")

        if (methodChannel != null) {
            methodChannel?.invokeMethod("openTodoConfirm", null)
            Log.d(TAG, "📋 Invoked openTodoConfirm to Flutter")
        } else {
            // methodChannel还未初始化，保存待处理状态
            pendingTodoConfirm = true
            Log.d(TAG, "📋 Saved pending todo confirm")
        }
    }

    private var pendingShortcut: String? = null
    private var pendingOpenPomodoro: Boolean = false
    private var pendingOpenTodoList: Boolean = false
    private var pendingHabitCenter: Boolean = false
    private var dartReady: Boolean = false

    // savedInstanceState 持久化 key
    companion object {
        private const val STATE_PENDING_POMODORO = "pending_open_pomodoro"
        private const val STATE_PENDING_TODO_LIST = "pending_open_todo_list"
        private const val STATE_PENDING_POMODORO_ACTION = "pending_pomodoro_action"
        private const val STATE_PENDING_TODO_CONFIRM = "pending_todo_confirm"
        private const val STATE_PENDING_ANALYSIS_IMAGE = "pending_analysis_image"
        private const val STATE_PENDING_PLAN_NOTIF_ID = "pending_plan_notif_id"
        private const val STATE_PENDING_PLAN_ID = "pending_plan_id"
        private const val STATE_PENDING_PLAN_TODO_ID = "pending_plan_todo_id"
        private const val STATE_PENDING_SHORTCUT = "pending_shortcut"
        private const val STATE_PENDING_DEEP_LINK = "pending_deep_link"
        private const val STATE_PENDING_DEEP_LINK_ID = "pending_deep_link_id"
        private const val DEEP_LINK_DELIVERY_PREFS = "deep_link_delivery"
        private const val LAST_DELIVERED_DEEP_LINK_ID = "last_delivered_id"
    }

    private fun getInstallationId(): String? =
        Settings.Secure.getString(contentResolver, Settings.Secure.ANDROID_ID)
            ?.takeIf { it.isNotBlank() }

    private fun handleShortcutFromIntent(intent: Intent?) {
        val action = intent?.action ?: return
        if (!action.startsWith("com.math_quiz.ACTION_OPEN_")) return
        
        val shortcutType = when (action) {
            "com.math_quiz.ACTION_OPEN_FINANCE_ENTRY" -> "finance_entry"
            "com.math_quiz.ACTION_OPEN_TODO_ADD" -> "todo_add"
            "com.math_quiz.ACTION_OPEN_JOURNAL" -> "journal"
            "com.math_quiz.ACTION_OPEN_CHALLENGE" -> "challenge"
            "com.math_quiz.ACTION_OPEN_POMODORO" -> "pomodoro"
            "com.math_quiz.ACTION_OPEN_HABITS" -> "habits"
            "com.math_quiz.ACTION_OPEN_SETTINGS" -> "settings"
            "com.math_quiz.ACTION_OPEN_SCHEDULE" -> "schedule"
            "com.math_quiz.ACTION_OPEN_BAND" -> "band"
            else -> return
        }
        Log.d(TAG, "⚡ handleShortcutFromIntent: $shortcutType")
        // 清除 action，防止重复处理
        intent.action = null

        if (methodChannel != null) {
            methodChannel?.invokeMethod("openShortcut", shortcutType)
            Log.d(TAG, "⚡ Invoked openShortcut with type: $shortcutType")
        } else {
            pendingShortcut = shortcutType
            Log.d(TAG, "⚡ Saved pending shortcut: $shortcutType")
        }
    }

    /// 统一处理所有通知栏 extras，与 deep link 互不干扰。
    /// 每个 handler 内部会自行清除已处理的 extra（removeExtra），
    /// 并通过 dartReady 标志决定立即发送还是暂存到 pending 队列。
    private fun processNotificationExtras(intent: Intent?) {
        handlePomodoroResumeFromIntent(intent)
        handleTodoResumeFromIntent(intent)
        handlePomodoroActionFromIntent(intent)
        handleTodoConfirmFromIntent(intent)
        handleAnalysisImageFromIntent(intent)
        handleOriginalTextFromIntent(intent)
        handlePlanBlockFromIntent(intent)
        handleHabitCenterFromIntent(intent)
    }

    /// 习惯目标提醒 (notifId 42001-49999)：点击打开习惯中心
    private fun handleHabitCenterFromIntent(intent: Intent?) {
        if (intent?.getBooleanExtra("open_habit_center", false) != true) return
        Log.d(TAG, "🎯 handleHabitCenterFromIntent")
        intent.removeExtra("open_habit_center")
        intent.removeExtra("habit_notif_id")

        if (dartReady) {
            methodChannel?.invokeMethod("openHabitCenter", null)
            Log.d(TAG, "🎯 Invoked openHabitCenter to Flutter")
        } else {
            pendingHabitCenter = true
            Log.d(TAG, "🎯 Saved pending openHabitCenter")
        }
    }

    private fun handlePomodoroResumeFromIntent(intent: Intent?) {
        if (intent?.getBooleanExtra("pomodoro_resume", false) != true) return
        Log.d(TAG, "🍅 handlePomodoroResumeFromIntent")
        intent.removeExtra("pomodoro_resume")

        if (dartReady) {
            methodChannel?.invokeMethod("openPomodoro", null)
            Log.d(TAG, "🍅 Invoked openPomodoro to Flutter")
        } else {
            pendingOpenPomodoro = true
            Log.d(TAG, "🍅 Saved pending openPomodoro (dartReady=false)")
        }
    }

    private fun handleTodoResumeFromIntent(intent: Intent?) {
        if (intent?.getBooleanExtra("todo_resume", false) != true) return
        Log.d(TAG, "📋 handleTodoResumeFromIntent")
        intent.removeExtra("todo_resume")

        if (dartReady) {
            methodChannel?.invokeMethod("openTodoList", null)
            Log.d(TAG, "📋 Invoked openTodoList to Flutter")
        } else {
            pendingOpenTodoList = true
            Log.d(TAG, "📋 Saved pending openTodoList")
        }
    }

    /// Dart 侧通知 channel 已就绪，flush 所有待处理的通知事件
    private fun flushPendingNotificationEvents() {
        if (pendingOpenPomodoro) {
            Log.d(TAG, "🍅 Flushing pending openPomodoro")
            methodChannel?.invokeMethod("openPomodoro", null)
            pendingOpenPomodoro = false
        }
        if (pendingOpenTodoList) {
            Log.d(TAG, "📋 Flushing pending openTodoList")
            methodChannel?.invokeMethod("openTodoList", null)
            pendingOpenTodoList = false
        }
        if (pendingHabitCenter) {
            Log.d(TAG, "🎯 Flushing pending openHabitCenter")
            methodChannel?.invokeMethod("openHabitCenter", null)
            pendingHabitCenter = false
        }
        pendingPomodoroAction?.let { action ->
            Log.d(TAG, "🍅 Flushing pending pomodoroAction: $action")
            notifyFlutterPomodoroAction(action)
            pendingPomodoroAction = null
        }
    }

    private fun handlePomodoroActionFromIntent(intent: Intent?) {
        val action = intent?.getStringExtra("pomodoro_action") ?: return
        Log.d(TAG, "🍅 handlePomodoroActionFromIntent: $action")
        intent.removeExtra("pomodoro_action")

        if (dartReady) {
            notifyFlutterPomodoroAction(action)
        } else {
            pendingPomodoroAction = action
            Log.d(TAG, "🍅 Saved pending action: $action (dartReady=false)")
        }
    }

    private fun notifyFlutterPomodoroAction(action: String) {
        when (action) {
            "com.math_quiz.POMODORO_FINISH_EARLY" -> {
                methodChannel?.invokeMethod("pomodoroFinishEarly", null)
                Log.d(TAG, "🍅 Invoked pomodoroFinishEarly to Flutter")
            }
            "com.math_quiz.POMODORO_ABANDON" -> {
                methodChannel?.invokeMethod("pomodoroAbandon", null)
                Log.d(TAG, "🍅 Invoked pomodoroAbandon to Flutter")
            }
        }
    }

    private fun saveImageToGallery(path: String, result: MethodChannel.Result) {
        try {
            val source = File(path)
            if (!source.exists()) {
                result.error("FILE_NOT_FOUND", "Image file does not exist", path)
                return
            }

            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, source.name)
                put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    put(
                        MediaStore.Images.Media.RELATIVE_PATH,
                        "${Environment.DIRECTORY_PICTURES}/CountDownTodo"
                    )
                    put(MediaStore.Images.Media.IS_PENDING, 1)
                }
            }

            val resolver = contentResolver
            val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
            if (uri == null) {
                result.error("INSERT_FAILED", "Failed to create gallery item", null)
                return
            }

            resolver.openOutputStream(uri)?.use { output ->
                FileInputStream(source).use { input ->
                    input.copyTo(output)
                }
            } ?: run {
                result.error("OPEN_FAILED", "Failed to open gallery output stream", null)
                return
            }

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                values.clear()
                values.put(MediaStore.Images.Media.IS_PENDING, 0)
                resolver.update(uri, values, null, null)
            }

            result.success(uri.toString())
        } catch (e: Exception) {
            Log.e(TAG, "saveImageToGallery failed", e)
            result.error("SAVE_FAILED", e.message, null)
        }
    }

    override fun onDestroy() {
        window.decorView.removeCallbacks(restoreWindowAfterResizeRunnable)
        window.decorView.removeCallbacks(releaseHighRefreshRatePreferenceRunnable)
        val pendingLocalNetworkResults = pendingLocalNetworkPermissionResults.toList()
        pendingLocalNetworkPermissionResults.clear()
        pendingLocalNetworkResults.forEach { it.success(false) }
        bandPlugin?.dispose()
        bandPlugin = null
        powerSaveModeManager?.dispose()
        powerSaveModeManager = null
        super.onDestroy()
        minorModeManager?.dispose()
        minorModeManager = null
        // 移除监听器，防止内存泄漏
        Shizuku.removeRequestPermissionResultListener(this)
        Shizuku.removeBinderReceivedListener(this)
        Shizuku.removeBinderDeadListener(this)

        // 注销广播接收器并清空 channel，防内存泄漏
        unregisterReceiver(todoActionReceiver)
        unregisterReceiver(countdownReminderEventReceiver)
        unregisterReceiver(pomodoroActionReceiver)
        notificationExecutor.shutdownNow()
        lastNotificationFingerprint.clear()
        largeIconCache.clear()
        methodChannel = null
        deepLinkChannel = null
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (minorModeManager?.onActivityResult(requestCode, resultCode, data) == true) {
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    // Shizuku 服务成功连接的回调
    override fun onBinderReceived() {
        Log.i(TAG, "Shizuku Binder Received: Connected successfully!")
    }

    // Shizuku 服务断开的回调
    override fun onBinderDead() {
        Log.w(TAG, "Shizuku Binder Dead: Connection lost!")
    }

    // 接收 Shizuku 授权弹窗的结果
    override fun onRequestPermissionResult(requestCode: Int, grantResult: Int) {
        if (requestCode == 1001) {
            if (grantResult == PackageManager.PERMISSION_GRANTED) {
                Log.i(TAG, "Shizuku permission granted!")
            } else {
                Log.w(TAG, "Shizuku permission denied by user!")
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == CALENDAR_PERMISSION_REQUEST) {
            val granted = grantResults.isNotEmpty() &&
                grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            val pendingResults = pendingCalendarPermissionResults.toList()
            pendingCalendarPermissionResults.clear()
            pendingResults.forEach { it.success(granted) }
        } else if (requestCode == CALENDAR_READ_PERMISSION_REQUEST) {
            val granted = grantResults.isNotEmpty() &&
                grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            val pendingResults = pendingCalendarReadPermissionResults.toList()
            pendingCalendarReadPermissionResults.clear()
            pendingResults.forEach { it.success(granted) }
        } else if (requestCode == LOCAL_NETWORK_PERMISSION_REQUEST) {
            val granted = grantResults.isNotEmpty() &&
                grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            val pendingResults = pendingLocalNetworkPermissionResults.toList()
            pendingLocalNetworkPermissionResults.clear()
            pendingResults.forEach { it.success(granted) }
        }
    }

    /**
     * Android 17 only enforces ACCESS_LOCAL_NETWORK for apps targeting API 37.
     * Older target versions retain the INTERNET-based compatibility grant, so
     * they must not show a new permission prompt.
     */
    private fun isLocalNetworkPermissionEnforced(): Boolean =
        Build.VERSION.SDK_INT >= 37 && applicationInfo.targetSdkVersion >= 37

    private fun hasLocalNetworkPermission(): Boolean {
        if (!isLocalNetworkPermissionEnforced()) return true
        return ContextCompat.checkSelfPermission(
            this,
            ACCESS_LOCAL_NETWORK_PERMISSION
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun requestLocalNetworkPermission(result: MethodChannel.Result) {
        if (!isLocalNetworkPermissionEnforced() || hasLocalNetworkPermission()) {
            result.success(true)
            return
        }

        val shouldStartRequest = pendingLocalNetworkPermissionResults.isEmpty()
        pendingLocalNetworkPermissionResults.add(result)
        if (!shouldStartRequest) return

        ActivityCompat.requestPermissions(
            this,
            arrayOf(ACCESS_LOCAL_NETWORK_PERMISSION),
            LOCAL_NETWORK_PERMISSION_REQUEST
        )
    }

    private fun requestCalendarPermission(result: MethodChannel.Result) {
        if (hasCalendarPermission()) {
            result.success(true)
            return
        }

        val shouldStartRequest = pendingCalendarPermissionResults.isEmpty()
        pendingCalendarPermissionResults.add(result)
        if (!shouldStartRequest) return

        ActivityCompat.requestPermissions(
            this,
            arrayOf(
                Manifest.permission.READ_CALENDAR,
                Manifest.permission.WRITE_CALENDAR
            ),
            CALENDAR_PERMISSION_REQUEST
        )
    }

    // Separate from the existing calendar-export flow: presenting a system
    // event must never request WRITE_CALENDAR.
    private fun requestCalendarReadPermission(result: MethodChannel.Result) {
        if (hasCalendarReadPermission()) {
            result.success(true)
            return
        }

        val shouldStartRequest = pendingCalendarReadPermissionResults.isEmpty()
        pendingCalendarReadPermissionResults.add(result)
        if (!shouldStartRequest) return

        ActivityCompat.requestPermissions(
            this,
            arrayOf(Manifest.permission.READ_CALENDAR),
            CALENDAR_READ_PERMISSION_REQUEST
        )
    }

    private fun hasCalendarReadPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.READ_CALENDAR
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun hasCalendarPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.READ_CALENDAR
        ) == PackageManager.PERMISSION_GRANTED &&
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.WRITE_CALENDAR
            ) == PackageManager.PERMISSION_GRANTED
    }

    private fun getWritableCalendars(): List<Map<String, Any?>> {
        val calendars = mutableListOf<Map<String, Any?>>()
        val projection = arrayOf(
            CalendarContract.Calendars._ID,
            CalendarContract.Calendars.CALENDAR_DISPLAY_NAME,
            CalendarContract.Calendars.ACCOUNT_NAME,
            CalendarContract.Calendars.IS_PRIMARY,
            CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL,
            CalendarContract.Calendars.VISIBLE,
            CalendarContract.Calendars.SYNC_EVENTS
        )

        contentResolver.query(
            CalendarContract.Calendars.CONTENT_URI,
            projection,
            null,
            null,
            "${CalendarContract.Calendars.IS_PRIMARY} DESC, ${CalendarContract.Calendars._ID} ASC"
        )?.use { cursor ->
            while (cursor.moveToNext()) {
                val accessLevel = cursor.getInt(4)
                calendars.add(
                    mapOf(
                        "id" to cursor.getLong(0),
                        "name" to (cursor.getString(1) ?: "日历"),
                        "account" to (cursor.getString(2) ?: ""),
                        "primary" to (cursor.getInt(3) == 1),
                        "accessLevel" to accessLevel,
                        "visible" to (cursor.getInt(5) == 1),
                        "syncEvents" to (cursor.getInt(6) == 1),
                        "writable" to (accessLevel >= 500)
                    )
                )
            }
        }

        calendars.sortWith(
            compareByDescending<Map<String, Any?>> { (it["writable"] as? Boolean) == true }
                .thenByDescending { (it["primary"] as? Boolean) == true }
                .thenByDescending { (it["visible"] as? Boolean) == true }
                .thenBy { (it["id"] as? Number)?.toLong() ?: Long.MAX_VALUE }
        )
        return calendars
    }

    private fun findDefaultWritableCalendarId(): Long? {
        return (getWritableCalendars().firstOrNull()?.get("id") as? Number)?.toLong()
    }

    private fun getReadableCalendars(): List<Map<String, Any?>> {
        val calendars = mutableListOf<Map<String, Any?>>()
        val projection = arrayOf(
            CalendarContract.Calendars._ID,
            CalendarContract.Calendars.CALENDAR_DISPLAY_NAME,
            CalendarContract.Calendars.ACCOUNT_NAME,
            CalendarContract.Calendars.CALENDAR_COLOR,
            CalendarContract.Calendars.IS_PRIMARY
        )
        contentResolver.query(
            CalendarContract.Calendars.CONTENT_URI,
            projection,
            "${CalendarContract.Calendars.VISIBLE} = 1",
            null,
            "${CalendarContract.Calendars.IS_PRIMARY} DESC, ${CalendarContract.Calendars._ID} ASC"
        )?.use { cursor ->
            while (cursor.moveToNext()) {
                calendars.add(
                    mapOf(
                        "id" to cursor.getLong(0),
                        "name" to (cursor.getString(1) ?: "日历"),
                        "account" to (cursor.getString(2) ?: ""),
                        "color" to cursor.getInt(3),
                        "primary" to (cursor.getInt(4) == 1)
                    )
                )
            }
        }
        return calendars
    }

    private fun readDeviceCalendarEvents(
        startMs: Long,
        endMs: Long
    ): List<Map<String, Any?>> {
        if (endMs < startMs) return emptyList()
        val readableIds = getReadableCalendars()
            .mapNotNull { (it["id"] as? Number)?.toLong() }
            .toSet()
        if (readableIds.isEmpty()) return emptyList()

        val (queryStartMs, queryEndMs) = DeviceCalendarAllDayNormalizer.expandedQueryWindow(
            startMs,
            endMs
        )
        val uriBuilder = CalendarContract.Instances.CONTENT_URI.buildUpon()
        ContentUris.appendId(uriBuilder, queryStartMs)
        ContentUris.appendId(uriBuilder, queryEndMs)
        val projection = arrayOf(
            CalendarContract.Instances.EVENT_ID,
            CalendarContract.Instances.CALENDAR_ID,
            CalendarContract.Instances.TITLE,
            CalendarContract.Instances.BEGIN,
            CalendarContract.Instances.END,
            CalendarContract.Instances.ALL_DAY,
            CalendarContract.Instances.EVENT_LOCATION,
            CalendarContract.Instances.DISPLAY_COLOR
        )
        val events = mutableListOf<Map<String, Any?>>()
        contentResolver.query(
            uriBuilder.build(),
            projection,
            null,
            null,
            "${CalendarContract.Instances.BEGIN} ASC"
        )?.use { cursor ->
            while (cursor.moveToNext()) {
                val calendarId = cursor.getLong(1)
                if (!readableIds.contains(calendarId)) continue
                val begin = cursor.getLong(3)
                val end = cursor.getLong(4)
                if (end < begin) continue
                val allDay = cursor.getInt(5) == 1
                val (normalizedStart, normalizedEnd) =
                    DeviceCalendarAllDayNormalizer.normalizeEventRange(begin, end, allDay)
                if (!DeviceCalendarAllDayNormalizer.overlapsQueryRange(
                        normalizedStart,
                        normalizedEnd,
                        startMs,
                        endMs
                    )
                ) {
                    continue
                }
                val eventId = cursor.getLong(0)
                events.add(
                    mapOf(
                        // One recurring EVENT_ID can represent many instances.
                        "id" to "${eventId}_${begin}",
                        "calendarId" to calendarId,
                        "title" to (cursor.getString(2) ?: "未命名日程"),
                        "startMs" to normalizedStart,
                        "endMs" to normalizedEnd,
                        "allDay" to allDay,
                        "location" to (cursor.getString(6) ?: ""),
                        "color" to cursor.getInt(7)
                    )
                )
            }
        }
        return events
    }

    private fun clearCalendarEvents(calendarId: Long?): Int {
        var cleared = 0
        val eventIds = linkedSetOf<Long>()
        val extSelection =
            "${CalendarContract.ExtendedProperties.NAME} = ? AND ${CalendarContract.ExtendedProperties.VALUE} = ?"
        val extArgs = arrayOf(CALENDAR_EXT_NAME, CALENDAR_EXT_VALUE)

        contentResolver.query(
            CalendarContract.ExtendedProperties.CONTENT_URI,
            arrayOf(CalendarContract.ExtendedProperties.EVENT_ID),
            extSelection,
            extArgs,
            null
        )?.use { cursor ->
            while (cursor.moveToNext()) {
                eventIds.add(cursor.getLong(0))
            }
        }

        for (eventId in eventIds) {
            val selection: String
            val args: Array<String>
            if (calendarId != null) {
                selection =
                    "${CalendarContract.Events._ID} = ? AND ${CalendarContract.Events.CALENDAR_ID} = ?"
                args = arrayOf(eventId.toString(), calendarId.toString())
            } else {
                selection = "${CalendarContract.Events._ID} = ?"
                args = arrayOf(eventId.toString())
            }
            cleared += contentResolver.delete(
                CalendarContract.Events.CONTENT_URI,
                selection,
                args
            )
        }

        val fallbackSelection: String
        val fallbackArgs: Array<String>
        if (calendarId != null) {
            fallbackSelection =
                "${CalendarContract.Events.CALENDAR_ID} = ? AND ${CalendarContract.Events.DESCRIPTION} LIKE ?"
            fallbackArgs = arrayOf(calendarId.toString(), "%$CALENDAR_APP_MARKER%")
        } else {
            fallbackSelection = "${CalendarContract.Events.DESCRIPTION} LIKE ?"
            fallbackArgs = arrayOf("%$CALENDAR_APP_MARKER%")
        }
        cleared += contentResolver.delete(
            CalendarContract.Events.CONTENT_URI,
            fallbackSelection,
            fallbackArgs
        )

        return cleared
    }

    private fun syncCalendarEvents(
        calendarId: Long,
        events: List<*>?,
        clearFirst: Boolean
    ): Map<String, Any> {
        var cleared = 0
        var inserted = 0
        var failed = 0
        val eventIds = mutableListOf<Map<String, Any>>()

        if (clearFirst) {
            cleared = clearCalendarEvents(calendarId)
        }

        val timezone = TimeZone.getDefault().id
        for (raw in events.orEmpty()) {
            val event = raw as? Map<*, *>
            if (event == null) {
                failed++
                continue
            }

            try {
                val title = event["title"]?.toString()?.takeIf { it.isNotBlank() } ?: "未命名"
                val sourceId = event["sourceId"]?.toString()?.takeIf { it.isNotBlank() }
                val sourceType = event["sourceType"]?.toString() ?: "unknown"
                val typeLabel = when (sourceType) {
                    "todo" -> "待办"
                    "course" -> "课程"
                    "countdown" -> "倒数日"
                    "planBlock" -> "规划"
                    else -> "事项"
                }
                val startMs = (event["startMs"] as? Number)?.toLong()
                    ?: throw IllegalArgumentException("startMs is required")
                val endMs = ((event["endMs"] as? Number)?.toLong() ?: (startMs + 30 * 60 * 1000))
                    .coerceAtLeast(startMs + 60 * 1000)
                val allDay = event["allDay"] as? Boolean ?: false
                val location = event["location"]?.toString()?.takeIf { it.isNotBlank() }
                val userDescription =
                    event["description"]?.toString()?.takeIf { it.isNotBlank() }
                val marker = "来源：$CALENDAR_APP_MARKER · $typeLabel"
                val description = when {
                    userDescription.isNullOrBlank() -> marker
                    else -> "$userDescription\n\n$marker"
                }

                val values = ContentValues().apply {
                    put(CalendarContract.Events.CALENDAR_ID, calendarId)
                    put(CalendarContract.Events.TITLE, title)
                    put(CalendarContract.Events.DTSTART, startMs)
                    put(CalendarContract.Events.DTEND, endMs)
                    put(CalendarContract.Events.EVENT_TIMEZONE, if (allDay) "UTC" else timezone)
                    put(CalendarContract.Events.ALL_DAY, if (allDay) 1 else 0)
                    put(CalendarContract.Events.DESCRIPTION, description)
                    location?.let { put(CalendarContract.Events.EVENT_LOCATION, it) }
                }

                val uri: Uri? = contentResolver.insert(CalendarContract.Events.CONTENT_URI, values)
                val eventId = uri?.lastPathSegment?.toLongOrNull()
                if (eventId == null) {
                    failed++
                    continue
                }

                val extValues = ContentValues().apply {
                    put(CalendarContract.ExtendedProperties.EVENT_ID, eventId)
                    put(CalendarContract.ExtendedProperties.NAME, CALENDAR_EXT_NAME)
                    put(CalendarContract.ExtendedProperties.VALUE, CALENDAR_EXT_VALUE)
                }
                runCatching {
                    contentResolver.insert(
                        CalendarContract.ExtendedProperties.CONTENT_URI,
                        extValues
                    )
                }
                if (sourceId != null) {
                    runCatching {
                        contentResolver.insert(
                            CalendarContract.ExtendedProperties.CONTENT_URI,
                            ContentValues().apply {
                                put(CalendarContract.ExtendedProperties.EVENT_ID, eventId)
                                put(CalendarContract.ExtendedProperties.NAME, CALENDAR_SOURCE_ID_EXT_NAME)
                                put(CalendarContract.ExtendedProperties.VALUE, sourceId)
                            }
                        )
                    }
                    runCatching {
                        contentResolver.insert(
                            CalendarContract.ExtendedProperties.CONTENT_URI,
                            ContentValues().apply {
                                put(CalendarContract.ExtendedProperties.EVENT_ID, eventId)
                                put(CalendarContract.ExtendedProperties.NAME, CALENDAR_SOURCE_TYPE_EXT_NAME)
                                put(CalendarContract.ExtendedProperties.VALUE, sourceType)
                            }
                        )
                    }
                    eventIds.add(
                        mapOf(
                            "sourceId" to sourceId,
                            "sourceType" to sourceType,
                            "eventId" to eventId
                        )
                    )
                }
                inserted++
            } catch (e: Exception) {
                Log.e(TAG, "Failed to insert calendar event", e)
                failed++
            }
        }

        return mapOf(
            "inserted" to inserted,
            "cleared" to cleared,
            "failed" to failed,
            "eventIds" to eventIds
        )
    }

    // 🚀 新增：一键将小部件固定到桌面的方法 (Android 8.0+)
    private fun addWidgetToHome(): Boolean {
        val appWidgetManager = AppWidgetManager.getInstance(this)
        val myWidget = ComponentName(this, TodoWidgetProvider::class.java)

        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            if (appWidgetManager.isRequestPinAppWidgetSupported) {
                // 创建成功添加后的回调 PendingIntent
                val successCallback = PendingIntent.getActivity(
                    this,
                    0,
                    Intent(this, MainActivity::class.java),
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
                appWidgetManager.requestPinAppWidget(myWidget, null, successCallback)
                true
            } else {
                false // 桌面启动器不支持
            }
        } else {
            false // Android 版本低于 8.0
        }
    }

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        createNotificationChannel()

        // 独立的未成年人模式桥接模块：MainActivity 只负责注册入口。
        minorModeManager = MinorModeManager(this).also { manager ->
            manager.register(flutterEngine)
        }
        powerSaveModeManager = AndroidPowerSaveModeManager(this) { enabled ->
            if (enabled) {
                window.decorView.removeCallbacks(releaseHighRefreshRatePreferenceRunnable)
                releaseHighRefreshRatePreference()
            }
        }.also { manager ->
            manager.register(flutterEngine)
        }

        // 赋值给全局变量
        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        deepLinkChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DEEP_LINK_CHANNEL)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            DEVICE_CALENDAR_READ_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "checkPermission" -> result.success(hasCalendarReadPermission())
                "requestPermission" -> requestCalendarReadPermission(result)
                "getSources" -> {
                    if (!hasCalendarReadPermission()) {
                        result.error("NO_PERMISSION", "Calendar read permission is not granted", null)
                    } else {
                        result.success(getReadableCalendars())
                    }
                }
                "readEvents" -> {
                    if (!hasCalendarReadPermission()) {
                        result.error("NO_PERMISSION", "Calendar read permission is not granted", null)
                    } else {
                        val args = call.arguments as? Map<*, *>
                        val startMs = (args?.get("startMs") as? Number)?.toLong()
                        val endMs = (args?.get("endMs") as? Number)?.toLong()
                        if (startMs == null || endMs == null || endMs < startMs) {
                            result.error("INVALID_ARGS", "A valid startMs/endMs range is required", null)
                        } else {
                            result.success(readDeviceCalendarEvents(startMs, endMs))
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            DEVICE_IDENTITY_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getInstallationId" -> try {
                    result.success(getInstallationId())
                } catch (error: Exception) {
                    result.error(
                        "INSTALLATION_ID_UNAVAILABLE",
                        error.message ?: "Unable to read installation identity",
                        null
                    )
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            DEVICE_CONTEXT_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getLocation" -> readDeviceLocationForAi(result)
                else -> result.notImplemented()
            }
        }
        deepLinkChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialDeepLink" -> {
                    val deepLink = pendingDeepLink
                    val deliveryId = pendingDeepLinkId
                    result.success(deepLink)
                    if (deepLink != null) finishDeepLinkDelivery(deliveryId)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            STRICT_FOCUS_HAPTICS_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    vibrateStrictFocusStart()
                    result.success(null)
                }
                "pause" -> {
                    vibrateStrictFocusPause()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            APP_UPDATE_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getInstalledApkPath" -> {
                    // The Flutter process can read its own base.apk. Returning
                    // the path lets the Dart delta applier use the exact
                    // signed APK currently installed on this device.
                    result.success(applicationInfo.sourceDir)
                }
                "getApkVersionName" -> {
                    val path = call.argument<String>("path")?.trim()
                    if (path.isNullOrEmpty()) {
                        result.error("INVALID_APK_PATH", "APK path is empty", null)
                    } else {
                        result.success(readApkVersionName(path))
                    }
                }
                "isWifiConnected" -> {
                    val connectivityManager =
                        getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
                    val network = connectivityManager.activeNetwork
                    val capabilities = network?.let {
                        connectivityManager.getNetworkCapabilities(it)
                    }
                    result.success(
                        capabilities?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)
                            == true
                    )
                }
                "setAutoDownloadOnWifi" -> {
                    val enabled = call.arguments as? Boolean ?: true
                    getSharedPreferences(
                        "FlutterSharedPreferences",
                        Context.MODE_PRIVATE
                    ).edit()
                        .putBoolean("flutter.auto_download_updates_on_wifi", enabled)
                        .apply()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        // 处理待处理的番茄钟动作
        pendingPomodoroAction?.let { action ->
            Log.d(TAG, "🍅 Processing pending action: $action")
            notifyFlutterPomodoroAction(action)
            pendingPomodoroAction = null
        }

        // 处理待处理的待办确认动作
        if (pendingTodoConfirm) {
            Log.d(TAG, "📋 Processing pending todo confirm")
            methodChannel?.invokeMethod("openTodoConfirm", null)
            pendingTodoConfirm = false
        }

        // 处理待处理的图片查看动作
        pendingAnalysisImagePath?.let { path ->
            Log.d(TAG, "📸 Processing pending analysis image: $path")
            methodChannel?.invokeMethod("viewAnalysisImage", path)
            pendingAnalysisImagePath = null
        }

        // 处理待处理的规划块通知
        pendingPlanBlockNotifId?.let { notifId ->
            Log.d(TAG, "📅 Processing pending plan block notifId: $notifId")
            val payload = mutableMapOf<String, Any>("notifId" to notifId)
            pendingPlanBlockId?.let { payload["planBlockId"] = it }
            pendingPlanBlockTodoId?.let { payload["todoId"] = it }
            methodChannel?.invokeMethod("openPlanBlock", payload)
            pendingPlanBlockNotifId = null
            pendingPlanBlockId = null
            pendingPlanBlockTodoId = null
        }

        // 处理待处理的 Shortcut 导航
        pendingShortcut?.let { shortcutType ->
            Log.d(TAG, "⚡ Processing pending shortcut: $shortcutType")
            methodChannel?.invokeMethod("openShortcut", shortcutType)
            pendingShortcut = null
        }

        // openPomodoro/openTodoList 的 pending 由 notificationDartReady 触发 flush，
        // 不在这里立即 flush，防止 Dart 侧 handler 尚未就绪时丢失事件。

        methodChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "notificationDartReady" -> {
                    Log.d(TAG, "📋 Dart side ready, flushing pending events")
                    dartReady = true
                    flushPendingNotificationEvents()
                    result.success(null)
                }
                "getWindowRenderingInfo" -> {
                    result.success(
                        windowRenderingInfo(
                            findViewById(FlutterActivity.FLUTTER_VIEW_ID)
                        )
                    )
                }
                "showOngoingNotification" -> {
                    val args = call.arguments as? Map<String, Any>
                    if (args != null) {
                        val type = args["type"] as? String
                        if (SystemDoNotDisturbManager.shouldSuppressNotification(
                                this@MainActivity,
                                type,
                                0
                            )
                        ) {
                            result.success(null)
                            return@setMethodCallHandler
                        }
                        when (type) {
                            "quiz" -> updateQuizNotification(args)
                            "course" -> updateCourseNotification(args)
                            "upcoming_todo" -> updateUpcomingTodoNotification(args)
                            "special_todo" -> updateSpecialTodoNotification(args)
                            "countdown" -> {
                                result.success(updateCountdownNotification(args))
                                return@setMethodCallHandler
                            }
                            "pomodoro" -> updatePomodoroNotification(args)
                            "pomodoro_end" -> sendPomodoroEndAlert(args)
                            "todo_recognize_progress" -> updateTodoRecognizeProgressNotification(args)
                            "todo_recognize_success" -> updateTodoRecognizeSuccessNotification(args)
                            "todo_recognize_failed" -> updateTodoRecognizeFailedNotification(args)
                            "update_found" -> updateUpdateNotification(args)
                            else -> updateTodoNotification(args)
                        }
                        result.success(null)
                    } else result.error("INVALID_ARGS", "Arguments were null", null)
                }

                "cancelNotification" -> {
                    val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                    nm.cancel(NOTIFICATION_ID)
                    nm.cancel(COURSE_NOTIFICATION_ID)          // 📚 清除课程独立通知
                    nm.cancel(POMODORO_NOTIFICATION_ID)        // 🍅 清除番茄钟独立通知
                    nm.cancel(SPECIAL_TODO_NOTIFICATION_ID)   // 🚴 清除特殊待办独立通知
                    nm.cancel(UPDATE_NOTIFICATION_ID)         // 🚀 清除版本更新通知
                    result.success(null)
                }

                "cancelTodoRecognizeNotification" -> {
                    val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                    nm.cancel(TODO_RECOGNIZE_NOTIFICATION_ID)
                    lastNotificationFingerprint.remove(TODO_RECOGNIZE_NOTIFICATION_ID)
                    result.success(null)
                }

                "cancelSpecialTodoNotification" -> {
                    val args = call.arguments as? Map<String, Any>
                    val notifId = (args?.get("notificationId") as? Number)?.toInt()
                    if (notifId != null) {
                        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                        nm.cancel(notifId)
                        lastNotificationFingerprint.remove(notifId)
                    }
                    result.success(null)
                }

                "getPendingCompletedCountdowns" -> {
                    result.success(
                        CountdownReminderStore.getPendingCompletedIds(this@MainActivity)
                    )
                }

                "acknowledgeCompletedCountdowns" -> {
                    val args = call.arguments as? Map<*, *>
                    val ids = (args?.get("ids") as? List<*>)
                        ?.mapNotNull { it?.toString() }
                        ?: emptyList()
                    CountdownReminderStore.acknowledgeCompletedIds(this@MainActivity, ids)
                    result.success(true)
                }

                "markCountdownDismissed" -> {
                    val args = call.arguments as? Map<*, *>
                    val countdownId = args?.get("countdownId")?.toString()
                    val notifId = (args?.get("notificationId") as? Number)?.toInt() ?: -1
                    val dateStr = CountdownReminderStore.normalizeDateStr(
                        args?.get("dateStr")?.toString()
                    )
                    CountdownReminderStore.markDismissed(
                        context = this@MainActivity,
                        countdownId = countdownId,
                        notifId = notifId,
                        dateStr = dateStr
                    )
                    if (notifId != -1) {
                        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                        nm.cancel(notifId)
                        lastNotificationFingerprint.remove(notifId)
                    }
                    result.success(true)
                }

                "clearCountdownReminderState" -> {
                    val args = call.arguments as? Map<*, *>
                    val countdownId = args?.get("countdownId")?.toString().orEmpty()
                    val notifId = (args?.get("notificationId") as? Number)?.toInt()
                    if (countdownId.isNotBlank()) {
                        CountdownReminderStore.clearStateForCountdown(
                            this@MainActivity,
                            countdownId
                        )
                    }
                    if (notifId != null) {
                        lastNotificationFingerprint.remove(notifId)
                    }
                    result.success(true)
                }

                "saveImageToGallery" -> {
                    val path = (call.arguments as? Map<String, Any>)?.get("path") as? String
                    if (path.isNullOrBlank()) {
                        result.error("INVALID_ARGS", "path is required", null)
                    } else {
                        saveImageToGallery(path, result)
                    }
                }

                // 🚀 响应 Flutter 的添加小部件请求
                "requestPinWidget" -> {
                    val success = addWidgetToHome()
                    result.success(success)
                }

                // 让 Flutter 端可以请求 Shizuku 授权
                "requestShizukuPermission" -> {
                    if (Shizuku.pingBinder()) {
                        if (Shizuku.checkSelfPermission() != PackageManager.PERMISSION_GRANTED) {
                            Shizuku.requestPermission(1001)
                            result.success(true) // 已发起请求
                        } else {
                            result.success(true) // 已经有权限了
                        }
                    } else {
                        Log.e(TAG, "requestShizukuPermission: pingBinder returned false.")
                        result.success(false) // Shizuku 服务未运行或包可见性限制
                    }
                }

                // 处理 Flutter 的检测请求
                "checkIslandSupport" -> {
                    try {
                        val isSupported = isHyperFocusSupported(this@MainActivity)
                        result.success(isSupported)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }

                // 跳转到忽略电池优化设置页
                "openBatteryOptimizationSettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }

                // 检查 Android 16 实时通知权限
                "checkLiveUpdatesPermission" -> {
                    if (Build.VERSION.SDK_INT >= 36) {
                        try {
                            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                            val canPost = nm.javaClass.getMethod("canPostPromotedNotifications").invoke(nm) as Boolean
                            result.success(canPost)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    } else {
                        result.success(true) // 旧版本默认 true
                    }
                }

                // 跳转 Android 16 实时通知设置页
                "openLiveUpdatesSettings" -> {
                    if (Build.VERSION.SDK_INT >= 36) {
                        try {
                            val intent = Intent("android.settings.APP_NOTIFICATION_PROMOTION_SETTINGS").apply {
                                putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    } else {
                        result.success(false)
                    }
                }

                // ── 保活：调度提醒 Alarm ──────────────────────────────────
                /**
                 * Flutter 端调用示例：
                 * await _channel.invokeMethod('scheduleReminders', {
                 * 'remindersJson': '[{"triggerAtMs":1234567890000,"title":"上课啦","text":"数学","notifId":30001}]'
                 * });
                 * 此方法将 JSON 写入 SharedPreferences，然后启动 ReminderService 注册 Alarm。
                 */
                "scheduleReminders" -> {
                    val args = call.arguments as? Map<String, Any>
                    val newJson = args?.get("remindersJson") as? String ?: "[]"
                    val clearFirst = args?.get("clearFirst") as? Boolean ?: true
                    val forceReschedule =
                        args?.get("forceReschedule") as? Boolean ?: false
                    val prefs = getSharedPreferences(ReminderService.PREFS_NAME, MODE_PRIVATE)

                    val existingJson = prefs.getString(ReminderService.KEY_REMINDERS, "[]") ?: "[]"
                    if (!AndroidEnergyPolicy.shouldRescheduleReminderSchedule(
                            existingJson = existingJson,
                            incomingJson = newJson,
                            clearFirst = clearFirst,
                            forceReschedule = forceReschedule
                        )
                    ) {
                        Log.d(TAG, "Skip unchanged reminder schedule")
                        result.success(true)
                        return@setMethodCallHandler
                    }
                    val existing = KJSONArray(existingJson)
                    val incoming = KJSONArray(newJson)
                    val incomingIds = mutableSetOf<Int>()
                    for (i in 0 until incoming.length()) {
                        incomingIds.add(incoming.getJSONObject(i).optInt("notifId", -1))
                    }

                    val am = getSystemService(Context.ALARM_SERVICE) as AlarmManager

                    if (clearFirst) {
                        // ── Clear all existing alarms ──────────────
                        for (i in 0 until existing.length()) {
                            val obj = existing.getJSONObject(i)
                            val notifId = obj.optInt("notifId", -1)
                            if (notifId != -1) {
                                val intent = Intent(this, ReminderAlarmReceiver::class.java).apply {
                                    action = ReminderAlarmReceiver.ACTION_FIRE
                                }
                                val pi = PendingIntent.getBroadcast(
                                    this, notifId, intent,
                                    PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
                                )
                                pi?.let { am.cancel(it) }
                                
                                // Also cancel the notification itself if it's currently showing.
                                // Course reminders fire before class starts; keep those visible
                                // until the actual course start so opening the app before class
                                // does not dismiss the reminder.
                                // Flutter sends the complete aggregate. If a
                                // reminder is absent from it, it was removed
                                // by a source rebuild or a setting toggle and
                                // its visible notification must be dismissed.
                                // Keep an existing course notification only
                                // when that same reminder is still registered.
                                if (!incomingIds.contains(notifId)) {
                                    if (obj.optString("type") == "countdown") {
                                        val countdownId = obj.optString("countdownId", "")
                                            .takeIf { it.isNotBlank() }
                                        val dateStr = CountdownReminderStore.normalizeDateStr(
                                            obj.optString("countdownDateStr", "")
                                                .takeIf { it.isNotBlank() },
                                            obj.optLong("triggerAtMs", 0L)
                                        )
                                        val wasActive = CountdownReminderStore.isNotificationActive(
                                            this@MainActivity,
                                            notifId
                                        )
                                        CountdownReminderStore.onScheduledCountdownAlarmRemoved(
                                            context = this@MainActivity,
                                            countdownId = countdownId,
                                            notifId = notifId,
                                            dateStr = dateStr,
                                            wasActiveInShade = wasActive
                                        )
                                    }
                                    val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                                    nm.cancel(notifId)
                                    lastNotificationFingerprint.remove(notifId)
                                }
                            }
                        }
                        prefs.edit().putString(ReminderService.KEY_REMINDERS, newJson).apply()
                    } else {
                        // ── Upsert logic (original) ──────────────
                        val merged = KJSONArray()
                        for (i in 0 until existing.length()) {
                            val obj = existing.getJSONObject(i)
                            if (!incomingIds.contains(obj.optInt("notifId", -1))) {
                                merged.put(obj)
                            }
                        }
                        for (i in 0 until incoming.length()) {
                            merged.put(incoming.getJSONObject(i))
                        }
                        prefs.edit().putString(ReminderService.KEY_REMINDERS, merged.toString()).apply()
                    }

                    val rescheduleIntent = Intent(this, ReminderService::class.java).apply {
                        action = ReminderService.ACTION_RESCHEDULE
                    }
                    try {
                        startForegroundService(rescheduleIntent)
                        result.success(true)
                    } catch (e: ForegroundServiceStartNotAllowedException) {
                        Log.w(TAG, "Reminder reschedule deferred: background FGS start is not allowed", e)
                        result.success(false)
                    } catch (e: RuntimeException) {
                        Log.w(TAG, "Reminder reschedule failed", e)
                        result.success(false)
                    }
                }

                "getScheduledReminders" -> {
                    val prefs = getSharedPreferences(ReminderService.PREFS_NAME, MODE_PRIVATE)
                    val json = prefs.getString(ReminderService.KEY_REMINDERS, "[]") ?: "[]"
                    result.success(json)
                }

                "cancelReminder" -> {
                    val args = call.arguments as? Map<String, Any>
                    val notifId = (args?.get("notifId") as? Number)?.toInt()
                        ?: return@setMethodCallHandler
                    val prefs = getSharedPreferences(ReminderService.PREFS_NAME, MODE_PRIVATE)
                    val existing = KJSONArray(
                        prefs.getString(ReminderService.KEY_REMINDERS, "[]") ?: "[]"
                    )
                    val filtered = KJSONArray()
                    for (i in 0 until existing.length()) {
                        val obj = existing.getJSONObject(i)
                        if (obj.optInt("notifId", -1) != notifId) filtered.put(obj)
                    }
                    prefs.edit().putString(ReminderService.KEY_REMINDERS, filtered.toString()).apply()

                    val am = getSystemService(Context.ALARM_SERVICE) as AlarmManager
                    val intent = Intent(this, ReminderAlarmReceiver::class.java).apply {
                        action = ReminderAlarmReceiver.ACTION_FIRE
                    }
                    val pi = PendingIntent.getBroadcast(
                        this, notifId, intent,
                        PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
                    )
                    pi?.let { am.cancel(it) }

                    // 🚀 终极收尾：补全物理取消状态栏上已显示的闹钟提醒通知，并清理防抖指纹，防止状态栏常驻残留
                    val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                    nm.cancel(notifId)
                    lastNotificationFingerprint.remove(notifId)

                    result.success(true)
                }

                "checkExactAlarmPermission" -> {
                    val canSchedule = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        (getSystemService(Context.ALARM_SERVICE) as AlarmManager).canScheduleExactAlarms()
                    } else true
                    result.success(canSchedule)
                }

                "checkLocalNetworkPermission" -> {
                    result.success(hasLocalNetworkPermission())
                }

                "requestLocalNetworkPermission" -> {
                    requestLocalNetworkPermission(result)
                }

                "openExactAlarmSettings" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        try {
                            val intent = Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM).apply {
                                data = android.net.Uri.parse("package:$packageName")
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    } else {
                        result.success(true)
                    }
                }

                "getSystemDoNotDisturbAccess" -> {
                    result.success(SystemDoNotDisturbManager.hasAccess(this@MainActivity))
                }

                "openSystemDoNotDisturbSettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        Log.w(TAG, "Unable to open notification policy settings", e)
                        result.success(false)
                    }
                }

                "setSystemDoNotDisturb" -> {
                    val args = call.arguments as? Map<*, *>
                    val enabled = args?.get("enabled") as? Boolean ?: false
                    val untilMs = (args?.get("untilMs") as? Number)?.toLong()
                    result.success(
                        SystemDoNotDisturbManager.setEnabled(
                            this@MainActivity,
                            enabled,
                            untilMs
                        )
                    )
                }

                "checkCalendarPermission" -> {
                    result.success(hasCalendarPermission())
                }

                "requestCalendarPermission" -> {
                    requestCalendarPermission(result)
                }

                "getWritableCalendars" -> {
                    if (!hasCalendarPermission()) {
                        result.error("NO_PERMISSION", "Calendar permission is not granted", null)
                    } else {
                        result.success(getWritableCalendars())
                    }
                }

                "clearCalendarEvents" -> {
                    if (!hasCalendarPermission()) {
                        result.error("NO_PERMISSION", "Calendar permission is not granted", null)
                    } else {
                        val args = call.arguments as? Map<String, Any>
                        val calendarId = (args?.get("calendarId") as? Number)?.toLong()
                        result.success(clearCalendarEvents(calendarId))
                    }
                }

                "syncCalendarEvents" -> {
                    if (!hasCalendarPermission()) {
                        result.error("NO_PERMISSION", "Calendar permission is not granted", null)
                    } else {
                        val args = call.arguments as? Map<String, Any>
                        val events = args?.get("events") as? List<*>
                        val clearFirst = args?.get("clearFirst") as? Boolean ?: true
                        val requestedCalendarId = (args?.get("calendarId") as? Number)?.toLong()
                        val calendarId = requestedCalendarId ?: findDefaultWritableCalendarId()

                        if (calendarId == null) {
                            result.error("NO_CALENDAR", "No writable calendar found", null)
                        } else {
                            result.success(syncCalendarEvents(calendarId, events, clearFirst))
                        }
                    }
                }

                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            BACKGROUND_NOTIFICATION_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "configureNotificationPoll" -> {
                    val userId = call.argument<Number>("userId")?.toLong() ?: -1L
                    val token = call.argument<String>("token") ?: ""
                    val apiBaseUrl = call.argument<String>("apiBaseUrl") ?: ""

                    if (userId <= 0 || token.isBlank() || apiBaseUrl.isBlank()) {
                        result.error("INVALID_ARGS", "userId/token/apiBaseUrl is invalid", null)
                        return@setMethodCallHandler
                    }

                    val prefs = applicationContext.getSharedPreferences(
                        NotificationPollWorker.PREFS_NAME,
                        Context.MODE_PRIVATE
                    )
                    prefs.edit()
                        .putLong(NotificationPollWorker.KEY_USER_ID, userId)
                        .putString(NotificationPollWorker.KEY_TOKEN, token)
                        .putString(NotificationPollWorker.KEY_API_BASE_URL, apiBaseUrl)
                        .apply()

                    BackgroundNotificationScheduler.startImportantNotificationPoll(applicationContext)
                    val immediatePollEnqueued =
                        BackgroundNotificationScheduler.runImmediateNotificationPoll(applicationContext)
                    Log.d(TAG, "📬 Background notification poll configured userId=$userId apiBaseUrl=$apiBaseUrl")
                    Log.d(TAG, "📬 Immediate poll enqueued=$immediatePollEnqueued")
                    result.success(true)
                }

                "runImmediateNotificationPoll" -> {
                    val enqueued = BackgroundNotificationScheduler
                        .runImmediateNotificationPoll(applicationContext, force = true)
                    Log.d(TAG, "📬 Immediate background notification poll requested enqueued=$enqueued")
                    result.success(enqueued)
                }

                "stopNotificationPoll" -> {
                    BackgroundNotificationScheduler.stopImportantNotificationPoll(applicationContext)
                    result.success(true)
                }

                "getUnreadBackgroundNotifications" -> {
                    val prefs = applicationContext.getSharedPreferences(
                        NotificationPollWorker.PREFS_NAME,
                        Context.MODE_PRIVATE
                    )
                    result.success(
                        prefs.getString(NotificationPollWorker.KEY_UNREAD_CACHE, "[]") ?: "[]"
                    )
                }

                "clearUnreadBackgroundNotifications" -> {
                    val prefs = applicationContext.getSharedPreferences(
                        NotificationPollWorker.PREFS_NAME,
                        Context.MODE_PRIVATE
                    )
                    prefs.edit()
                        .putString(NotificationPollWorker.KEY_UNREAD_CACHE, "[]")
                        .apply()
                    result.success(true)
                }

                "markNotificationEventShown" -> {
                    val eventId = call.argument<Number>("eventId")?.toLong() ?: 0L
                    if (eventId <= 0L) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    val prefs = applicationContext.getSharedPreferences(
                        NotificationPollWorker.PREFS_NAME,
                        Context.MODE_PRIVATE
                    )
                    val shownIds = (
                        prefs.getStringSet(
                            NotificationPollWorker.KEY_SHOWN_EVENT_IDS,
                            emptySet()
                        ) ?: emptySet()
                    ).toMutableSet()
                    shownIds.add(eventId.toString())
                    if (shownIds.size > 200) {
                        val sortedIds = shownIds
                            .mapNotNull { it.toLongOrNull() }
                            .sortedDescending()
                            .take(200)
                            .map { it.toString() }
                            .toSet()
                        shownIds.clear()
                        shownIds.addAll(sortedIds)
                    }
                    prefs.edit()
                        .putStringSet(NotificationPollWorker.KEY_SHOWN_EVENT_IDS, shownIds)
                        .apply()
                    Log.d(TAG, "📬 Marked notification event as shown: $eventId")
                    result.success(true)
                }

                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SCREEN_TIME_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "checkUsagePermission" -> result.success(hasUsageStatsPermission())

                "openUsageSettings" -> {
                    val intent = Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS)
                    intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    startActivity(intent)
                    result.success(true)
                }

                "getScreenTimeData" -> {
                    Thread {
                        Process.setThreadPriority(Process.THREAD_PRIORITY_BACKGROUND)
                        try {
                            val data = getSystemAggregatedUsageStats()
                            runOnUiThread {
                                result.success(data)
                            }
                        } catch (e: Exception) {
                            runOnUiThread {
                                result.error("ERROR", "Failed: ${e.message}", null)
                            }
                        }
                    }.start()
                }

                else -> result.notImplemented()
            }
        }

        if (!flutterEngine.plugins.has(HuaweiWatchPlugin::class.java)) {
            flutterEngine.plugins.add(HuaweiWatchPlugin())
        }
        // 手环通信 Channel
        val bandChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, BAND_CHANNEL)
        bandPlugin = BandCommunicationPlugin(this, bandChannel)
        val plugin = bandPlugin
        bandChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "init" -> {
                    result.success(plugin?.init() ?: false)
                }
                "getConnectedDevice" -> {
                    plugin?.getConnectedDevice()
                    result.success(true)
                }
                "sendMessage" -> {
                    val data = call.argument<String>("data")
                    if (data != null) {
                        val bandPlugin = plugin
                        if (bandPlugin == null) {
                            result.success(false)
                        } else {
                            bandPlugin.sendMessage(data) { sent -> result.success(sent) }
                        }
                    } else {
                        result.error("INVALID_ARGS", "data is required", null)
                    }
                }
                "registerListener" -> {
                    plugin?.registerMessageListener()
                    result.success(true)
                }
                "unregisterListener" -> {
                    plugin?.unregisterMessageListener()
                    result.success(true)
                }
                "shutdown" -> {
                    plugin?.stop()
                    result.success(true)
                }
                "isAppInstalled" -> {
                    plugin?.isAppInstalled()
                    result.success(true)
                }
                "launchApp" -> {
                    plugin?.launchApp()
                    result.success(true)
                }
                "getConnectionStatus" -> {
                    result.success(plugin?.getConnectionStatus() ?: mapOf("isConnected" to false))
                }
                "requestPermission" -> {
                    plugin?.requestPermission()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun vibrateStrictFocusStart() {
        vibrateStrictFocus(120L)
    }

    private fun vibrateStrictFocusPause() {
        vibrateStrictFocus(80L)
    }

    private fun vibrateStrictFocus(durationMs: Long) {
        val vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            getSystemService(VibratorManager::class.java).defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        }
        if (!vibrator.hasVibrator()) return

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            vibrator.vibrate(
                VibrationEffect.createOneShot(
                    durationMs,
                    VibrationEffect.DEFAULT_AMPLITUDE
                )
            )
        } else {
            @Suppress("DEPRECATION")
            vibrator.vibrate(durationMs)
        }
    }

    private fun hasUsageStatsPermission(): Boolean {
        val appOps = getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            appOps.unsafeCheckOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS,
                Process.myUid(),
                packageName
            )
        } else {
            @Suppress("DEPRECATION")
            appOps.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), packageName)
        }
        return mode == AppOpsManager.MODE_ALLOWED
    }

    private fun getSystemAggregatedUsageStats(): Map<String, Any> {
        val usageStatsManager = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val calendar = Calendar.getInstance()
        calendar.set(Calendar.HOUR_OF_DAY, 0)
        calendar.set(Calendar.MINUTE, 0)
        calendar.set(Calendar.SECOND, 0)
        calendar.set(Calendar.MILLISECOND, 0)

        val startTime = calendar.timeInMillis
        val endTime = System.currentTimeMillis()

        // 🚀 记录本次统计对应的日期 (yyyy-MM-dd)
        val dateStr = android.text.format.DateFormat.format("yyyy-MM-dd", calendar).toString()

        val isTablet =
            (resources.configuration.screenLayout and Configuration.SCREENLAYOUT_SIZE_MASK) >= Configuration.SCREENLAYOUT_SIZE_LARGE
        val deviceType = if (isTablet) "Android-Tablet" else "Android-Phone"

        val statsMap = usageStatsManager.queryAndAggregateUsageStats(startTime, endTime)
        val pm = packageManager
        val appsList = mutableListOf<Map<String, Any>>()

        for ((pkgName, usageStats) in statsMap) {
            val totalTimeMs = usageStats.totalTimeInForeground

            if (totalTimeMs > 60000) {
                if (pkgName == "android" || pkgName == "com.android.systemui" || pkgName.contains("launcher")) continue

                val label = try {
                    val info = pm.getApplicationInfo(pkgName, 0)
                    pm.getApplicationLabel(info).toString()
                } catch (e: Exception) {
                    pkgName
                }

                if (label == pkgName && pkgName.startsWith("com.android.")) continue

                appsList.add(
                    mapOf(
                        "app_name" to label,
                        "duration" to (totalTimeMs / 1000).toInt(),
                        "device_type" to deviceType
                    )
                )
            }
        }

        return mapOf(
            "date" to dateStr,
            "apps" to appsList
        )
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val notificationManager =
                getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

            // 主频道：Live Activities（课程/待办 高优先级）
            val channel = NotificationChannel(
                NOTIFICATION_CHANNEL_ID,
                "Live Activities",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                setSound(null, null)
                enableVibration(false)
            }
            notificationManager.createNotificationChannel(channel)

            // 🍅 番茄钟专属频道：低优先级，不唤醒屏幕，不振动，省电
            val pomodoroChannel = NotificationChannel(
                POMODORO_CHANNEL_ID,
                "番茄钟计时",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "专注/休息倒计时常驻通知"
                setSound(null, null)
                enableVibration(false)
                setShowBadge(false)
                lockscreenVisibility = NotificationCompat.VISIBILITY_PUBLIC
            }
            notificationManager.createNotificationChannel(pomodoroChannel)

            // 🔔 普通提醒频道：上岛时伴随触发一次，可同步手环，每事件只响一次
            val alertChannel = NotificationChannel(
                ALERT_CHANNEL_ID,
                "事件提醒",
                NotificationManager.IMPORTANCE_DEFAULT
            ).apply {
                description = "课程/待办/番茄钟开始与结束的一次性提醒（可同步手环）"
                enableVibration(true)
                setShowBadge(false)
            }
            notificationManager.createNotificationChannel(alertChannel)
        }
    }

    private fun updateCourseNotification(args: Map<String, Any>) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val courseName = args["courseName"] as? String ?: "未知课程"
        val room = args["room"] as? String ?: "未知教室"
        val timeStr = args["timeStr"] as? String ?: ""
        val teacher = args["teacher"] as? String ?: ""

        // 小岛左侧标题：课程名称；小岛右侧内容/胶囊短文本：教室
        val title = courseName
        val text = "$timeStr | $teacher | $room"
        val subText = "🔔上课提醒"
        val color = 0xFF00ACC1.toInt()

        buildAndNotify(
            title = title,
            text = text,
            subText = subText,
            progress = 0,
            isOngoing = true,
            color = color,
            currentStep = 0,
            totalSteps = 0,
            isTodo = false,
            shortText = room,
            iconResId = R.drawable.play_lesson,
            notificationId = COURSE_NOTIFICATION_ID,
            islandBizTag   = COURSE_ISLAND_BIZ_TAG
        )
        // 🔔 上岛同时触发一次性普通提醒（可同步手环），相同课程+时间段不重复
        sendAlertIfNew(
            alertKey = "course_${courseName}_${timeStr}",
            title = "📚 $courseName",
            text = "$timeStr · $room",
            alertNotificationId = ALERT_COURSE_ID,
            iconResId = R.drawable.play_lesson
        )
    }

    private fun updateQuizNotification(args: Map<String, Any>) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val currentIndex = (args["currentIndex"] as? Number)?.toInt() ?: 0
        val totalCount = (args["totalCount"] as? Number)?.toInt() ?: 10
        val questionText = args["questionText"] as? String ?: "Ready..."
        val isOver = args["isOver"] as? Boolean ?: false
        val score = (args["score"] as? Number)?.toInt() ?: 0
        val progress =
            if (isOver) 100 else if (totalCount > 0) ((currentIndex) * 100) / totalCount else 0

        val title: String
        val text: String
        val subText: String
        val color: Int

        if (isOver) {
            title = "Quiz Finished! \uD83C\uDFC6"
            text = "Final Score: $score / ${totalCount * 10}"
            subText = "Completed"
            color = 0xFFF4B400.toInt()
        } else {
            title = "Question ${currentIndex + 1} of $totalCount"
            text = questionText
            subText = "CountDownTodo"
            color = 0xFF673AB7.toInt()
        }

        buildAndNotify(
            title = title,
            text = text,
            subText = subText,
            progress = progress,
            isOngoing = !isOver,
            color = color,
            currentStep = if (isOver) totalCount else currentIndex + 1,
            totalSteps = totalCount,
            isTodo = false,
            notificationId = QUIZ_NOTIFICATION_ID
        )
    }

    // 🍅 番茄钟实时通知
    private fun updatePomodoroNotification(args: Map<String, Any>) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val phase        = args["phase"]         as? String ?: "focusing"
        val countdown    = args["countdown"]     as? String ?: "25:00"
        val todoTitle    = (args["todoTitle"]    as? String)?.trim() ?: ""
        val currentCycle = (args["currentCycle"] as? Number)?.toInt() ?: 1
        val totalCycles  = (args["totalCycles"]  as? Number)?.toInt() ?: 4
        @Suppress("UNCHECKED_CAST")
        val tagNames     = (args["tagNames"] as? List<*>)?.filterIsInstance<String>() ?: emptyList()
        val timerMode    = args["timerMode"]      as? String
        val timerAnchorMs = (args["timerAnchorMs"] as? Number)?.toLong() ?: 0L
        val isPaused     = args["isPaused"]       as? Boolean ?: false
        // alertKey 非空时说明这是一个"开始"事件，触发一次性普通提醒
        val alertKey     = (args["alertKey"] as? String)?.trim() ?: ""

        val isFocusing = phase == "focusing"
        val timerSpec = AndroidEnergyPolicy.resolvePomodoroTimer(
            timerMode = timerMode,
            timerAnchorMs = timerAnchorMs,
            isPaused = isPaused,
            nowMs = System.currentTimeMillis()
        )

        val phaseLabel = if (isFocusing) "🍅 专注中" else "☕ 休息中"
        val title = if (timerSpec == null) "$phaseLabel  $countdown" else phaseLabel

        val taskLine = when {
            todoTitle.isNotEmpty() -> todoTitle
            isFocusing             -> "自由专注"
            else                   -> "稍作休息，准备下一轮"
        }
        val tagsLine = if (tagNames.isNotEmpty()) tagNames.joinToString("  ") { "🏷 $it" } else ""
        val text = if (tagsLine.isNotEmpty()) "$taskLine\n$tagsLine" else taskLine

        val subText = "第 $currentCycle/$totalCycles 轮"
        val color = if (isFocusing) 0xFFF44336.toInt() else 0xFF4CAF50.toInt()
        val shortText = if (timerSpec == null) countdown else null
        val iconResId = if (isFocusing) R.drawable.hourglass else R.drawable.hourglass_check

        buildAndNotify(
            title          = title,
            text           = text,
            subText        = subText,
            progress       = 0,
            isOngoing      = true,
            color          = color,
            currentStep    = 0,
            totalSteps     = 0,
            isTodo         = false,
            shortText      = shortText,
            iconResId      = iconResId,
            channelId      = POMODORO_CHANNEL_ID,
            notificationId = POMODORO_NOTIFICATION_ID,
            islandBizTag   = POMODORO_ISLAND_BIZ_TAG,
            timerAnchorMs  = timerSpec?.anchorTimeMs,
            timerCountsDown = timerSpec?.countsDown ?: false
        )

        // 🔔 只有携带 alertKey 时才触发一次性普通提醒（开始事件）
        if (alertKey.isNotEmpty()) {
            val alertTitle = if (isFocusing) "🍅 专注开始" else "☕ 休息开始"
            val alertText  = if (taskLine.isNotEmpty()) taskLine else "${totalCycles}轮番茄钟"
            sendAlertIfNew(
                alertKey = alertKey,
                title = alertTitle,
                text = alertText,
                alertNotificationId = ALERT_POMO_START_ID,
                iconResId = iconResId
            )
        }
    }

    // 🍅 番茄钟结束一次性提醒（由 Flutter 在专注/休息结束时单独触发）
    private fun sendPomodoroEndAlert(args: Map<String, Any>) {
        val alertKey  = (args["alertKey"]  as? String)?.trim() ?: return
        val todoTitle = (args["todoTitle"] as? String)?.trim() ?: ""
        val isBreak   = args["isBreak"] as? Boolean ?: false
        val alertTitle = if (isBreak) "☕ 休息结束，准备下一轮" else "🍅 专注完成！"
        val alertText  = if (todoTitle.isNotEmpty()) todoTitle else "干得不错，继续保持！"
        sendAlertIfNew(
            alertKey = alertKey,
            title = alertTitle,
            text = alertText,
            alertNotificationId = ALERT_POMO_END_ID,
            iconResId = R.drawable.hourglass_check
        )
    }

    private fun updateUpcomingTodoNotification(args: Map<String, Any>) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val todoTitle = args["todoTitle"] as? String ?: "待办事项"
        val todoRemark = (args["todoRemark"] as? String)?.trim() ?: ""
        val timeStr = args["timeStr"] as? String ?: ""
        val imagePath = args["imagePath"] as? String

        // 主标题 = 待办内容；正文 = 备注（有则显示）否则显示时间段；subText = 🕒即将开始 + 时间
        val title = todoTitle
        val text = if (todoRemark.isNotEmpty()) todoRemark else "时间: $timeStr"
        val subText = "🕒即将开始 · $timeStr"
        val color = 0xFFFF9800.toInt() // 橙色警示

        val customNotifId = (args["notificationId"] as? Number)?.toInt()
        val notifId = customNotifId ?: NOTIFICATION_ID

        buildAndNotify(
            title = title,
            text = text,
            subText = subText,
            progress = 0,
            isOngoing = true,
            color = color,
            currentStep = 0,
            totalSteps = 0,
            isTodo = true,
            shortText = timeStr,
            iconResId = R.drawable.calendar_clock,
            imagePath = imagePath,
            originalText = args["originalText"] as? String,
            notificationId = notifId
        )
        // 🔔 上岛同时触发一次性普通提醒
        sendAlertIfNew(
            alertKey = "todo_${todoTitle}_${timeStr}",
            title = "🕒 $todoTitle",
            text = if (todoRemark.isNotEmpty()) todoRemark else "即将开始 · $timeStr",
            alertNotificationId = ALERT_TODO_ID,
            iconResId = R.drawable.calendar_clock,
            imagePath = imagePath,
            originalText = args["originalText"] as? String
        )
    }

    private fun updateCountdownNotification(args: Map<String, Any>): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        val countdownTitle = args["countdownTitle"] as? String ?: "倒数日"
        val category = args["countdownCategory"] as? String ?: "default"
        val countdownId = (args["countdownId"] as? String)?.trim()?.takeIf { it.isNotEmpty() }
        val dateStr = CountdownReminderStore.normalizeDateStr(args["countdownDateStr"] as? String)
        val customNotifId = (args["notificationId"] as? Number)?.toInt()
        val notifId = customNotifId ?: NOTIFICATION_ID

        if (CountdownReminderStore.shouldSuppressAndReconcile(
                context = this,
                countdownId = countdownId,
                notifId = notifId,
                dateStr = dateStr
            )
        ) {
            return false
        }

        val style = CountdownReminderStore.resolveCategoryStyle(category, compactLabel = false)
        val text = if (dateStr.isNotEmpty()) "就在今天 · $dateStr" else "就在今天"
        buildAndNotify(
            title = countdownTitle,
            text = text,
            subText = style.label,
            progress = 0,
            isOngoing = true,
            color = style.color,
            currentStep = 0,
            totalSteps = 0,
            isTodo = true,
            shortText = "就在今天",
            iconResId = style.iconResId,
            largeIconResId = style.iconResId,
            notificationId = notifId,
            countdownId = countdownId,
            countdownDateStr = dateStr,
            isCountdown = true
        )
        CountdownReminderStore.markShown(
            context = this,
            countdownId = countdownId,
            notifId = notifId,
            dateStr = dateStr
        )
        CountdownReminderStore.cancelStaleAlarmNotifIds(
            context = this,
            countdownId = countdownId,
            liveNotifId = notifId,
            dateStr = dateStr
        )
        sendAlertIfNew(
            alertKey = "countdown_${notifId}_${dateStr}",
            title = "${style.label} · $countdownTitle",
            text = text,
            alertNotificationId = ALERT_TODO_ID,
            iconResId = style.iconResId
        )
        return true
    }

    // 🚀 特殊待办实时通知（快递、外卖、餐饮单独显示）
    private fun updateSpecialTodoNotification(args: Map<String, Any>) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val todoTitle = args["todoTitle"] as? String ?: "待办事项"
        val todoRemark = (args["todoRemark"] as? String)?.trim() ?: ""
        val bandTodoTitle = args["bandTodoTitle"] as? String ?: todoTitle
        val bandTodoRemark =
            (args["bandTodoRemark"] as? String)?.trim() ?: todoRemark
        val timeStr = args["timeStr"] as? String ?: ""
        val todoType = args["todoType"] as? String ?: "default"
        val imagePath = args["imagePath"] as? String
        val islandTitle =
            (args["islandTitle"] as? String)?.takeIf { it.isNotBlank() }
        val islandContent =
            (args["islandContent"] as? String)?.takeIf { it.isNotBlank() }
        
        // 使用 Number 来接收，避免类型转换问题
        val customNotifId = (args["notificationId"] as? Number)?.toInt()
        val notifId = customNotifId ?: SPECIAL_TODO_NOTIFICATION_ID
        
        Log.d(TAG, "🚴 updateSpecialTodoNotification: title=$todoTitle, todoType=$todoType, args[notificationId]=${args["notificationId"]}, customNotifId=$customNotifId, notifId=$notifId")

        val (iconResId, color, typeLabel) = when (todoType) {
            "delivery" -> Triple(R.drawable.local_shipping, 0xFF4CAF50.toInt(), "取件")
            "cafe" -> Triple(R.drawable.local_cafe, 0xFF795548.toInt(), "取餐")
            "food" -> Triple(R.drawable.shopping_bag, 0xFFFF5722.toInt(), "取餐")
            "restaurant" -> Triple(R.drawable.restaurant, 0xFF9C27B0.toInt(), "堂食")
            else -> Triple(R.drawable.calendar_clock, 0xFFFF9800.toInt(), "待办")
        }

        // HyperOS displays the expanded island from the regular notification
        // fields on some devices, rather than the custom miui.focus payload.
        // Prefer the original special-todo text here so pickup codes remain
        // readable in the island card.
        val visibleTitle = islandTitle ?: todoTitle
        val visibleRemark = islandContent ?: todoRemark
        val title = visibleTitle
        val text = if (visibleRemark.isNotEmpty()) visibleRemark else "时间: $timeStr"
        val subText = "$typeLabel"
        val shortText = when {
            visibleRemark.isNotEmpty() -> visibleRemark
            else -> visibleTitle
        }

        buildAndNotify(
            title = title,
            text = text,
            subText = subText,
            progress = 0,
            isOngoing = true,
            color = color,
            currentStep = 0,
            totalSteps = 0,
            isTodo = true,
            shortText = shortText,
            islandTitle = islandTitle,
            islandContent = islandContent,
            iconResId = iconResId,
            largeIconResId = iconResId,
            notificationId = notifId,
            islandBizTag = SPECIAL_TODO_ISLAND_BIZ_TAG,
            imagePath = imagePath,
            originalText = args["originalText"] as? String
        )

        // 📳 同步发送到手环
        // Keep the original pickup code readable on the wearable.
        val bandText =
            if (bandTodoRemark.isNotEmpty()) bandTodoRemark else "时间: $timeStr"
        bandPlugin?.sendNotificationToBand(
            bandTodoTitle,
            bandText,
            todoType,
            notifId
        )
    }

    // 负责"全天"待办的汇总显示
    private fun updateTodoNotification(args: Map<String, Any>) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val totalCount = (args["totalCount"] as? Number)?.toInt() ?: 0
        val completedCount = (args["completedCount"] as? Number)?.toInt() ?: 0
        val pendingTitlesRaw = args["pendingTitles"] as? List<*>
        val pendingTitles = pendingTitlesRaw?.filterIsInstance<String>() ?: emptyList()
        val pendingRemarksRaw = args["pendingRemarks"] as? List<*>
        val pendingRemarks = pendingRemarksRaw?.filterIsInstance<String>() ?: emptyList()

        // 如果连待办都没有了，直接取消（这和 Flutter 端的逻辑对应）
        if (totalCount == 0) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.cancel(NOTIFICATION_ID)
            lastNotificationFingerprint.remove(NOTIFICATION_ID)
            return
        }

        val isAllDone = completedCount == totalCount && totalCount > 0
        val progress = if (totalCount > 0) (completedCount * 100) / totalCount else 0

        val title: String
        val text: String
        val subText = "$completedCount/$totalCount Done"
        val color: Int

        if (isAllDone) {
            title = "All Day Tasks Completed! \uD83C\uDF89"
            text = "Great job clearing your list."
            color = 0xFF0F9D58.toInt()
        } else {
            title = if (pendingTitles.isNotEmpty()) "全天: ${pendingTitles[0]}" else "Keep Going!"
            // 第一条未完成待办有备注时，用备注作为副标题；否则显示后续待办或 "Almost there!"
            val firstRemark = pendingRemarks.getOrNull(0)?.trim() ?: ""
            text = when {
                firstRemark.isNotEmpty() -> firstRemark
                pendingTitles.size > 1   -> "Next: ${pendingTitles.drop(1).joinToString(", ")}"
                else                     -> "Almost there!"
            }
            color = 0xFF4285F4.toInt()
        }

        buildAndNotify(
            title = title,
            text = text,
            subText = subText,
            progress = progress,
            isOngoing = !isAllDone,
            color = color,
            currentStep = completedCount,
            totalSteps = totalCount,
            isTodo = true
        )
    }

    // 📸 图片识别待办进度通知
    private fun updateTodoRecognizeProgressNotification(args: Map<String, Any>) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val currentAttempt = (args["currentAttempt"] as? Number)?.toInt() ?: 1
        val maxAttempts = (args["maxAttempts"] as? Number)?.toInt() ?: 1
        val status = args["status"] as? String ?: "正在识别..."

        val title = "🔍 图片识别待办中..."
        val text = "第${currentAttempt}/${maxAttempts}次尝试 | ${status}"
        val subText = "识别中"
        val color = 0xFF2196F3.toInt() // 蓝色

        val progress = if (maxAttempts > 0) (currentAttempt * 100) / maxAttempts else 0

        buildAndNotify(
            title = title,
            text = text,
            subText = subText,
            progress = progress,
            isOngoing = true,
            color = color,
            currentStep = currentAttempt,
            totalSteps = maxAttempts,
            isTodo = false,
            iconResId = R.drawable.hourglass,
            notificationId = TODO_RECOGNIZE_NOTIFICATION_ID
        )
    }

    // 🚀 版本更新实时通知
    private fun updateUpdateNotification(args: Map<String, Any>) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val versionName = args["versionName"] as? String ?: "New Version"
        val title = args["title"] as? String ?: "发现新版本"
        val content = args["content"] as? String ?: "点击查看详情并下载"

        buildAndNotify(
            title = title,
            text = content,
            subText = "🚀 $versionName",
            progress = 0,
            isOngoing = true,
            color = 0xFF4CAF50.toInt(), // 绿色
            currentStep = 0,
            totalSteps = 0,
            isTodo = false,
            shortText = "New Update",
            iconResId = R.drawable.update,
            notificationId = UPDATE_NOTIFICATION_ID,
            islandBizTag = UPDATE_ISLAND_BIZ_TAG
        )
    }

    // 📸 图片识别待办成功通知（实时通知，点击进入确认页面）
    private fun updateTodoRecognizeSuccessNotification(args: Map<String, Any>) {
        val todoCount = (args["todoCount"] as? Number)?.toInt() ?: 0
        val intent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra("open_todo_confirm", true)
        }
        showTodoRecognitionNotification(
            title = "✅ 图片识别完成",
            text = "发现${todoCount}个待办事项，点击查看详情",
            subText = "识别成功",
            color = 0xFF4CAF50.toInt(),
            smallIcon = R.drawable.ic_done,
            contentIntent = intent,
            intentFlags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP,
        )
    }

    // 📸 图片识别待办失败通知（实时通知）
    private fun updateTodoRecognizeFailedNotification(args: Map<String, Any>) {
        val errorMsg = (args["errorMsg"] as? String)?.trim() ?: "未知错误"
        val displayError = if (errorMsg.length > 50) errorMsg.substring(0, 50) + "..." else errorMsg
        val intent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        showTodoRecognitionNotification(
            title = "❌ 图片识别失败",
            text = displayError,
            subText = "识别失败",
            color = 0xFFF44336.toInt(),
            smallIcon = R.drawable.ic_cancel,
            contentIntent = intent,
            intentFlags = Intent.FLAG_ACTIVITY_SINGLE_TOP,
        )
    }

    private fun showTodoRecognitionNotification(
        title: String,
        text: String,
        subText: String,
        color: Int,
        smallIcon: Int,
        contentIntent: Intent,
        intentFlags: Int,
    ) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return

        contentIntent.flags = intentFlags
        val pendingIntent = PendingIntent.getActivity(
            this,
            TODO_RECOGNIZE_NOTIFICATION_ID,
            contentIntent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val notification = NotificationCompat.Builder(this, NOTIFICATION_CHANNEL_ID)
            .setSmallIcon(smallIcon)
            .setLargeIcon(Icon.createWithResource(this, R.drawable.ic_notification))
            .setContentTitle(title)
            .setContentText(text)
            .setSubText(subText)
            // 成功/失败只是结果提示，不应继续占用 ongoing/live-update 槽位。
            .setOngoing(false)
            .setOnlyAlertOnce(true)
            .setWhen(System.currentTimeMillis())
            .setShowWhen(true)
            .setCategory(NotificationCompat.CATEGORY_STATUS)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setColor(color)
            .setColorized(false)
            .setContentIntent(pendingIntent)
            .setAutoCancel(true)
            .build()

        try {
            val notificationManager =
                getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            // 先撤销识别中的 promoted notification，避免 HyperOS 继续显示旧的
            // 进度胶囊，再用同一 ID 发布可自动消失的结果通知。
            notificationManager.cancel(TODO_RECOGNIZE_NOTIFICATION_ID)
            notificationManager.notify(TODO_RECOGNIZE_NOTIFICATION_ID, notification)
        } catch (e: Exception) {
            Log.e(TAG, "showTodoRecognitionNotification error", e)
        }
    }

    /**
     * 🔔 发送一次性普通提醒（可同步手环）。
     * 用 SharedPreferences 记录已提醒的 alertKey，相同 key 不重复发送。
     * alertKey 应体现事件的唯一性（如 "course_<名称>_<时间>" / "pomo_start_<endMs>"）。
     */
    private fun sendAlertIfNew(
        alertKey: String,
        title: String,
        text: String,
        alertNotificationId: Int,
        iconResId: Int = R.drawable.ic_notification,
        imagePath: String? = null,
        originalText: String? = null
    ) {
        val prefs = getSharedPreferences("alert_keys", MODE_PRIVATE)
        val lastKey = prefs.getString("last_alerted_key_$alertNotificationId", "")
        if (lastKey == alertKey) return // 已提醒过，跳过

        prefs.edit().putString("last_alerted_key_$alertNotificationId", alertKey).apply()

        val intent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP
            if (!imagePath.isNullOrEmpty()) {
                putExtra("analysis_image_path", imagePath)
            }
            if (!originalText.isNullOrEmpty()) {
                putExtra("original_analysis_text", originalText)
            }
        }
        val pendingIntent = PendingIntent.getActivity(
            this, alertNotificationId, intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val builder = NotificationCompat.Builder(this, ALERT_CHANNEL_ID)
            .setSmallIcon(iconResId)
            .setContentTitle(title)
            .setContentText(text)
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setContentIntent(pendingIntent)

        if (!imagePath.isNullOrEmpty() && File(imagePath).exists()) {
            val viewImageIntent = Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra("analysis_image_path", imagePath)
            }
            val viewImagePi = PendingIntent.getActivity(
                this,
                alertNotificationId + 100000,
                viewImageIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            builder.addAction(R.drawable.ic_notification, "查看图片", viewImagePi)
        }

        if (!originalText.isNullOrEmpty()) {
            val viewTextIntent = Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra("original_analysis_text", originalText)
            }
            val viewTextPi = PendingIntent.getActivity(
                this,
                alertNotificationId + 200000,
                viewTextIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            builder.addAction(R.drawable.ic_notification, "查看原文", viewTextPi)
        }

        val notification = builder.build()
        try {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.notify(alertNotificationId, notification)
        } catch (e: Exception) {
            Log.e(TAG, "sendAlertIfNew error", e)
        }
    }

    private fun getLargeIcon(resId: Int): Icon {
        return largeIconCache[resId] ?: Icon.createWithResource(this, resId).also {
            largeIconCache[resId] = it
        }
    }

    private fun isHyperFocusSupported(context: Context): Boolean {
        if (HyperIslandNotification.isSupported(context)) return true
        return try {
            if (!Build.MANUFACTURER.equals("Xiaomi", ignoreCase = true)) return false
            val bundle = context.contentResolver.call(
                Uri.parse("content://miui.statusbar.notification.public"),
                "canShowFocus",
                null,
                Bundle().apply { putString("package", context.packageName) }
            )
            bundle?.getBoolean("canShowFocus", false) ?: false
        } catch (e: Exception) {
            false
        }
    }

    private fun buildAndNotify(
        title: String,
        text: String,
        subText: String,
        progress: Int,
        isOngoing: Boolean,
        color: Int,
        currentStep: Int,
        totalSteps: Int,
        isTodo: Boolean = false,
        shortText: String? = null,
        islandTitle: String? = null,
        islandContent: String? = null,
        iconResId: Int = R.drawable.ic_notification,
        largeIconResId: Int? = null,
        channelId: String = NOTIFICATION_CHANNEL_ID,
        notificationId: Int = NOTIFICATION_ID,
        islandBizTag: String = TODO_ISLAND_BIZ_TAG,
        imagePath: String? = null,
        originalText: String? = null,
        timerAnchorMs: Long? = null,
        timerCountsDown: Boolean = false,
        countdownId: String? = null,
        countdownDateStr: String? = null,
        isCountdown: Boolean = false
    ) {
        val notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val intent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP
            if (channelId == POMODORO_CHANNEL_ID && isOngoing) {
                putExtra("pomodoro_resume", true)
            } else if (isTodo && isOngoing) {
                putExtra("todo_resume", true)
            }
        }
        val pendingIntent: PendingIntent = PendingIntent.getActivity(
            this,
            notificationId,
            intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )

        val fingerprint = NotificationFingerprint(
            title = title,
            text = text,
            subText = subText,
            progress = progress,
            isOngoing = isOngoing,
            color = color,
            currentStep = currentStep,
            totalSteps = totalSteps,
            isTodo = isTodo,
            shortText = shortText,
            islandTitle = islandTitle,
            islandContent = islandContent,
            iconResId = iconResId,
            largeIconResId = largeIconResId,
            channelId = channelId,
            islandBizTag = islandBizTag,
            imagePath = imagePath,
            originalText = originalText,
            timerAnchorMs = timerAnchorMs,
            timerCountsDown = timerCountsDown,
            countdownId = countdownId,
            countdownDateStr = countdownDateStr
        )
        if (fingerprint == lastNotificationFingerprint[notificationId]) {
            return
        }

        // ==========================================
        // 🚀 构建基础的 NotificationCompat.Builder
        // ==========================================
        val builder = NotificationCompat.Builder(this, channelId)
            .setSmallIcon(iconResId)
            .setLargeIcon(getLargeIcon(largeIconResId ?: R.drawable.ic_notification))
            .setContentTitle(title)
            .setContentText(text)
            .setSubText(subText)
            .setOngoing(isOngoing)
            .setOnlyAlertOnce(true)
            .setWhen(timerAnchorMs ?: System.currentTimeMillis())
            .setShowWhen(true)
            .setCategory(NotificationCompat.CATEGORY_STATUS)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setColor(color)
            .setColorized(false)
            .setContentIntent(pendingIntent)
            .setAutoCancel(notificationId == COURSE_NOTIFICATION_ID)

        if (isCountdown) {
            builder.setDeleteIntent(
                CountdownReminderStore.createDismissPendingIntent(
                    context = this,
                    notifId = notificationId,
                    countdownId = countdownId,
                    dateStr = countdownDateStr ?: ""
                )
            )
        }

        val isCourseNotification = notificationId == COURSE_NOTIFICATION_ID
        val courseArrivalPendingIntent = if (isCourseNotification) {
            val arrivedIntent = Intent(this, CourseArrivalReceiver::class.java).apply {
                action = CourseArrivalReceiver.ACTION_MARK_ARRIVED
                putExtra(
                    CourseArrivalReceiver.EXTRA_NOTIFICATION_ID,
                    notificationId
                )
            }
            PendingIntent.getBroadcast(
                this,
                notificationId,
                arrivedIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        } else {
            null
        }
        if (courseArrivalPendingIntent != null) {
            builder.addAction(
                NotificationCompat.Action.Builder(
                    IconCompat.createWithResource(this, R.drawable.ic_done),
                    "我已到达教室",
                    courseArrivalPendingIntent
                ).build()
            )
        }
        builder.setRequestPromotedOngoing(true)

        if (timerAnchorMs != null) {
            builder
                .setUsesChronometer(true)
                .setChronometerCountDown(timerCountsDown)
        }

        // 🚨 显式要求系统提升为“推荐的持续通知”(Live Updates)
        val extras = Bundle()
        extras.putBoolean("android.extra.requestPromotedOngoing", true)

        // ==========================================
        // 🚀 构建完全对齐官方的 ProgressStyle / Short Text
        // ==========================================
        var appliedProgressStyle = false

        if (Build.VERSION.SDK_INT >= 34) {
            try {
                // 1. 设置极简短文本 (用于胶囊/锁屏)，优先使用传入的 shortText (例如教室信息)
                val textToUse = shortText ?: if (totalSteps > 0) "$currentStep/$totalSteps" else null
                if (textToUse != null) {
                    builder.setShortCriticalText(textToUse)
                }

                if (totalSteps > 0) {
                    // 2. 颜色配置
                    val pointColor = color
                    val segmentColor = android.graphics.Color.argb(76,
                        android.graphics.Color.red(color),
                        android.graphics.Color.green(color),
                        android.graphics.Color.blue(color)
                    )

                    val progressStyle = NotificationCompat.ProgressStyle()

                    // 3. 构建分段 (Segments)
                    val segmentsList = mutableListOf<NotificationCompat.ProgressStyle.Segment>()
                    val segmentWeight = 100 / totalSteps
                    for (i in 1..totalSteps) {
                        val w = if (i == totalSteps) 100 - (segmentWeight * (totalSteps - 1)) else segmentWeight
                        segmentsList.add(NotificationCompat.ProgressStyle.Segment(w).setColor(segmentColor))
                    }
                    progressStyle.setProgressSegments(segmentsList)

                    // 4. 构建节点 (Points)
                    val pointsList = mutableListOf<NotificationCompat.ProgressStyle.Point>()
                    for (i in 1..totalSteps) {
                        if (i <= currentStep && isOngoing) {
                            val p = (i * 100) / totalSteps
                            pointsList.add(NotificationCompat.ProgressStyle.Point(p).setColor(pointColor))
                        } else if (!isOngoing) {
                            val p = (i * 100) / totalSteps
                            pointsList.add(NotificationCompat.ProgressStyle.Point(p).setColor(pointColor))
                        }
                    }
                    if (pointsList.isNotEmpty()) {
                        progressStyle.setProgressPoints(pointsList)
                    }

                    // 5. 设置 Tracker 图标 - 强行给图标上色
                    val trackerIconRes = if (isOngoing) R.drawable.ic_done else 0 // 或者其他默认图标
                    if (trackerIconRes != 0) {
                        val trackerIcon = IconCompat.createWithResource(this, trackerIconRes)
                        trackerIcon.setTint(color)
                        progressStyle.setProgressTrackerIcon(trackerIcon)
                    }

                    // 6. 将样式应用到 Builder
                    val currentPercent = if (totalSteps > 0) (currentStep * 100) / totalSteps else 0
                    builder.setStyle(progressStyle.setProgress(currentPercent))

                    // 标记成功应用，不执行后方的基础兜底
                    appliedProgressStyle = true
                }
            } catch (e: Exception) {
                Log.e(TAG, "Apply ProgressStyle Failed", e)
            }
        }

        // ❌ 兜底进度条渲染
        if (!appliedProgressStyle && totalSteps > 0) {
            val fallbackProgress = if (totalSteps > 0) (currentStep * 100) / totalSteps else 0
            builder.setProgress(100, fallbackProgress, false)
        }

        // ==========================================
        //  为未完成的待办事项准备「完成」广播 Intent
        // ==========================================
        var actionPendingIntent: PendingIntent? = null
        if (isTodo && isOngoing) {
            actionPendingIntent = if (isCountdown) {
                CountdownReminderStore.createCompletePendingIntent(
                    context = this,
                    notifId = notificationId,
                    countdownId = countdownId,
                    dateStr = countdownDateStr ?: ""
                )
            } else {
                val actionIntent = Intent("com.math_quiz.MARK_DONE").apply {
                    setPackage(packageName)
                    putExtra("notificationId", notificationId)
                }
                // 使用 notificationId 作为 request code，避免多个通知的 PendingIntent 被合并
                PendingIntent.getBroadcast(
                    this, notificationId, actionIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
            }

            val nativeAction = NotificationCompat.Action.Builder(
                IconCompat.createWithResource(this, R.drawable.ic_done),
                "完成",
                actionPendingIntent
            ).build()
            builder.addAction(nativeAction)
        }

        // ==========================================
        //  为图片生成的待办添加「查看图片」动作
        // ==========================================
        val viewImagePendingIntent = if (!imagePath.isNullOrEmpty()) {
            var pi: PendingIntent? = null
            try {
                val file = File(imagePath)
                if (file.exists()) {
                    // 直接打开应用，并携带图片路径
                    val openAppWithImageIntent = Intent(this, MainActivity::class.java).apply {
                        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
                        putExtra("analysis_image_path", imagePath)
                    }
                    pi = PendingIntent.getActivity(
                        this,
                        notificationId + 1000,
                        openAppWithImageIntent,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                    )
                    val viewAction = NotificationCompat.Action.Builder(
                        IconCompat.createWithResource(this, R.drawable.ic_notification),
                        "查看图片",
                        pi
                    ).build()
                    builder.addAction(viewAction)
                    Log.d(TAG, "📸 Added VIEW_IMAGE(Internal) action for path: $imagePath")
                }
            } catch (e: Exception) {
                Log.e(TAG, "Add viewImageAction error", e)
            }
            pi
        } else null

        // ==========================================
        //  为文本生成的待办添加「查看原文」动作
        // ==========================================
        if (!originalText.isNullOrEmpty()) {
            val openAppWithTextIntent = Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra("original_analysis_text", originalText)
            }
            val viewTextPendingIntent = PendingIntent.getActivity(
                this,
                notificationId + 2000,
                openAppWithTextIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val viewTextAction = NotificationCompat.Action.Builder(
                IconCompat.createWithResource(this, R.drawable.ic_notification),
                "查看原文",
                viewTextPendingIntent
            ).build()
            builder.addAction(viewTextAction)
            Log.d(TAG, "📄 Added VIEW_TEXT action")
        }

        // ==========================================
        //  为番茄钟添加「提前完成」和「放弃专注」按钮
        // ==========================================
        val pomodoroFinishPendingIntent: PendingIntent?
        val pomodoroAbandonPendingIntent: PendingIntent?
        
        if (channelId == POMODORO_CHANNEL_ID && isOngoing) {
            // 提前完成 - 直接启动Activity
            val finishIntent = Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra("pomodoro_action", "com.math_quiz.POMODORO_FINISH_EARLY")
            }
            val fPI = PendingIntent.getActivity(
                this, 101, finishIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            pomodoroFinishPendingIntent = fPI
            val finishAction = NotificationCompat.Action.Builder(
                IconCompat.createWithResource(this, R.drawable.ic_done),
                "提前完成",
                fPI
            ).build()
            builder.addAction(finishAction)

            // 放弃专注 - 直接启动Activity
            val abandonIntent = Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra("pomodoro_action", "com.math_quiz.POMODORO_ABANDON")
            }
            val aPI = PendingIntent.getActivity(
                this, 102, abandonIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            pomodoroAbandonPendingIntent = aPI
            val abandonAction = NotificationCompat.Action.Builder(
                IconCompat.createWithResource(this, R.drawable.ic_cancel),
                "放弃专注",
                aPI
            ).build()
            builder.addAction(abandonAction)
        } else {
            pomodoroFinishPendingIntent = null
            pomodoroAbandonPendingIntent = null
        }

        // ==========================================
        //  小米 HyperOS 超级岛 (Dynamic Island) 适配
        // ==========================================
        try {
            if (isHyperFocusSupported(this)) {
                val hyperTitle = islandTitle ?: title
                val hyperBuilder = HyperIslandNotification.Builder(
                    this,
                    islandBizTag,
                    hyperTitle
                )
                    .setSmallWindowTarget(MainActivity::class.java.name)

                val islandIcon = HyperPicture("island_icon", this, iconResId)
                hyperBuilder.addPicture(islandIcon)

                hyperBuilder.setBaseInfo(
                    title = hyperTitle,
                    content = islandContent ?: shortText ?: text, // 特殊待办在岛上显示完整取件信息
                    pictureKey = "island_icon"
                )

                if (timerAnchorMs != null) {
                    if (timerCountsDown) {
                        hyperBuilder.setBigIslandCountdown(timerAnchorMs, "island_icon")
                    } else {
                        hyperBuilder.setBigIslandCountUp(timerAnchorMs, "island_icon")
                    }
                }

                hyperBuilder.setIslandConfig(
                    priority = 2,
                    timeout = null,
                    dismissible = if (isCourseNotification || isCountdown) true else !isOngoing,
                    needCloseAnimation = true
                )

                if (totalSteps > 0 && isOngoing) {
                    val hexColor = String.format("#%06X", 0xFFFFFF and color)
                    hyperBuilder.setStepProgress(currentStep, totalSteps, hexColor)
                }

                if (actionPendingIntent != null) {
                    val doneAction = HyperAction(
                        "btn_done",
                        "完成",
                        actionPendingIntent,
                        1
                    )
                    hyperBuilder.addAction(doneAction)
                }

                if (courseArrivalPendingIntent != null) {
                    val arrivedAction = HyperAction(
                        "btn_course_arrived",
                        "我已到达教室",
                        courseArrivalPendingIntent,
                        1
                    )
                    hyperBuilder.addAction(arrivedAction)
                }

                if (pomodoroFinishPendingIntent != null) {
                    val finishAction = HyperAction(
                        "btn_finish",
                        "提前完成",
                        pomodoroFinishPendingIntent,
                        1
                    )
                    hyperBuilder.addAction(finishAction)
                }
                
                if (pomodoroAbandonPendingIntent != null) {
                    val abandonAction = HyperAction(
                        "btn_abandon",
                        "放弃专注",
                        pomodoroAbandonPendingIntent,
                        2
                    )
                    hyperBuilder.addAction(abandonAction)
                }

                if (viewImagePendingIntent != null) {
                    val viewAction = HyperAction(
                        "btn_view_image",
                        "查看图片",
                        viewImagePendingIntent,
                        3
                    )
                    hyperBuilder.addAction(viewAction)
                }

                extras.putString("miui.focus.param", hyperBuilder.buildJsonParam())
                extras.putAll(hyperBuilder.buildResourceBundle())
            }
        } catch (e: Exception) {
            Log.e(TAG, "HyperIsland Setup Failed", e)
        }

        // 统一添加 Extras
        builder.addExtras(extras)

        // ==========================================
        // 发送通知与权限检查
        // ==========================================
        val notification = builder.build()

        if (Build.VERSION.SDK_INT >= 36) {
            try {
                notificationManager.javaClass.getMethod("canPostPromotedNotifications").invoke(notificationManager)
                notification.javaClass.getMethod("hasPromotableCharacteristics").invoke(notification)
            } catch (e: Exception) {
                Log.e(TAG, "Failed to check Live Updates status via reflection", e)
            }
        }

        try {
            notificationManager.notify(notificationId, notification)
            lastNotificationFingerprint[notificationId] = fingerprint
        } catch (e: Exception) {
            Log.e(TAG, "Notify error", e)
        }
    }

    private fun readApkVersionName(path: String): String? {
        val packageInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.getPackageArchiveInfo(
                path,
                PackageManager.PackageInfoFlags.of(0L)
            )
        } else {
            readApkPackageInfoLegacy(path)
        }
        return packageInfo?.versionName
    }

    @Suppress("DEPRECATION")
    private fun readApkPackageInfoLegacy(path: String) =
        packageManager.getPackageArchiveInfo(path, 0)

    @Suppress("MissingPermission")
    private fun readDeviceLocationForAi(result: MethodChannel.Result) {
        val hasFine = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_FINE_LOCATION
        ) == PackageManager.PERMISSION_GRANTED
        val hasCoarse = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_COARSE_LOCATION
        ) == PackageManager.PERMISSION_GRANTED
        if (!hasFine && !hasCoarse) {
            result.error("LOCATION_DENIED", "位置权限未授权", null)
            return
        }

        val locationManager = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
        if (locationManager == null) {
            result.success(null)
            return
        }

        val providers = listOfNotNull(
            if (hasFine && locationManager.isProviderEnabled(LocationManager.GPS_PROVIDER))
                LocationManager.GPS_PROVIDER else null,
            if (locationManager.isProviderEnabled(LocationManager.NETWORK_PROVIDER))
                LocationManager.NETWORK_PROVIDER else null,
            if (locationManager.isProviderEnabled(LocationManager.PASSIVE_PROVIDER))
                LocationManager.PASSIVE_PROVIDER else null
        )

        var bestLastKnown: Location? = null
        for (provider in providers) {
            val candidate = runCatching { locationManager.getLastKnownLocation(provider) }.getOrNull()
            if (candidate != null && (bestLastKnown == null || candidate.time > bestLastKnown.time)) {
                bestLastKnown = candidate
            }
        }

        val nowMs = System.currentTimeMillis()
        if (bestLastKnown != null && nowMs - bestLastKnown.time <= 10 * 60 * 1000L) {
            deliverLocationWithGeocode(bestLastKnown, result)
            return
        }

        val activeProvider = providers.firstOrNull { it != LocationManager.PASSIVE_PROVIDER }
        if (activeProvider == null) {
            if (bestLastKnown != null) {
                deliverLocationWithGeocode(bestLastKnown, result)
            } else {
                result.success(null)
            }
            return
        }

        val handler = Handler(Looper.getMainLooper())
        var completed = false
        val finish: (Location?) -> Unit = { loc ->
            if (!completed) {
                completed = true
                val resolved = loc ?: bestLastKnown
                if (resolved != null) {
                    deliverLocationWithGeocode(resolved, result)
                } else {
                    result.success(null)
                }
            }
        }

        val timeoutRunnable = Runnable { finish(null) }
        handler.postDelayed(timeoutRunnable, 6000L)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            runCatching {
                locationManager.getCurrentLocation(
                    activeProvider,
                    null,
                    mainExecutor
                ) { location ->
                    handler.removeCallbacks(timeoutRunnable)
                    finish(location)
                }
            }.onFailure {
                handler.removeCallbacks(timeoutRunnable)
                finish(null)
            }
        } else {
            @Suppress("DEPRECATION")
            val listener = object : LocationListener {
                override fun onLocationChanged(location: Location) {
                    handler.removeCallbacks(timeoutRunnable)
                    locationManager.removeUpdates(this)
                    finish(location)
                }
                @Deprecated("Deprecated in Java")
                override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
                override fun onProviderEnabled(provider: String) {}
                override fun onProviderDisabled(provider: String) {}
            }
            runCatching {
                @Suppress("DEPRECATION")
                locationManager.requestSingleUpdate(activeProvider, listener, Looper.getMainLooper())
            }.onFailure {
                handler.removeCallbacks(timeoutRunnable)
                finish(null)
            }
        }
    }

    private fun deliverLocationWithGeocode(location: Location, result: MethodChannel.Result) {
        val payload = HashMap<String, Any?>()
        payload["latitude"] = location.latitude
        payload["longitude"] = location.longitude
        payload["accuracy_meters"] = location.accuracy.toDouble()
        payload["source"] = location.provider
        payload["timestamp"] = location.time

        Thread {
            if (Geocoder.isPresent()) {
                runCatching {
                    val geocoder = Geocoder(this, Locale.getDefault())
                    @Suppress("DEPRECATION")
                    val addresses = geocoder.getFromLocation(location.latitude, location.longitude, 1)
                    val addr = addresses?.firstOrNull()
                    if (addr != null) {
                        payload["country"] = addr.countryName
                        payload["region"] = addr.adminArea
                        payload["city"] = addr.locality ?: addr.subAdminArea
                        payload["district"] = addr.subLocality
                        payload["address"] = addr.getAddressLine(0)
                    }
                }
            }
            Handler(Looper.getMainLooper()).post {
                result.success(payload)
            }
        }.start()
    }
}
