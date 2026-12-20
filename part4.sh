mkdir -p KhaznaDocs
cd KhaznaDocs
mkdir -p app/src/main/java/com/khazna/docs/ui
cat > app/src/main/java/com/khazna/docs/ui/Theme.kt <<'KHAZNA_EOF'
package com.khazna.docs.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

private val Light = lightColorScheme(
    primary = Color(0xFF0F766E),
    onPrimary = Color.White,
    primaryContainer = Color(0xFFCCEFEA),
    onPrimaryContainer = Color(0xFF00201D),
    secondary = Color(0xFF4A6360),
    secondaryContainer = Color(0xFFCDE8E4),
    background = Color(0xFFF6FAF9),
    surface = Color(0xFFF6FAF9),
    surfaceVariant = Color(0xFFDAE5E2),
    error = Color(0xFFBA1A1A)
)

private val Dark = darkColorScheme(
    primary = Color(0xFF55DBCB),
    onPrimary = Color(0xFF003732),
    primaryContainer = Color(0xFF00504A),
    onPrimaryContainer = Color(0xFFCCEFEA),
    secondary = Color(0xFFB1CCC8),
    secondaryContainer = Color(0xFF324B48),
    background = Color(0xFF0E1514),
    surface = Color(0xFF0E1514),
    surfaceVariant = Color(0xFF3F4947),
    error = Color(0xFFFFB4AB)
)

@Composable
fun KhaznaTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = if (isSystemInDarkTheme()) Dark else Light,
        content = content
    )
}

data class Tint(val bg: Color, val fg: Color)

/** ألوان شارة نوع الملف (فاتحة/داكنة) حسب التصنيف. */
@Composable
fun categoryTint(key: String): Tint {
    val dark = isSystemInDarkTheme()
    return when (key) {
        "pdf" -> if (dark) Tint(Color(0xFF501313), Color(0xFFF7C1C1)) else Tint(Color(0xFFFCEBEB), Color(0xFFA32D2D))
        "image" -> if (dark) Tint(Color(0xFF26215C), Color(0xFFCECBF6)) else Tint(Color(0xFFEEEDFE), Color(0xFF534AB7))
        "doc" -> if (dark) Tint(Color(0xFF042C53), Color(0xFFB5D4F4)) else Tint(Color(0xFFE6F1FB), Color(0xFF185FA5))
        "video" -> if (dark) Tint(Color(0xFF4A1B0C), Color(0xFFF5C4B3)) else Tint(Color(0xFFFAECE7), Color(0xFF993C1D))
        "audio" -> if (dark) Tint(Color(0xFF4B1528), Color(0xFFF4C0D1)) else Tint(Color(0xFFFBEAF0), Color(0xFF993556))
        "archive" -> if (dark) Tint(Color(0xFF412402), Color(0xFFFAC775)) else Tint(Color(0xFFFAEEDA), Color(0xFF854F0B))
        else -> if (dark) Tint(Color(0xFF2C2C2C), Color(0xFFD1D1D1)) else Tint(Color(0xFFEFEFEF), Color(0xFF5E5E5E))
    }
}

/** لون كل قسم في الإعدادات. */
@Composable
fun sectionTint(index: Int): Tint {
    val dark = isSystemInDarkTheme()
    val light = listOf(
        Tint(Color(0xFFE1F5EE), Color(0xFF0F6E56)),
        Tint(Color(0xFFEAF3DE), Color(0xFF3B6D11)),
        Tint(Color(0xFFE6F1FB), Color(0xFF185FA5)),
        Tint(Color(0xFFEEEDFE), Color(0xFF534AB7))
    )
    val night = listOf(
        Tint(Color(0xFF04342C), Color(0xFF9FE1CB)),
        Tint(Color(0xFF173404), Color(0xFFC0DD97)),
        Tint(Color(0xFF042C53), Color(0xFFB5D4F4)),
        Tint(Color(0xFF26215C), Color(0xFFCECBF6))
    )
    return (if (dark) night else light)[index % 4]
}
KHAZNA_EOF
mkdir -p app/src/main/java/com/khazna/docs/util
cat > app/src/main/java/com/khazna/docs/util/Util.kt <<'KHAZNA_EOF'
package com.khazna.docs.util

import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

fun formatSize(bytes: Long): String {
    if (bytes < 1024) return "$bytes B"
    val units = arrayOf("KB", "MB", "GB", "TB")
    var v = bytes.toDouble()
    var i = -1
    do {
        v /= 1024.0
        i++
    } while (v >= 1024.0 && i < units.lastIndex)
    return String.format(Locale.US, "%.1f %s", v, units[i])
}

fun formatDate(ts: Long): String =
    SimpleDateFormat("yyyy/MM/dd  HH:mm", Locale.ENGLISH).format(Date(ts))

fun backupStamp(): String =
    SimpleDateFormat("yyyyMMdd-HHmm", Locale.ENGLISH).format(Date())

/** تصنيف الملف حسب الامتداد أو نوع MIME. المفاتيح ثابتة وتُخزَّن في قاعدة البيانات. */
object Category {
    const val IMAGE = "image"
    const val PDF = "pdf"
    const val DOC = "doc"
    const val VIDEO = "video"
    const val AUDIO = "audio"
    const val ARCHIVE = "archive"
    const val OTHER = "other"

    val filterable = listOf(IMAGE, PDF, DOC, VIDEO, AUDIO, ARCHIVE, OTHER)

    fun label(key: String): String = when (key) {
        IMAGE -> "صور"
        PDF -> "PDF"
        DOC -> "مستندات"
        VIDEO -> "فيديو"
        AUDIO -> "صوت"
        ARCHIVE -> "أرشيف"
        else -> "أخرى"
    }

    private val imageExt = setOf("jpg", "jpeg", "png", "gif", "webp", "bmp", "heic", "heif", "svg", "tif", "tiff", "raw", "dng")
    private val videoExt = setOf("mp4", "mkv", "avi", "mov", "wmv", "webm", "3gp", "flv", "m4v", "mpg", "mpeg")
    private val audioExt = setOf("mp3", "wav", "aac", "m4a", "flac", "ogg", "opus", "amr", "wma")
    private val archiveExt = setOf("zip", "rar", "7z", "tar", "gz", "bz2", "xz", "tgz")
    private val docExt = setOf(
        "doc", "docx", "xls", "xlsx", "ppt", "pptx", "txt", "rtf", "odt", "ods", "odp",
        "csv", "md", "epub", "pages", "numbers", "key", "json", "xml", "html", "htm"
    )

    fun of(ext: String, mime: String): String {
        val e = ext.lowercase()
        val m = mime.lowercase()
        return when {
            e == "pdf" || m == "application/pdf" -> PDF
            e in imageExt || m.startsWith("image/") -> IMAGE
            e in videoExt || m.startsWith("video/") -> VIDEO
            e in audioExt || m.startsWith("audio/") -> AUDIO
            e in archiveExt || m == "application/zip" -> ARCHIVE
            e in docExt || m.startsWith("text/") -> DOC
            else -> OTHER
        }
    }
}
KHAZNA_EOF
mkdir -p app/src/main/res/drawable
cat > app/src/main/res/drawable/ic_launcher_foreground.xml <<'KHAZNA_EOF'
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="108"
    android:viewportHeight="108">
    <!-- درع -->
    <path
        android:fillColor="#FFFFFF"
        android:pathData="M54,28 L78,37 L78,54 C78,68 68,78 54,82 C40,78 30,68 30,54 L30,37 Z" />
    <!-- ثقب القفل -->
    <path
        android:fillColor="#0F766E"
        android:pathData="M54,43 m-5.5,0 a5.5,5.5 0 1,0 11,0 a5.5,5.5 0 1,0 -11,0" />
    <path
        android:fillColor="#0F766E"
        android:pathData="M51.5,46 L56.5,46 L58.5,63 L49.5,63 Z" />
</vector>
KHAZNA_EOF
mkdir -p app/src/main/res/mipmap-anydpi-v26
cat > app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml <<'KHAZNA_EOF'
<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background" />
    <foreground android:drawable="@drawable/ic_launcher_foreground" />
    <monochrome android:drawable="@drawable/ic_launcher_foreground" />
</adaptive-icon>
KHAZNA_EOF
mkdir -p app/src/main/res/values
cat > app/src/main/res/values/colors.xml <<'KHAZNA_EOF'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="khazna_window_bg">#FFF6FAF9</color>
    <color name="ic_launcher_background">#FF0F766E</color>
</resources>
KHAZNA_EOF
mkdir -p app/src/main/res/values
cat > app/src/main/res/values/strings.xml <<'KHAZNA_EOF'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="app_name">خزنة الوثائق</string>
</resources>
KHAZNA_EOF
mkdir -p app/src/main/res/values
cat > app/src/main/res/values/themes.xml <<'KHAZNA_EOF'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <style name="Theme.Khazna" parent="android:Theme.Material.Light.NoActionBar">
        <item name="android:windowBackground">@color/khazna_window_bg</item>
        <item name="android:statusBarColor">@android:color/transparent</item>
        <item name="android:navigationBarColor">@android:color/transparent</item>
    </style>
</resources>
KHAZNA_EOF
mkdir -p app/src/main/res/xml
cat > app/src/main/res/xml/backup_rules.xml <<'KHAZNA_EOF'
<?xml version="1.0" encoding="utf-8"?>
<!-- لا تُرسل أي بيانات للنسخ الاحتياطي التلقائي لـ Google: الملفات محلية فقط -->
<full-backup-content>
    <exclude domain="file" path="." />
    <exclude domain="database" path="." />
    <exclude domain="sharedpref" path="." />
</full-backup-content>
KHAZNA_EOF
mkdir -p app/src/main/res/xml
cat > app/src/main/res/xml/data_extraction_rules.xml <<'KHAZNA_EOF'
<?xml version="1.0" encoding="utf-8"?>
<data-extraction-rules>
    <cloud-backup>
        <exclude domain="file" path="." />
        <exclude domain="database" path="." />
        <exclude domain="sharedpref" path="." />
    </cloud-backup>
    <device-transfer>
        <exclude domain="file" path="." />
        <exclude domain="database" path="." />
        <exclude domain="sharedpref" path="." />
    </device-transfer>
</data-extraction-rules>
KHAZNA_EOF
mkdir -p app/src/main/res/xml
cat > app/src/main/res/xml/file_paths.xml <<'KHAZNA_EOF'
<?xml version="1.0" encoding="utf-8"?>
<paths>
    <files-path name="documents" path="documents/" />
</paths>
KHAZNA_EOF
cat > build.gradle.kts <<'KHAZNA_EOF'
plugins {
    id("com.android.application") version "8.9.1" apply false
    id("org.jetbrains.kotlin.android") version "2.1.10" apply false
    id("org.jetbrains.kotlin.plugin.compose") version "2.1.10" apply false
    id("com.google.devtools.ksp") version "2.1.10-1.0.31" apply false
}
KHAZNA_EOF
cat > gradle.properties <<'KHAZNA_EOF'
org.gradle.jvmargs=-Xmx3g -Dfile.encoding=UTF-8
org.gradle.caching=true
android.useAndroidX=true
android.nonTransitiveRClass=true
kotlin.code.style=official
KHAZNA_EOF
cat > settings.gradle.kts <<'KHAZNA_EOF'
pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}

rootProject.name = "KhaznaDocs"
include(":app")
KHAZNA_EOF
