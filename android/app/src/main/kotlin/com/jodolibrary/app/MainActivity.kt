package com.jodolibrary.app

import android.content.Intent
import android.content.pm.PackageManager
import android.location.Address
import android.location.Geocoder
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

class MainActivity : FlutterActivity() {
    private val channelName = "com.jodo.library/app_install"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "getInstallInfo" -> {
                    try {
                        val pInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            packageManager.getPackageInfo(packageName, PackageManager.PackageInfoFlags.of(0))
                        } else {
                            @Suppress("DEPRECATION")
                            packageManager.getPackageInfo(packageName, 0)
                        }
                        val map = HashMap<String, Any>()
                        map["lastUpdateTime"] = pInfo.lastUpdateTime
                        map["firstInstallTime"] = pInfo.firstInstallTime
                        result.success(map)
                    } catch (e: Exception) {
                        result.error("ERROR", e.message, null)
                    }
                }
                "shareText" -> {
                    try {
                        val text = call.argument<String>("text") ?: ""
                        val title = call.argument<String>("title") ?: "Share via"
                        val sendIntent = Intent().apply {
                            action = Intent.ACTION_SEND
                            putExtra(Intent.EXTRA_TEXT, text)
                            type = "text/plain"
                        }
                        val shareIntent = Intent.createChooser(sendIntent, title)
                        shareIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(shareIntent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("SHARE_ERROR", e.message, null)
                    }
                }
                "reverseGeocode" -> {
                    val lat = call.argument<Double>("lat")
                    val lng = call.argument<Double>("lng")
                    if (lat == null || lng == null || !Geocoder.isPresent()) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    val mainHandler = Handler(Looper.getMainLooper())
                    val geocoder = Geocoder(applicationContext, Locale.ENGLISH)

                    fun mapAddress(addr: Address?): HashMap<String, String?>? {
                        if (addr == null) return null
                        val city = addr.locality ?: addr.subAdminArea
                        val district = addr.subAdminArea ?: addr.locality
                        return hashMapOf(
                            "state" to addr.adminArea,
                            "city" to city,
                            "district" to district,
                            "pincode" to addr.postalCode,
                            "area" to (addr.subLocality ?: addr.thoroughfare ?: district)
                        )
                    }

                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        try {
                            geocoder.getFromLocation(lat, lng, 1, object : Geocoder.GeocodeListener {
                                override fun onGeocode(addresses: MutableList<Address>) {
                                    val payload = mapAddress(addresses.firstOrNull())
                                    mainHandler.post { result.success(payload) }
                                }

                                override fun onError(errorMessage: String?) {
                                    mainHandler.post { result.success(null) }
                                }
                            })
                        } catch (_: Exception) {
                            result.success(null)
                        }
                    } else {
                        Thread {
                            try {
                                @Suppress("DEPRECATION")
                                val addresses = geocoder.getFromLocation(lat, lng, 1)
                                val payload = mapAddress(addresses?.firstOrNull())
                                mainHandler.post { result.success(payload) }
                            } catch (_: Exception) {
                                mainHandler.post { result.success(null) }
                            }
                        }.start()
                    }
                }
                else -> {
                    result.notImplemented()
                }
            }
        }
    }
}
