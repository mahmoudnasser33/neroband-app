package com.neroband.neroband_app

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.net.Uri
import android.provider.ContactsContract
import android.provider.MediaStore
import android.provider.Settings
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.net.URLEncoder

class MainActivity : FlutterActivity() {
    private val channelName = "com.neroband/device_actions"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "openApp" -> {
                            val name = call.argument<String>("name") ?: ""
                            result.success(openAppByName(name))
                        }
                        "call" -> {
                            val target = call.argument<String>("target") ?: ""
                            result.success(callTarget(target))
                        }
                        "sendWhatsApp" -> {
                            val target = call.argument<String>("target") ?: ""
                            val text = call.argument<String>("text") ?: ""
                            result.success(openWhatsAppChat(target, text))
                        }
                        "toggleFlashlight" -> {
                            val on = call.argument<Boolean>("on") ?: true
                            result.success(setFlashlight(on))
                        }
                        "openCamera" -> {
                            result.success(openCamera())
                        }
                        "searchYouTube" -> {
                            val query = call.argument<String>("query") ?: ""
                            result.success(searchYouTube(query))
                        }
                        "searchGoogle" -> {
                            val query = call.argument<String>("query") ?: ""
                            result.success(searchGoogle(query))
                        }
                        "openMaps" -> {
                            val query = call.argument<String>("query") ?: ""
                            result.success(openMaps(query))
                        }
                        "openSettings" -> {
                            val section = call.argument<String>("section") ?: ""
                            result.success(openSystemSettings(section))
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.success(false)
                }
            }
    }

    private fun normalizeArabic(input: String): String {
        return input.trim().lowercase()
            .replace(Regex("[\u064B-\u065F\u0670]"), "")
            .replace('أ', 'ا')
            .replace('إ', 'ا')
            .replace('آ', 'ا')
            .replace('ة', 'ه')
            .replace('ى', 'ي')
            .replace(Regex("\\s+"), " ")
    }

    private fun openAppByName(rawQuery: String): Boolean {
        val q = normalizeArabic(rawQuery)
        if (q.isEmpty()) return false

        // Common Arabic & English aliases -> package keywords
        val aliasPackages = mapOf(
            "واتساب" to listOf("com.whatsapp", "com.whatsapp.w4b"),
            "واتس" to listOf("com.whatsapp", "com.whatsapp.w4b"),
            "whatsapp" to listOf("com.whatsapp", "com.whatsapp.w4b"),
            "يوتيوب" to listOf("com.google.android.youtube"),
            "youtube" to listOf("com.google.android.youtube"),
            "فيسبوك" to listOf("com.facebook.katana", "com.facebook.lite"),
            "فيس" to listOf("com.facebook.katana", "com.facebook.lite"),
            "facebook" to listOf("com.facebook.katana", "com.facebook.lite"),
            "انستجرام" to listOf("com.instagram.android"),
            "انستا" to listOf("com.instagram.android"),
            "instagram" to listOf("com.instagram.android"),
            "تيك توك" to listOf("com.zhiliaoapp.musically", "com.ss.android.ugc.trill"),
            "تيكتوك" to listOf("com.zhiliaoapp.musically", "com.ss.android.ugc.trill"),
            "tiktok" to listOf("com.zhiliaoapp.musically", "com.ss.android.ugc.trill"),
            "تليجرام" to listOf("org.telegram.messenger"),
            "تيليجرام" to listOf("org.telegram.messenger"),
            "telegram" to listOf("org.telegram.messenger"),
            "ماسنجر" to listOf("com.facebook.orca"),
            "messenger" to listOf("com.facebook.orca"),
            "خرائط" to listOf("com.google.android.apps.maps"),
            "maps" to listOf("com.google.android.apps.maps"),
            "كروم" to listOf("com.android.chrome"),
            "جوجل" to listOf("com.google.android.googlequicksearchbox", "com.android.chrome"),
            "chrome" to listOf("com.android.chrome"),
            "سبوتيفاي" to listOf("com.spotify.music"),
            "spotify" to listOf("com.spotify.music"),
            "جيميل" to listOf("com.google.android.gm"),
            "gmail" to listOf("com.google.android.gm"),
            "الإعدادات" to listOf("com.android.settings"),
            "الاعدادات" to listOf("com.android.settings"),
            "settings" to listOf("com.android.settings"),
            "الكاميرا" to listOf("com.android.camera", "com.sec.android.app.camera", "com.google.android.GoogleCamera"),
            "كاميرا" to listOf("com.android.camera", "com.sec.android.app.camera", "com.google.android.GoogleCamera"),
            "camera" to listOf("com.android.camera", "com.sec.android.app.camera", "com.google.android.GoogleCamera")
        )

        val pm = packageManager

        // 1. Direct alias package lookup
        for ((key, pkgs) in aliasPackages) {
            if (q.contains(key)) {
                for (pkg in pkgs) {
                    val launch = pm.getLaunchIntentForPackage(pkg)
                    if (launch != null) {
                        launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(launch)
                        return true
                    }
                }
            }
        }

        // 2. Fuzzy search across all launchable installed apps
        val mainIntent = Intent(Intent.ACTION_MAIN, null).apply {
            addCategory(Intent.CATEGORY_LAUNCHER)
        }
        val apps = pm.queryIntentActivities(mainIntent, 0)
        for (info in apps) {
            val label = normalizeArabic(info.loadLabel(pm).toString())
            val pkg = info.activityInfo.packageName.lowercase()
            if (label.contains(q) || q.contains(label) || pkg.contains(q)) {
                val launch = pm.getLaunchIntentForPackage(info.activityInfo.packageName)
                if (launch != null) {
                    launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    startActivity(launch)
                    return true
                }
            }
        }
        return false
    }

    private fun resolvePhoneNumber(target: String): String? {
        val cleaned = target.trim()
        val digitsOnly = cleaned.replace(Regex("[^0-9+]"), "")
        if (digitsOnly.length >= 3 && digitsOnly.count { it.isDigit() } >= 3 &&
            cleaned.replace(Regex("[0-9+\\s\\-()]"), "").isEmpty()
        ) {
            return digitsOnly
        }

        // Look up contact name in phonebook
        val hasContacts = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.READ_CONTACTS
        ) == PackageManager.PERMISSION_GRANTED
        if (!hasContacts) return null

        val queryNorm = normalizeArabic(cleaned)
        val cursor = contentResolver.query(
            ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
            arrayOf(
                ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
                ContactsContract.CommonDataKinds.Phone.NUMBER
            ),
            null,
            null,
            null
        )
        cursor?.use {
            var partialMatch: String? = null
            while (it.moveToNext()) {
                val name = normalizeArabic(it.getString(0) ?: "")
                val number = (it.getString(1) ?: "").trim()
                if (number.isEmpty() || name.isEmpty()) continue
                if (name == queryNorm) return number
                if (partialMatch == null && (name.contains(queryNorm) || queryNorm.contains(name))) {
                    partialMatch = number
                }
            }
            return partialMatch
        }
        return null
    }

    private fun callTarget(target: String): Boolean {
        val number = resolvePhoneNumber(target) ?: return false
        val hasCallPerm = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.CALL_PHONE
        ) == PackageManager.PERMISSION_GRANTED
        val action = if (hasCallPerm) Intent.ACTION_CALL else Intent.ACTION_DIAL
        val intent = Intent(action, Uri.parse("tel:${Uri.encode(number)}")).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(intent)
        return true
    }

    private fun openWhatsAppChat(target: String, text: String): Boolean {
        val rawNumber = resolvePhoneNumber(target)
        val encodedText = URLEncoder.encode(text, "UTF-8")
        val url = if (rawNumber != null) {
            var digits = rawNumber.replace(Regex("[^0-9]"), "")
            // Default Egypt country code if local 01x number
            if (digits.startsWith("0") && digits.length == 11) {
                digits = "2$digits"
            }
            "https://wa.me/$digits?text=$encodedText"
        } else {
            "https://wa.me/?text=$encodedText"
        }
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(intent)
        return true
    }

    private fun setFlashlight(on: Boolean): Boolean {
        val camMgr = getSystemService(Context.CAMERA_SERVICE) as CameraManager
        for (id in camMgr.cameraIdList) {
            val chars = camMgr.getCameraCharacteristics(id)
            val hasFlash = chars.get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
            val facing = chars.get(CameraCharacteristics.LENS_FACING)
            if (hasFlash && facing == CameraCharacteristics.LENS_FACING_BACK) {
                camMgr.setTorchMode(id, on)
                return true
            }
        }
        return false
    }

    private fun openCamera(): Boolean {
        return try {
            val intent = Intent(MediaStore.INTENT_ACTION_STILL_IMAGE_CAMERA).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            true
        } catch (_: Exception) {
            val fallback = Intent(MediaStore.ACTION_IMAGE_CAPTURE).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(fallback)
            true
        }
    }

    private fun searchYouTube(query: String): Boolean {
        val encoded = URLEncoder.encode(query, "UTF-8")
        val intent = Intent(
            Intent.ACTION_VIEW,
            Uri.parse("https://www.youtube.com/results?search_query=$encoded")
        ).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(intent)
        return true
    }

    private fun searchGoogle(query: String): Boolean {
        val encoded = URLEncoder.encode(query, "UTF-8")
        val intent = Intent(
            Intent.ACTION_VIEW,
            Uri.parse("https://www.google.com/search?q=$encoded")
        ).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(intent)
        return true
    }

    private fun openMaps(query: String): Boolean {
        val encoded = URLEncoder.encode(query, "UTF-8")
        val intent = Intent(
            Intent.ACTION_VIEW,
            Uri.parse("geo:0,0?q=$encoded")
        ).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(intent)
        return true
    }

    private fun openSystemSettings(section: String): Boolean {
        val s = section.lowercase()
        val action = when {
            s.contains("wifi") || s.contains("واي") -> Settings.ACTION_WIFI_SETTINGS
            s.contains("blue") || s.contains("بلوتوث") -> Settings.ACTION_BLUETOOTH_SETTINGS
            s.contains("sound") || s.contains("صوت") -> Settings.ACTION_SOUND_SETTINGS
            s.contains("display") || s.contains("شاش") -> Settings.ACTION_DISPLAY_SETTINGS
            else -> Settings.ACTION_SETTINGS
        }
        val intent = Intent(action).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(intent)
        return true
    }
}
