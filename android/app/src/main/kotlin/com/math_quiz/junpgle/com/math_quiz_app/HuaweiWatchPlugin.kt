package com.math_quiz.junpgle.com.math_quiz_app

import android.app.Activity
import android.os.Handler
import android.os.Looper
import com.huawei.wearengine.HiWear
import com.huawei.wearengine.WearEngineException
import com.huawei.wearengine.auth.AuthCallback
import com.huawei.wearengine.auth.Permission
import com.huawei.wearengine.device.Device
import com.huawei.wearengine.p2p.Message
import com.huawei.wearengine.p2p.P2pClient
import com.huawei.wearengine.p2p.Receiver
import com.huawei.wearengine.p2p.SendCallback
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodChannel

class HuaweiWatchPlugin : FlutterPlugin, ActivityAware {
    private val main = Handler(Looper.getMainLooper())
    private lateinit var channel: MethodChannel
    private var activity: Activity? = null
    private var client: P2pClient? = null
    private var device: Device? = null
    private var receiver: Receiver? = null
    private var pendingConnect: MethodChannel.Result? = null
    private var connectTimeout: Runnable? = null
    private var epoch = 0

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(binding.binaryMessenger, "cdt/huawei_watch")
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "connect" -> connect(result)
                "send" -> send(call.arguments as String, result)
                "close" -> { close(); result.success(null) }
                else -> result.notImplemented()
            }
        }
    }

    private fun connect(result: MethodChannel.Result) {
        close()
        val host = activity ?: return result.error("activity", "请重新打开同步页面", null)
        if (!BuildConfig.HAS_HUAWEI_PHONE_APP_ID) {
            return result.error(
                "phone_app_id",
                "此版本缺少华为 Android 应用 APP ID，请配置 cdtHuaweiPhoneAppId 并开通 Wear Engine 后重新构建",
                null
            )
        }
        val fingerprint = BuildConfig.WEAR_FINGERPRINT
        if (fingerprint.isEmpty()) return result.error("sign", "请先配置手表签名证书指纹 cdtWearFingerprint", null)
        val session = epoch
        var finished = false
        pendingConnect = result
        fun clearTimeout() {
            connectTimeout?.let(main::removeCallbacks)
            connectTimeout = null
        }
        fun fail(reason: String) {
            main.post {
                if (!finished && epoch == session) {
                    finished = true
                    clearTimeout()
                    pendingConnect = null
                    close()
                    result.error("wear", reason, null)
                }
            }
        }
        val timeout = Runnable { fail("连接超时，请检查华为运动健康和设备授权") }
        connectTimeout = timeout
        main.postDelayed(timeout, 45000)
        fun sdkFailure(stage: String, exception: Exception) {
            val error = generateSequence<Throwable>(exception) { it.cause }
                .take(5).filterIsInstance<WearEngineException>().firstOrNull()
            val code = error?.errorCode?.toString() ?: exception.javaClass.simpleName
            fail("$stage 失败（Wear Engine $code）")
        }
        fun register(target: Device) {
            if (epoch != session) return
            val p2p = HiWear.getP2pClient(host)
                .setPeerPkgName("com.junpgle.countdowntodo.wear")
                .setPeerFingerPrint(fingerprint)
            val listener = Receiver { message ->
                val bytes = message.data
                if (bytes != null && bytes.size in 1..2048) main.post {
                    if (epoch == session) channel.invokeMethod("receive", bytes.toString(Charsets.UTF_8))
                }
            }
            client = p2p
            receiver = listener
            p2p.registerReceiver(target, listener).addOnSuccessListener {
                main.post {
                    if (epoch == session && !finished) {
                        finished = true
                        clearTimeout()
                        pendingConnect = null
                        device = target
                        result.success(target.name)
                    } else if (epoch != session) {
                        p2p.unregisterReceiver(listener)
                    }
                }
            }.addOnFailureListener { sdkFailure("注册手表消息接收器", it) }
        }
        HiWear.getAuthClient(host).requestPermission(object : AuthCallback {
            override fun onCancel() = fail("未授权设备访问")
            override fun onOk(permissions: Array<out Permission>?) {
                main.post {
                    if (session != epoch) return@post
                    HiWear.getDeviceClient(host).bondedDevices.addOnSuccessListener { devices ->
                        val targets = devices.filter { it.isConnected }
                        if (targets.size == 1) register(targets.first())
                        else fail("请在华为运动健康中仅连接目标手表后重试")
                    }.addOnFailureListener { sdkFailure("读取配对设备", it) }
                }
            }
        }, Permission.DEVICE_MANAGER).addOnFailureListener { sdkFailure("请求设备管理授权", it) }
    }

    private fun send(text: String, result: MethodChannel.Result) {
        val target = device ?: return result.error("offline", "请重新连接手表", null)
        val p2p = client ?: return result.error("offline", "请重新连接手表", null)
        val payload = Message.Builder().setPayload(text.toByteArray()).build()
        var finished = false
        lateinit var timeout: Runnable
        fun finish(code: Int) {
            main.post {
                if (!finished) {
                    finished = true
                    main.removeCallbacks(timeout)
                    // Delivery is confirmed separately by the watch's application ACK.
                    result.success(code)
                }
            }
        }
        timeout = Runnable { finish(-1) }
        p2p.send(target, payload, object : SendCallback {
            override fun onSendProgress(progress: Long) = Unit
            override fun onSendResult(code: Int) = finish(code)
        }).addOnFailureListener { finish(-1) }
        main.postDelayed(timeout, 8000)
    }

    private fun close() {
        epoch++
        connectTimeout?.let(main::removeCallbacks)
        connectTimeout = null
        val pending = pendingConnect
        pendingConnect = null
        pending?.error("cancelled", "已取消连接", null)
        receiver?.let { client?.unregisterReceiver(it) }
        receiver = null
        device = null
        client = null
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        close()
        channel.setMethodCallHandler(null)
    }
    override fun onAttachedToActivity(binding: ActivityPluginBinding) { activity = binding.activity }
    override fun onDetachedFromActivity() { close(); activity = null }
    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()
    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = onAttachedToActivity(binding)
}
