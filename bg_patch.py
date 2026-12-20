# -*- coding: utf-8 -*-
# يجعل حفظ الملفات الكبيرة يستمر في الخلفية (خدمة بإشعار) حتى لو غادر المستخدم التطبيق.
import sys
ROOT = sys.argv[1] if len(sys.argv) > 1 else 'KhaznaDocs'
PKG = ROOT + '/app/src/main/java/com/khazna/docs'
MAN = ROOT + '/app/src/main/AndroidManifest.xml'

def edit(path, old, new):
    t = open(path, encoding='utf8').read()
    assert old in t, 'anchor not found in ' + path + ': ' + old[:60]
    open(path, 'w', encoding='utf8').write(t.replace(old, new, 1))

service = '''package com.khazna.docs

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import com.khazna.docs.util.Lang

/** خدمة أمامية بإشعار تُبقي التطبيق حياً أثناء حفظ الملفات الكبيرة. */
class KeepAliveService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val nm = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, if (Lang.isEn) "Saving files" else "حفظ الملفات", NotificationManager.IMPORTANCE_LOW)
            )
        }
        val n: Notification = NotificationCompat.Builder(this, CHANNEL)
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle(if (Lang.isEn) "Documents Vault" else "خزنة الوثائق")
            .setContentText(if (Lang.isEn) "Saving your files… keep the phone on" else "جارٍ حفظ الملفات… لا تغلق الهاتف")
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .build()
        val type = if (Build.VERSION.SDK_INT >= 29) ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC else 0
        ServiceCompat.startForeground(this, 4711, n, type)
        return START_NOT_STICKY
    }

    companion object {
        private const val CHANNEL = "khazna_import"
    }
}

object KeepAlive {
    fun start(c: Context) {
        try {
            ContextCompat.startForegroundService(c, Intent(c, KeepAliveService::class.java))
        } catch (e: Exception) {
        }
    }

    fun stop(c: Context) {
        // تأخير بسيط حتى لا تُغلق الخدمة قبل أن تبدأ تماماً (ملفات صغيرة جداً)
        Handler(Looper.getMainLooper()).postDelayed({
            try {
                c.stopService(Intent(c, KeepAliveService::class.java))
            } catch (e: Exception) {
            }
        }, 2000)
    }
}
'''
open(PKG + '/KeepAliveService.kt', 'w', encoding='utf8').write(service)

vm = PKG + '/MainViewModel.kt'
edit(vm, '        viewModelScope.launch {\n            var saved = 0',
         '        KeepAlive.start(getApplication<android.app.Application>())\n        appScope.launch {\n            var saved = 0')
edit(vm, '                _importProgress.value = null\n                cleanup?.delete()',
         '                _importProgress.value = null\n                cleanup?.delete()\n                KeepAlive.stop(getApplication<android.app.Application>())')
t = open(vm, encoding='utf8').read()
t += '\n/** نطاق يبقى حياً حتى لو أُغلقت الشاشة، كي لا يتوقف حفظ الملفات الكبيرة. */\nprivate val appScope = kotlinx.coroutines.CoroutineScope(kotlinx.coroutines.SupervisorJob() + kotlinx.coroutines.Dispatchers.Main.immediate)\n'
open(vm, 'w', encoding='utf8').write(t)

edit(MAN, '    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />',
 '    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />\n'
 '    <uses-permission android:name="android.permission.FOREGROUND_SERVICE" />\n'
 '    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_DATA_SYNC" />\n'
 '    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />')
edit(MAN, '        <provider',
 '        <service\n            android:name=".KeepAliveService"\n            android:exported="false"\n            android:foregroundServiceType="dataSync" />\n\n        <provider')
print('background patch applied')
