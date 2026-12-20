# -*- coding: utf-8 -*-
# شاشة تعليمات أول تشغيل + زر تغيير اللغة في شاشات الرقم السري.
import sys
ROOT = sys.argv[1] if len(sys.argv) > 1 else 'KhaznaDocs'
PKG = ROOT + '/app/src/main/java/com/khazna/docs'

def edit(path, old, new):
    t = open(path, encoding='utf8').read()
    assert old in t, 'anchor not found in ' + path + ': ' + old[:60]
    open(path, 'w', encoding='utf8').write(t.replace(old, new, 1))

intro = '''package com.khazna.docs.ui

import android.app.Activity
import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.khazna.docs.util.Lang

private fun t(ar: String, en: String): String = if (Lang.isEn) en else ar

object Intro {
    private const val PREFS = "khazna_lang"
    fun isDone(c: Context): Boolean =
        c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean("intro_done", false)

    fun finish(c: Context) {
        c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean("intro_done", true).commit()
    }
}

/** مفتاح تغيير اللغة: العربية / English. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun LanguageSwitch() {
    val ctx = LocalContext.current
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
        FilterChip(
            selected = !Lang.isEn,
            onClick = { if (Lang.isEn) { Lang.set(ctx, false); (ctx as? Activity)?.recreate() } },
            label = { Text("العربية") }
        )
        FilterChip(
            selected = Lang.isEn,
            onClick = { if (!Lang.isEn) { Lang.set(ctx, true); (ctx as? Activity)?.recreate() } },
            label = { Text("English") }
        )
    }
}

/** شاشة التعليمات التي تظهر مرة واحدة عند أول تشغيل. */
@Composable
fun IntroScreen(onStart: () -> Unit) {
    val steps = listOf(
        t("١. احفظ ملفاتك بأمان", "1. Keep your files safe") to
            t("صور وفيديو وPDF وأي ملف تُحفظ داخل التطبيق فقط، وتعمل بدون إنترنت.",
              "Photos, videos, PDFs and any file are stored inside the app only and work without internet."),
        t("٢. إضافة الملفات", "2. Adding files") to
            t("اضغط زر «إضافة» لاختيار ملفات من الجهاز أو لالتقاط صورة أو تسجيل فيديو مباشرة.",
              "Tap the \\"Add\\" button to pick files from your device, or to take a photo or record a video directly."),
        t("٣. الرقم السري", "3. Your PIN") to
            t("في الشاشة التالية أنشئ رقماً سرياً لحماية الخزنة. يمكنك تفعيل البصمة لاحقاً من الإعدادات.",
              "On the next screen create a PIN to protect the vault. You can turn on fingerprint later in Settings."),
        t("٤. النسخ الاحتياطي", "4. Backups") to
            t("خذ نسخة احتياطية من الإعدادات بين وقت وآخر. حذف التطبيق من الهاتف يحذف ملفاته.",
              "Make a backup from Settings from time to time. Uninstalling the app deletes its files."),
        t("٥. الخصوصية", "5. Privacy") to
            t("ملفاتك لا تُرسل إلى أي جهة إلا إذا فعّلت الربط السحابي بنفسك.",
              "Your files are never sent anywhere unless you turn on cloud sync yourself.")
    )
    Column(
        Modifier
            .fillMaxSize()
            .background(MaterialTheme.colorScheme.background)
            .systemBarsPadding()
            .verticalScroll(rememberScrollState())
            .padding(24.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        LanguageSwitch()
        Spacer(Modifier.height(18.dp))
        Icon(Icons.Default.Lock, null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(48.dp))
        Spacer(Modifier.height(10.dp))
        Text(
            t("مرحباً بك في خزنة الوثائق", "Welcome to Documents Vault"),
            fontSize = 24.sp,
            fontWeight = FontWeight.Bold,
            textAlign = TextAlign.Center
        )
        Spacer(Modifier.height(16.dp))
        steps.forEach { (title, body) ->
            Card(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(14.dp)) {
                    Text(title, fontWeight = FontWeight.Bold)
                    Spacer(Modifier.height(4.dp))
                    Text(body, fontSize = 14.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.75f))
                }
            }
            Spacer(Modifier.height(10.dp))
        }
        Spacer(Modifier.height(6.dp))
        Button(onClick = onStart, modifier = Modifier.fillMaxWidth()) { Text(t("ابدأ", "Get started")) }
    }
}
'''
open(PKG + '/ui/Intro.kt', 'w', encoding='utf8').write(intro)

root = PKG + '/ui/AppRoot.kt'
edit(root, '    var screen by rememberSaveable { mutableStateOf(Screen.Main) }\n',
           '    var screen by rememberSaveable { mutableStateOf(Screen.Main) }\n    var introDone by rememberSaveable { mutableStateOf(Intro.isDone(activity)) }\n')
edit(root, '    when {\n',
           '    when {\n        !introDone && !s.pinEnabled && !s.setupSkipped -> IntroScreen(onStart = { Intro.finish(activity); introDone = true })\n\n')

pin = PKG + '/ui/PinScreens.kt'
edit(pin, '        Icon(Icons.Default.Lock, null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(44.dp))\n',
          '        LanguageSwitch()\n        Spacer(Modifier.height(10.dp))\n        Icon(Icons.Default.Lock, null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(44.dp))\n')
edit(pin, '        Icon(Icons.Default.Lock, null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(40.dp))\n',
          '        if (onSkip != null) {\n            LanguageSwitch()\n            Spacer(Modifier.height(8.dp))\n        }\n        Icon(Icons.Default.Lock, null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(40.dp))\n')
print('intro patch applied')
