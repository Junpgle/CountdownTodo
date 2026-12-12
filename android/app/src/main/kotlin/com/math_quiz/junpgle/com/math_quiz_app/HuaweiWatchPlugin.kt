package com.math_quiz.junpgle.com.math_quiz_app

import android.app.Activity
import android.os.Handler
import android.os.Looper
import com.huawei.wearengine.HiWear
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
        val fingerprint = BuildConfig.WEAR_FINGERPRINT
        if (fingerprint.isEmpty()) return result.error("sign", "请先配置手表签名证书指纹 cdtWearFingerprint", null)
        val session = epoch
        var finished = false
        fun fail(reason: String) {
            main.post {
                if (!finished && epoch == session) {
                    finished = true
                    close()
                    result.error("wear", reason, null)
                }
            }
        }
        main.postDelayed({ fail("连接超时，请检查华为运动健康和设备授权") }, 45000)
        fun register(target: Device) {
            if (epoch != session) return
            val p2p = HiWear.getP2pClient(host)
                .setPeerPkgName("com.math_quiz.junpgle.com.math_quiz_app")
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
                if (epoch == session && !finished) {
                    finished = true
                    device = target
                    result.success(target.name)
                } else if (epoch != session) {
                    p2p.unregisterReceiver(listener)
                }
            }.addOnFailureListener { fail("注册失败，请检查手表应用和签名") }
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
                    }.addOnFailureListener { fail("无法读取配对设备") }
                }
            }
        }, Permission.DEVICE_MANAGER).addOnFailureListener { fail("请安装或更新华为运动健康并检查 Wear Engine 授权") }
    }

    private fun send(text: String, result: MethodChannel.Result) {
        val target = device ?: return result.error("offline", "请重新连接手表", null)
        val payload = Message.Builder().setPayload(text.toByteArray()).build()
        var finished = false
        fun finish(code: Int) {
            main.post {
                if (!finished) {
                    finished = true
                    // Delivery is confirmed separately by the watch's application ACK.
                    result.success(code)
                }
            }
        }
        client!!.send(target, payload, object : SendCallback {
            override fun onSendProgress(progress: Long) = Unit
            override fun onSendResult(code: Int) = finish(code)
        }).addOnFailureListener { finish(-1) }
        main.postDelayed({ finish(-1) }, 8000)
    }

    private fun close() {
        epoch++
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
