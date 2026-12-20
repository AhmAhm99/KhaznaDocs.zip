mkdir -p KhaznaDocs
cd KhaznaDocs
cat > .gitignore <<'KHAZNA_EOF'
*.iml
.gradle/
local.properties
.idea/
build/
app/build/
captures/
.externalNativeBuild/
.cxx/
keystore.properties
*.jks
*.keystore
KHAZNA_EOF
mkdir -p app
cat > app/build.gradle.kts <<'KHAZNA_EOF'
import java.util.Properties
import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
    id("com.google.devtools.ksp")
}

// بيانات توقيع النسخة النهائية (اختيارية) تُقرأ من keystore.properties في جذر المشروع
val keystoreProps = Properties().apply {
    val f = rootProject.file("keystore.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}
val hasReleaseKey = keystoreProps.containsKey("storeFile")

android {
    namespace = "com.khazna.docs"
    compileSdk = 36

    defaultConfig {
        applicationId = "com.khazna.docs"
        minSdk = 26
        targetSdk = 36
        versionCode = 1
        versionName = "1.0.0"
    }

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                storeFile = rootProject.file(keystoreProps.getProperty("storeFile"))
                storePassword = keystoreProps.getProperty("storePassword")
                keyAlias = keystoreProps.getProperty("keyAlias")
                keyPassword = keystoreProps.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
            if (hasReleaseKey) signingConfig = signingConfigs.getByName("release")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }

    // يبقي اللغة العربية ضمن الحزمة دائماً
    bundle {
        language { enableSplit = false }
    }

    packaging {
        resources.excludes += "/META-INF/{AL2.0,LGPL2.1}"
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_17)
    }
}

ksp {
    arg("room.schemaLocation", "$projectDir/schemas")
}

dependencies {
    val composeBom = platform("androidx.compose:compose-bom:2025.02.00")
    implementation(composeBom)
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.ui:ui-tooling-preview")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-core")
    debugImplementation("androidx.compose.ui:ui-tooling")

    implementation("androidx.core:core-ktx:1.15.0")
    implementation("androidx.activity:activity-compose:1.10.0")
    implementation("androidx.fragment:fragment-ktx:1.8.5")
    implementation("androidx.lifecycle:lifecycle-runtime-ktx:2.8.7")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.8.7")
    implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.8.7")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.9.0")

    implementation("androidx.biometric:biometric:1.1.0")

    implementation("androidx.room:room-runtime:2.6.1")
    implementation("androidx.room:room-ktx:2.6.1")
    ksp("androidx.room:room-compiler:2.6.1")

    implementation("androidx.work:work-runtime-ktx:2.10.0")
}
KHAZNA_EOF
mkdir -p app
cat > app/proguard-rules.pro <<'KHAZNA_EOF'
# Room / WorkManager / Compose تضيف قواعدها تلقائياً.
# نحافظ على أسماء الكيانات لأن الأعمدة تُقرأ بالاسم عند الاستعادة.
-keep class com.khazna.docs.data.DocEntity { *; }
-keepattributes SourceFile,LineNumberTable
KHAZNA_EOF
mkdir -p app/src/main
cat > app/src/main/AndroidManifest.xml <<'KHAZNA_EOF'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">

    <!-- البصمة -->
    <uses-permission android:name="android.permission.USE_BIOMETRIC" />
    <!-- يُستخدم فقط عند تفعيل المستخدم للربط السحابي الاختياري -->
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />

    <uses-feature
        android:name="android.hardware.fingerprint"
        android:required="false" />

    <application
        android:name=".KhaznaApp"
        android:allowBackup="false"
        android:dataExtractionRules="@xml/data_extraction_rules"
        android:fullBackupContent="@xml/backup_rules"
        android:icon="@mipmap/ic_launcher"
        android:roundIcon="@mipmap/ic_launcher"
        android:label="@string/app_name"
        android:supportsRtl="true"
        android:enableOnBackInvokedCallback="true"
        android:theme="@style/Theme.Khazna">

        <activity
            android:name=".MainActivity"
            android:exported="true"
            android:configChanges="orientation|screenSize|screenLayout|smallestScreenSize|keyboardHidden|keyboard|uiMode|locale|layoutDirection|density|fontScale"
            android:windowSoftInputMode="adjustResize">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>

        <provider
            android:name="androidx.core.content.FileProvider"
            android:authorities="${applicationId}.fileprovider"
            android:exported="false"
            android:grantUriPermissions="true">
            <meta-data
                android:name="android.support.FILE_PROVIDER_PATHS"
                android:resource="@xml/file_paths" />
        </provider>
    </application>
</manifest>
KHAZNA_EOF
mkdir -p app/src/main/java/com/khazna/docs
cat > app/src/main/java/com/khazna/docs/KhaznaApp.kt <<'KHAZNA_EOF'
package com.khazna.docs

import android.app.Application
import com.khazna.docs.backup.BackupManager
import com.khazna.docs.cloud.CloudSync
import com.khazna.docs.data.AppDatabase
import com.khazna.docs.security.AppPrefs
import com.khazna.docs.storage.FileRepository

class KhaznaApp : Application() {
    lateinit var prefs: AppPrefs
        private set
    lateinit var db: AppDatabase
        private set
    lateinit var repo: FileRepository
        private set
    lateinit var backup: BackupManager
        private set

    override fun onCreate() {
        super.onCreate()
        prefs = AppPrefs(this)
        db = AppDatabase.get(this)
        repo = FileRepository(this, db.docDao())
        backup = BackupManager(this, db.docDao(), repo)
        repo.cleanTemp()
        if (prefs.settings.value.cloudEnabled) CloudSync.schedule(this)
    }
}
KHAZNA_EOF
mkdir -p app/src/main/java/com/khazna/docs
cat > app/src/main/java/com/khazna/docs/MainActivity.kt <<'KHAZNA_EOF'
package com.khazna.docs

import android.os.Bundle
import android.view.WindowManager
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.lifecycleScope
import androidx.lifecycle.repeatOnLifecycle
import com.khazna.docs.ui.AppRoot
import com.khazna.docs.ui.KhaznaTheme
import kotlinx.coroutines.launch

class MainActivity : FragmentActivity() {
    private val vm: MainViewModel by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()

        // منع لقطات الشاشة وإخفاء المحتوى في قائمة التطبيقات الأخيرة (قابل للتعطيل من الإعدادات)
        lifecycleScope.launch {
            repeatOnLifecycle(Lifecycle.State.CREATED) {
                vm.settings.collect { s ->
                    if (s.blockScreenshots) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    }
                }
            }
        }

        setContent {
            KhaznaTheme {
                // الواجهة عربية دائماً
                CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) {
                    AppRoot(vm, this@MainActivity)
                }
            }
        }
    }

    override fun onStart() {
        super.onStart()
        vm.onForegrounded()
    }

    override fun onStop() {
        super.onStop()
        if (!isChangingConfigurations) vm.onBackgrounded()
    }
}
KHAZNA_EOF
mkdir -p app/src/main/java/com/khazna/docs
cat > app/src/main/java/com/khazna/docs/MainViewModel.kt <<'KHAZNA_EOF'
package com.khazna.docs

import android.app.Application
import android.net.Uri
import android.os.SystemClock
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.khazna.docs.cloud.CloudClient
import com.khazna.docs.cloud.CloudSync
import com.khazna.docs.data.DocEntity
import com.khazna.docs.security.PinResult
import com.khazna.docs.storage.ImportResult
import com.khazna.docs.storage.IntegrityReport
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

data class ImportProgress(val index: Int, val total: Int)

class MainViewModel(app: Application) : AndroidViewModel(app) {
    private val kApp = app as KhaznaApp
    val prefs = kApp.prefs
    val repo = kApp.repo
    private val backup = kApp.backup
    private val dao = kApp.db.docDao()

    val settings = prefs.settings

    // ---------- القفل ----------
    private val _locked = MutableStateFlow(prefs.settings.value.pinEnabled)
    val locked: StateFlow<Boolean> = _locked.asStateFlow()

    private var backgroundAt = 0L
    private var suppressAt = 0L

    /** يُستدعى قبل فتح منتقي ملفات أو تطبيق خارجي كي لا يُقفل التطبيق عند العودة. */
    fun suppressLock() {
        suppressAt = SystemClock.elapsedRealtime()
    }

    fun onBackgrounded() {
        backgroundAt = SystemClock.elapsedRealtime()
    }

    fun onForegrounded() {
        val s = prefs.settings.value
        val now = SystemClock.elapsedRealtime()
        val suppressed = suppressAt != 0L && now - suppressAt < SUPPRESS_WINDOW_MS
        suppressAt = 0L
        if (suppressed || !s.pinEnabled || _locked.value || backgroundAt == 0L) return
        if (now - backgroundAt >= s.autoLockSeconds * 1000L) _locked.value = true
    }

    fun lockNow() {
        if (prefs.settings.value.pinEnabled) _locked.value = true
    }

    fun unlock() {
        _locked.value = false
    }

    suspend fun verifyPin(pin: String): PinResult = prefs.verifyPin(pin)

    suspend fun setPin(pin: String) {
        prefs.setPin(pin)
        _locked.value = false
    }

    fun disablePin() {
        prefs.clearPin()
        _locked.value = false
    }

    fun skipSetup() = prefs.skipSetup()
    fun setBiometric(on: Boolean) = prefs.setBiometric(on)
    fun setBlockScreenshots(on: Boolean) = prefs.setBlockScreenshots(on)
    fun setAutoLock(seconds: Int) = prefs.setAutoLock(seconds)

    // ---------- الفلاتر والقائمة ----------
    val query = MutableStateFlow("")
    val category = MutableStateFlow("")
    val folder = MutableStateFlow("")

    @OptIn(ExperimentalCoroutinesApi::class)
    val docs: StateFlow<List<DocEntity>> =
        combine(query, category, folder) { q, c, f -> Triple(q.trim(), c, f) }
            .flatMapLatest { (q, c, f) -> repo.observe(q, c, f) }
            .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), emptyList())

    val folders: StateFlow<List<String>> = repo.folders()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), emptyList())
    val docCount: StateFlow<Int> = repo.count()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), 0)
    val totalSize: StateFlow<Long> = repo.totalSize()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), 0L)
    val unsyncedCount: StateFlow<Int> = dao.unsyncedCount()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), 0)

    // ---------- رسائل وحالات العمل ----------
    private val _messages = MutableSharedFlow<String>(extraBufferCapacity = 16)
    val messages: SharedFlow<String> = _messages.asSharedFlow()
    fun say(msg: String) {
        _messages.tryEmit(msg)
    }

    private val _importProgress = MutableStateFlow<ImportProgress?>(null)
    val importProgress: StateFlow<ImportProgress?> = _importProgress.asStateFlow()

    private val _busy = MutableStateFlow<String?>(null)
    val busy: StateFlow<String?> = _busy.asStateFlow()

    private val _integrity = MutableStateFlow<IntegrityReport?>(null)
    val integrity: StateFlow<IntegrityReport?> = _integrity.asStateFlow()
    fun dismissIntegrity() {
        _integrity.value = null
    }

    // ---------- الاستيراد ----------
    fun importUris(uris: List<Uri>) {
        if (uris.isEmpty()) return
        if (_importProgress.value != null) {
            say("هناك عملية حفظ جارية، انتظر حتى تنتهي")
            return
        }
        viewModelScope.launch {
            var saved = 0
            var duplicates = 0
            val failed = mutableListOf<String>()
            try {
                uris.forEachIndexed { i, uri ->
                    _importProgress.value = ImportProgress(i + 1, uris.size)
                    when (val r = repo.importUri(uri)) {
                        is ImportResult.Saved -> saved++
                        is ImportResult.Duplicate -> duplicates++
                        is ImportResult.Failed -> failed += "${r.name}: ${r.reason}"
                    }
                }
            } finally {
                _importProgress.value = null
            }
            val parts = mutableListOf<String>()
            if (saved > 0) parts += "تم حفظ $saved ملف"
            if (duplicates > 0) parts += "$duplicates موجود مسبقاً"
            if (failed.isNotEmpty()) parts += "فشل ${failed.size}: ${failed.first()}"
            say(parts.joinToString(" • ").ifEmpty { "لم يتم حفظ أي ملف" })
            if (saved > 0 && prefs.settings.value.cloudEnabled) CloudSync.schedule(getApplication())
        }
    }

    // ---------- إدارة الملفات ----------
    fun rename(doc: DocEntity, name: String) = viewModelScope.launch {
        if (!repo.rename(doc, name)) say("الاسم غير صالح أو لم يتغيّر")
    }

    fun moveToFolder(doc: DocEntity, name: String) = viewModelScope.launch {
        repo.moveToFolder(doc, name)
        if (folder.value.isNotEmpty() && folder.value != name.trim()) folder.value = ""
    }

    fun delete(doc: DocEntity) = viewModelScope.launch {
        try {
            repo.delete(doc)
            say("تم حذف «${doc.name}»")
        } catch (e: Exception) {
            say("تعذّر الحذف: ${e.message}")
        }
    }

    // ---------- النسخ الاحتياطي والفحص ----------
    fun createBackup(out: Uri) {
        if (_busy.value != null) return
        viewModelScope.launch {
            _busy.value = "جارٍ إنشاء النسخة الاحتياطية…"
            try {
                val r = backup.create(out) { i, n -> _busy.value = "جارٍ إنشاء النسخة الاحتياطية… $i/$n" }
                prefs.setLastBackup(System.currentTimeMillis())
                val extra = if (r.missing > 0) " (تعذّر تضمين ${r.missing} ملف مفقود)" else ""
                say("تم إنشاء النسخة الاحتياطية: ${r.files} ملف$extra")
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                say("فشل إنشاء النسخة: ${e.message}")
            } finally {
                _busy.value = null
            }
        }
    }

    fun restoreBackup(src: Uri) {
        if (_busy.value != null) return
        viewModelScope.launch {
            _busy.value = "جارٍ الاستعادة…"
            try {
                val r = backup.restore(src) { i, n -> _busy.value = "جارٍ الاستعادة… $i/$n" }
                val parts = mutableListOf("تمت استعادة ${r.restored} ملف")
                if (r.skipped > 0) parts += "${r.skipped} موجود مسبقاً"
                if (r.failed > 0) parts += "${r.failed} فشل أو تالف"
                say(parts.joinToString(" • "))
                if (r.restored > 0 && prefs.settings.value.cloudEnabled) CloudSync.schedule(getApplication())
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                say("فشلت الاستعادة: ${e.message}")
            } finally {
                _busy.value = null
            }
        }
    }

    fun verifyIntegrity() {
        if (_busy.value != null) return
        viewModelScope.launch {
            _busy.value = "جارٍ فحص الملفات…"
            try {
                _integrity.value = repo.verifyAll { i, n -> _busy.value = "جارٍ فحص الملفات… $i/$n" }
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                say("فشل الفحص: ${e.message}")
            } finally {
                _busy.value = null
            }
        }
    }

    // ---------- الربط السحابي ----------
    fun saveCloud(url: String, bucket: String, key: String?): Boolean {
        val u = url.trim().trimEnd('/')
        val b = bucket.trim()
        if (!u.startsWith("https://")) {
            say("عنوان الخادم يجب أن يبدأ بـ https://")
            return false
        }
        if (!CloudClient.BUCKET_REGEX.matches(b)) {
            say("اسم الـ bucket يقبل الحروف الإنجليزية والأرقام و - و _ فقط")
            return false
        }
        if (key.isNullOrBlank() && !prefs.settings.value.cloudKeySet) {
            say("أدخل مفتاح الخادم")
            return false
        }
        prefs.saveCloud(u, b, key?.trim())
        say("تم حفظ إعدادات الربط")
        return true
    }

    fun testCloud() {
        if (_busy.value != null) return
        viewModelScope.launch {
            val client = CloudClient.fromPrefs(prefs)
            if (client == null) {
                say("أكمل إعدادات الخادم أولاً")
                return@launch
            }
            _busy.value = "جارٍ اختبار الاتصال…"
            val result = withContext(Dispatchers.IO) { runCatching { client.ping() } }
            _busy.value = null
            say(if (result.isSuccess) "الاتصال ناجح" else "فشل الاتصال: ${result.exceptionOrNull()?.message}")
        }
    }

    fun setCloudEnabled(on: Boolean) {
        prefs.setCloudEnabled(on)
        if (on) {
            CloudSync.schedule(getApplication())
            say("سيتم رفع الملفات عند توفر الإنترنت")
        } else {
            CloudSync.cancel(getApplication())
        }
    }

    fun syncNow() {
        if (CloudClient.fromPrefs(prefs) == null) {
            say("أكمل إعدادات الخادم أولاً")
            return
        }
        CloudSync.schedule(getApplication())
        say("تمت جدولة المزامنة، ستبدأ عند توفر الإنترنت")
    }

    private companion object {
        const val SUPPRESS_WINDOW_MS = 5 * 60 * 1000L
    }
}
KHAZNA_EOF
mkdir -p app/src/main/java/com/khazna/docs/backup
cat > app/src/main/java/com/khazna/docs/backup/BackupManager.kt <<'KHAZNA_EOF'
package com.khazna.docs.backup

import android.content.Context
import android.net.Uri
import com.khazna.docs.data.DocDao
import com.khazna.docs.data.DocEntity
import com.khazna.docs.storage.FileRepository
import com.khazna.docs.storage.FileRepository.Companion.toHex
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.BufferedInputStream
import java.io.BufferedOutputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.IOException
import java.security.MessageDigest
import java.util.zip.Deflater
import java.util.zip.ZipEntry
import java.util.zip.ZipInputStream
import java.util.zip.ZipOutputStream
import kotlin.coroutines.coroutineContext

data class BackupResult(val files: Int, val missing: Int, val bytes: Long)
data class RestoreResult(val restored: Int, val skipped: Int, val failed: Int)

/**
 * نسخة احتياطية محلية واحدة بصيغة ZIP:
 *   manifest.json        بيانات كل الملفات (الاسم، الصيغة، الحجم، التاريخ، المجلد، التجزئة…)
 *   files/<storedName>   الملفات نفسها
 * تعمل بالكامل بدون إنترنت، والاستعادة تتحقق من تجزئة كل ملف قبل إدخاله.
 */
class BackupManager(
    private val context: Context,
    private val dao: DocDao,
    private val repo: FileRepository
) {

    suspend fun create(out: Uri, onProgress: (Int, Int) -> Unit): BackupResult =
        withContext(Dispatchers.IO) {
            val docs = dao.all()
            val present = docs.filter { repo.fileOf(it).isFile }
            val missing = docs.size - present.size

            val manifest = JSONObject().apply {
                put("format", FORMAT)
                put("version", 1)
                put("createdAt", System.currentTimeMillis())
                put("documents", JSONArray().also { arr ->
                    present.forEach { d ->
                        arr.put(JSONObject().apply {
                            put("id", d.id)
                            put("name", d.name)
                            put("extension", d.extension)
                            put("mimeType", d.mimeType)
                            put("category", d.category)
                            put("size", d.size)
                            put("checksum", d.checksum)
                            put("storedName", d.storedName)
                            put("folder", d.folder)
                            put("addedAt", d.addedAt)
                        })
                    }
                })
            }

            val os = context.contentResolver.openOutputStream(out, "w")
                ?: throw IOException("تعذّر فتح وجهة النسخة الاحتياطية")
            var bytes = 0L
            ZipOutputStream(BufferedOutputStream(os, BUFFER)).use { zip ->
                zip.setLevel(Deflater.BEST_SPEED)
                zip.putNextEntry(ZipEntry("manifest.json"))
                zip.write(manifest.toString().toByteArray(Charsets.UTF_8))
                zip.closeEntry()

                present.forEachIndexed { i, d ->
                    coroutineContext.ensureActive()
                    onProgress(i + 1, present.size)
                    zip.putNextEntry(ZipEntry("files/${d.storedName}"))
                    FileInputStream(repo.fileOf(d)).use { it.copyTo(zip, BUFFER) }
                    zip.closeEntry()
                    bytes += d.size
                }
            }
            BackupResult(present.size, missing, bytes)
        }

    suspend fun restore(src: Uri, onProgress: (Int, Int) -> Unit): RestoreResult =
        withContext(Dispatchers.IO) {
            val input = context.contentResolver.openInputStream(src)
                ?: throw IOException("تعذّر فتح ملف النسخة الاحتياطية")

            ZipInputStream(BufferedInputStream(input, BUFFER)).use { zip ->
                val first = zip.nextEntry
                if (first == null || first.name != "manifest.json") {
                    throw IOException("ملف النسخة الاحتياطية غير صالح")
                }
                val root = try {
                    JSONObject(String(readLimited(zip, MAX_MANIFEST), Charsets.UTF_8))
                } catch (e: Exception) {
                    throw IOException("ملف النسخة الاحتياطية تالف")
                }
                if (root.optString("format") != FORMAT) throw IOException("ليست نسخة احتياطية من هذا التطبيق")

                val meta = HashMap<String, DocEntity>()
                val arr = root.getJSONArray("documents")
                for (i in 0 until arr.length()) {
                    parse(arr.getJSONObject(i))?.let { meta[it.storedName] = it }
                }

                var restored = 0
                var skipped = 0
                var failed = 0
                val seen = HashSet<String>()

                while (true) {
                    coroutineContext.ensureActive()
                    val entry = zip.nextEntry ?: break
                    if (entry.isDirectory || !entry.name.startsWith("files/")) continue
                    val stored = entry.name.removePrefix("files/")
                    val d = meta[stored] ?: continue
                    seen += stored
                    onProgress(seen.size, meta.size)

                    if (dao.get(d.id) != null || dao.byChecksum(d.checksum) != null) {
                        skipped++
                        continue
                    }
                    if (restoreOne(zip, d)) restored++ else failed++
                }
                failed += meta.keys.count { it !in seen }
                RestoreResult(restored, skipped, failed)
            }
        }

    private suspend fun restoreOne(zip: ZipInputStream, d: DocEntity): Boolean {
        val tmp = File(repo.docsDir, "${d.id}.part")
        val dest = File(repo.docsDir, d.storedName)
        return try {
            val md = MessageDigest.getInstance("SHA-256")
            var total = 0L
            FileOutputStream(tmp).use { out ->
                val buf = ByteArray(BUFFER)
                while (true) {
                    val n = zip.read(buf)
                    if (n < 0) break
                    out.write(buf, 0, n)
                    md.update(buf, 0, n)
                    total += n
                }
                out.flush()
                out.fd.sync()
            }
            if (total != d.size || md.digest().toHex() != d.checksum) return false
            if (dest.exists() || !tmp.renameTo(dest)) return false
            try {
                dao.insert(d.copy(synced = false))
                true
            } catch (e: Exception) {
                dest.delete()
                false
            }
        } catch (e: IOException) {
            false
        } finally {
            if (tmp.exists()) tmp.delete()
        }
    }

    private fun parse(o: JSONObject): DocEntity? = runCatching {
        val stored = o.getString("storedName")
        val checksum = o.getString("checksum")
        // حماية من مسارات خبيثة داخل الأرشيف (Zip Slip)
        if (!STORED_NAME.matches(stored) || !CHECKSUM.matches(checksum)) return null
        val id = o.getString("id")
        if (!ID.matches(id)) return null
        DocEntity(
            id = id,
            name = FileRepository.sanitizeName(o.getString("name")).ifBlank { "ملف" },
            extension = o.optString("extension", "").take(10),
            mimeType = o.optString("mimeType", "application/octet-stream"),
            category = o.optString("category", "other"),
            size = o.getLong("size"),
            checksum = checksum,
            storedName = stored,
            folder = o.optString("folder", "").take(40),
            addedAt = o.optLong("addedAt", System.currentTimeMillis()),
            synced = false
        )
    }.getOrNull()

    private fun readLimited(input: java.io.InputStream, limit: Int): ByteArray {
        val out = ByteArrayOutputStream()
        val buf = ByteArray(8192)
        while (true) {
            val n = input.read(buf)
            if (n < 0) break
            if (out.size() + n > limit) throw IOException("manifest كبير جداً")
            out.write(buf, 0, n)
        }
        return out.toByteArray()
    }

    private companion object {
        const val FORMAT = "khazna-backup"
        const val BUFFER = 256 * 1024
        const val MAX_MANIFEST = 64 * 1024 * 1024
        val STORED_NAME = Regex("[A-Za-z0-9-]{1,64}(\\.[A-Za-z0-9]{1,10})?")
        val CHECKSUM = Regex("[0-9a-f]{64}")
        val ID = Regex("[A-Za-z0-9-]{1,64}")
    }
}
KHAZNA_EOF
mkdir -p app/src/main/java/com/khazna/docs/cloud
cat > app/src/main/java/com/khazna/docs/cloud/Cloud.kt <<'KHAZNA_EOF'
package com.khazna.docs.cloud

import android.content.Context
import androidx.work.BackoffPolicy
import androidx.work.CoroutineWorker
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.khazna.docs.KhaznaApp
import com.khazna.docs.security.AppPrefs
import java.io.File
import java.io.FileInputStream
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.TimeUnit

class CloudHttpException(val code: Int, message: String) : IOException(message)

/**
 * عميل بسيط لـ Supabase Storage (REST). المزامنة اختيارية، ترفع الملفات فقط
 * إلى الخادم الذي يحدده المستخدم، ولا يتأثر الخزن المحلي بها.
 */
class CloudClient(baseUrl: String, private val bucket: String, private val key: String) {
    private val base = baseUrl.trimEnd('/')

    fun ping() {
        val c = open("$base/storage/v1/bucket/$bucket", "GET")
        try {
            check(c)
        } finally {
            c.disconnect()
        }
    }

    fun upload(file: File, objectPath: String, mime: String) {
        val c = open("$base/storage/v1/object/$bucket/$objectPath", "POST")
        try {
            c.doOutput = true
            c.setRequestProperty("Content-Type", mime)
            c.setRequestProperty("x-upsert", "true")
            c.setFixedLengthStreamingMode(file.length())
            c.readTimeout = 180_000
            c.outputStream.use { out -> FileInputStream(file).use { it.copyTo(out, 64 * 1024) } }
            check(c)
        } finally {
            c.disconnect()
        }
    }

    private fun open(url: String, method: String): HttpURLConnection {
        val c = URL(url).openConnection() as HttpURLConnection
        c.requestMethod = method
        c.connectTimeout = 20_000
        c.readTimeout = 30_000
        c.setRequestProperty("apikey", key)
        c.setRequestProperty("Authorization", "Bearer $key")
        return c
    }

    private fun check(c: HttpURLConnection) {
        val code = c.responseCode
        if (code !in 200..299) {
            val body = runCatching { c.errorStream?.bufferedReader()?.readText()?.take(200) }.getOrNull()
            throw CloudHttpException(code, "HTTP $code ${body.orEmpty()}".trim())
        }
    }

    companion object {
        val BUCKET_REGEX = Regex("[A-Za-z0-9_-]{1,63}")

        fun fromPrefs(prefs: AppPrefs): CloudClient? {
            val s = prefs.settings.value
            val key = prefs.cloudKey() ?: return null
            if (!s.cloudUrl.startsWith("https://") || !BUCKET_REGEX.matches(s.cloudBucket)) return null
            return CloudClient(s.cloudUrl, s.cloudBucket, key)
        }
    }
}

class SyncWorker(ctx: Context, params: WorkerParameters) : CoroutineWorker(ctx, params) {
    override suspend fun doWork(): Result {
        val app = applicationContext as KhaznaApp
        if (!app.prefs.settings.value.cloudEnabled) return Result.success()
        val client = CloudClient.fromPrefs(app.prefs) ?: run {
            app.prefs.setCloudError("إعدادات الخادم غير مكتملة")
            return Result.failure()
        }
        val dao = app.db.docDao()
        for (d in dao.unsynced()) {
            val f = app.repo.fileOf(d)
            if (!f.isFile) continue
            try {
                client.upload(f, "${d.id}/${d.storedName}", d.mimeType)
                dao.markSynced(d.id)
            } catch (e: CloudHttpException) {
                app.prefs.setCloudError(e.message ?: "خطأ من الخادم")
                return if (e.code >= 500 || e.code == 429) Result.retry() else Result.failure()
            } catch (e: IOException) {
                return Result.retry()
            }
        }
        app.prefs.setLastSync(System.currentTimeMillis())
        return Result.success()
    }
}

object CloudSync {
    private const val NOW = "khazna_cloud_sync_now"
    private const val PERIODIC = "khazna_cloud_sync_periodic"

    private val constraints = Constraints.Builder()
        .setRequiredNetworkType(NetworkType.CONNECTED)
        .build()

    /** يجدول رفعاً فور توفر الاتصال + رفعاً دورياً كل 12 ساعة. */
    fun schedule(context: Context) {
        val wm = WorkManager.getInstance(context)
        wm.enqueueUniqueWork(
            NOW, ExistingWorkPolicy.REPLACE,
            OneTimeWorkRequestBuilder<SyncWorker>()
                .setConstraints(constraints)
                .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 30, TimeUnit.SECONDS)
                .build()
        )
        wm.enqueueUniquePeriodicWork(
            PERIODIC, ExistingPeriodicWorkPolicy.KEEP,
            PeriodicWorkRequestBuilder<SyncWorker>(12, TimeUnit.HOURS)
                .setConstraints(constraints)
                .build()
        )
    }

    fun cancel(context: Context) {
        val wm = WorkManager.getInstance(context)
        wm.cancelUniqueWork(NOW)
        wm.cancelUniqueWork(PERIODIC)
    }
}
KHAZNA_EOF
mkdir -p KhaznaDocs
cd KhaznaDocs
mkdir -p app/src/main/java/com/khazna/docs/data
cat > app/src/main/java/com/khazna/docs/data/Db.kt <<'KHAZNA_EOF'
package com.khazna.docs.data

import android.content.Context
import androidx.room.Dao
import androidx.room.Database
import androidx.room.Entity
import androidx.room.Index
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.PrimaryKey
import androidx.room.Query
import androidx.room.Room
import androidx.room.RoomDatabase
import androidx.room.Update
import kotlinx.coroutines.flow.Flow

/**
 * سجل ملف محفوظ. الملف نفسه موجود داخل filesDir/documents/<storedName>.
 */
@Entity(
    tableName = "documents",
    indices = [Index("checksum"), Index("category"), Index("folder")]
)
data class DocEntity(
    @PrimaryKey val id: String,
    val name: String,
    val extension: String,
    val mimeType: String,
    val category: String,
    val size: Long,
    val checksum: String,      // SHA-256
    val storedName: String,    // اسم الملف داخل مجلد التطبيق (المسار النسبي)
    val folder: String = "",
    val addedAt: Long,
    val synced: Boolean = false
)

@Dao
interface DocDao {
    @Query(
        "SELECT * FROM documents " +
            "WHERE (:q = '' OR name LIKE '%' || :q || '%') " +
            "AND (:cat = '' OR category = :cat) " +
            "AND (:folder = '' OR folder = :folder) " +
            "ORDER BY addedAt DESC"
    )
    fun observe(q: String, cat: String, folder: String): Flow<List<DocEntity>>

    @Query("SELECT * FROM documents")
    suspend fun all(): List<DocEntity>

    @Query("SELECT * FROM documents WHERE id = :id")
    suspend fun get(id: String): DocEntity?

    @Query("SELECT * FROM documents WHERE checksum = :checksum LIMIT 1")
    suspend fun byChecksum(checksum: String): DocEntity?

    @Insert(onConflict = OnConflictStrategy.ABORT)
    suspend fun insert(doc: DocEntity)

    @Update
    suspend fun update(doc: DocEntity)

    @Query("DELETE FROM documents WHERE id = :id")
    suspend fun delete(id: String)

    @Query("SELECT DISTINCT folder FROM documents WHERE folder != '' ORDER BY folder")
    fun folders(): Flow<List<String>>

    @Query("SELECT COUNT(*) FROM documents")
    fun count(): Flow<Int>

    @Query("SELECT COALESCE(SUM(size), 0) FROM documents")
    fun totalSize(): Flow<Long>

    @Query("SELECT * FROM documents WHERE synced = 0")
    suspend fun unsynced(): List<DocEntity>

    @Query("SELECT COUNT(*) FROM documents WHERE synced = 0")
    fun unsyncedCount(): Flow<Int>

    @Query("UPDATE documents SET synced = 1 WHERE id = :id")
    suspend fun markSynced(id: String)

    @Query("UPDATE documents SET synced = 0")
    suspend fun markAllUnsynced()
}

@Database(entities = [DocEntity::class], version = 1, exportSchema = true)
abstract class AppDatabase : RoomDatabase() {
    abstract fun docDao(): DocDao

    companion object {
        @Volatile
        private var instance: AppDatabase? = null

        fun get(context: Context): AppDatabase =
            instance ?: synchronized(this) {
                instance ?: Room.databaseBuilder(
                    context.applicationContext,
                    AppDatabase::class.java,
                    "khazna.db"
                ).build().also { instance = it }
            }
    }
}
KHAZNA_EOF
mkdir -p app/src/main/java/com/khazna/docs/security
cat > app/src/main/java/com/khazna/docs/security/AppPrefs.kt <<'KHAZNA_EOF'
package com.khazna.docs.security

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.withContext
import java.security.KeyStore
import java.security.MessageDigest
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec

data class Settings(
    val pinEnabled: Boolean,
    val pinLength: Int,
    val setupSkipped: Boolean,
    val biometricEnabled: Boolean,
    val blockScreenshots: Boolean,
    val autoLockSeconds: Int,
    val cloudEnabled: Boolean,
    val cloudUrl: String,
    val cloudBucket: String,
    val cloudKeySet: Boolean,
    val cloudError: String,
    val lastBackupAt: Long,
    val lastSyncAt: Long
)

sealed class PinResult {
    data object Ok : PinResult()
    data class Wrong(val attemptsLeft: Int) : PinResult()
    data class Locked(val seconds: Int) : PinResult()
}

/** تشفير نصوص حساسة (مثل مفتاح الخادم السحابي) بمفتاح AES-GCM داخل Android Keystore. */
private object SecretBox {
    private const val ALIAS = "khazna_secret_key"

    private fun key(): SecretKey {
        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (ks.getKey(ALIAS, null) as? SecretKey)?.let { return it }
        val gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        gen.init(
            KeyGenParameterSpec.Builder(
                ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build()
        )
        return gen.generateKey()
    }

    fun encrypt(plain: String): String {
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.ENCRYPT_MODE, key())
        val ct = c.doFinal(plain.toByteArray(Charsets.UTF_8))
        return Base64.encodeToString(c.iv + ct, Base64.NO_WRAP)
    }

    fun decrypt(encoded: String): String? = runCatching {
        val all = Base64.decode(encoded, Base64.NO_WRAP)
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, all, 0, 12))
        String(c.doFinal(all, 12, all.size - 12), Charsets.UTF_8)
    }.getOrNull()
}

/**
 * كل إعدادات التطبيق والأمان. الرقم السري لا يُحفظ أبداً كنص: يُحفظ ناتج PBKDF2-HMAC-SHA256 مع salt عشوائي.
 */
class AppPrefs(context: Context) {
    private val sp = context.applicationContext
        .getSharedPreferences("khazna_prefs", Context.MODE_PRIVATE)

    private val _settings = MutableStateFlow(read())
    val settings: StateFlow<Settings> = _settings.asStateFlow()

    private fun read() = Settings(
        pinEnabled = sp.getString(K_PIN_HASH, null) != null,
        pinLength = sp.getInt(K_PIN_LEN, 4),
        setupSkipped = sp.getBoolean(K_SETUP_SKIPPED, false),
        biometricEnabled = sp.getBoolean(K_BIO, false),
        blockScreenshots = sp.getBoolean(K_SECURE, true),
        autoLockSeconds = sp.getInt(K_AUTOLOCK, 15),
        cloudEnabled = sp.getBoolean(K_CLOUD_ON, false),
        cloudUrl = sp.getString(K_CLOUD_URL, "") ?: "",
        cloudBucket = sp.getString(K_CLOUD_BUCKET, "") ?: "",
        cloudKeySet = sp.getString(K_CLOUD_KEY, null) != null,
        cloudError = sp.getString(K_CLOUD_ERR, "") ?: "",
        lastBackupAt = sp.getLong(K_LAST_BACKUP, 0L),
        lastSyncAt = sp.getLong(K_LAST_SYNC, 0L)
    )

    private fun commit(block: android.content.SharedPreferences.Editor.() -> Unit) {
        sp.edit().apply(block).commit()
        _settings.value = read()
    }

    // ---------- الرقم السري ----------

    private fun hash(pin: String, salt: ByteArray): ByteArray {
        val spec = PBEKeySpec(pin.toCharArray(), salt, PBKDF2_ITERATIONS, 256)
        return SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(spec).encoded
    }

    suspend fun setPin(pin: String) = withContext(Dispatchers.Default) {
        val salt = ByteArray(16).also { SecureRandom().nextBytes(it) }
        val h = hash(pin, salt)
        commit {
            putString(K_PIN_SALT, Base64.encodeToString(salt, Base64.NO_WRAP))
            putString(K_PIN_HASH, Base64.encodeToString(h, Base64.NO_WRAP))
            putInt(K_PIN_LEN, pin.length)
            putInt(K_PIN_FAILS, 0)
            putLong(K_PIN_LOCK_UNTIL, 0L)
            putBoolean(K_SETUP_SKIPPED, false)
        }
    }

    suspend fun verifyPin(pin: String): PinResult = withContext(Dispatchers.Default) {
        val now = System.currentTimeMillis()
        val until = sp.getLong(K_PIN_LOCK_UNTIL, 0L)
        if (until > now) return@withContext PinResult.Locked(((until - now + 999) / 1000).toInt())

        val saltS = sp.getString(K_PIN_SALT, null)
        val hashS = sp.getString(K_PIN_HASH, null)
        if (saltS == null || hashS == null) return@withContext PinResult.Ok

        val expected = Base64.decode(hashS, Base64.NO_WRAP)
        val actual = hash(pin, Base64.decode(saltS, Base64.NO_WRAP))
        if (MessageDigest.isEqual(expected, actual)) {
            sp.edit().putInt(K_PIN_FAILS, 0).putLong(K_PIN_LOCK_UNTIL, 0L).commit()
            return@withContext PinResult.Ok
        }

        val fails = sp.getInt(K_PIN_FAILS, 0) + 1
        if (fails >= MAX_FREE_ATTEMPTS) {
            val step = (fails - MAX_FREE_ATTEMPTS).coerceAtMost(5)
            val delaySec = minOf(30L shl step, 900L)
            sp.edit().putInt(K_PIN_FAILS, fails)
                .putLong(K_PIN_LOCK_UNTIL, now + delaySec * 1000).commit()
            PinResult.Locked(delaySec.toInt())
        } else {
            sp.edit().putInt(K_PIN_FAILS, fails).commit()
            PinResult.Wrong(MAX_FREE_ATTEMPTS - fails)
        }
    }

    fun clearPin() = commit {
        remove(K_PIN_HASH)
        remove(K_PIN_SALT)
        putBoolean(K_BIO, false)
        putBoolean(K_SETUP_SKIPPED, true)
        putInt(K_PIN_FAILS, 0)
        putLong(K_PIN_LOCK_UNTIL, 0L)
    }

    fun skipSetup() = commit { putBoolean(K_SETUP_SKIPPED, true) }

    // ---------- إعدادات عامة ----------

    fun setBiometric(on: Boolean) = commit { putBoolean(K_BIO, on) }
    fun setBlockScreenshots(on: Boolean) = commit { putBoolean(K_SECURE, on) }
    fun setAutoLock(seconds: Int) = commit { putInt(K_AUTOLOCK, seconds) }
    fun setLastBackup(ts: Long) = commit { putLong(K_LAST_BACKUP, ts) }

    // ---------- الربط السحابي ----------

    fun saveCloud(url: String, bucket: String, key: String?) = commit {
        putString(K_CLOUD_URL, url)
        putString(K_CLOUD_BUCKET, bucket)
        if (!key.isNullOrBlank()) putString(K_CLOUD_KEY, SecretBox.encrypt(key))
        remove(K_CLOUD_ERR)
    }

    fun cloudKey(): String? = sp.getString(K_CLOUD_KEY, null)?.let { SecretBox.decrypt(it) }
    fun setCloudEnabled(on: Boolean) = commit { putBoolean(K_CLOUD_ON, on) }
    fun setCloudError(msg: String) = commit { putString(K_CLOUD_ERR, msg) }
    fun setLastSync(ts: Long) = commit {
        putLong(K_LAST_SYNC, ts)
        remove(K_CLOUD_ERR)
    }

    private companion object {
        const val PBKDF2_ITERATIONS = 150_000
        const val MAX_FREE_ATTEMPTS = 5

        const val K_PIN_HASH = "pin_hash"
        const val K_PIN_SALT = "pin_salt"
        const val K_PIN_LEN = "pin_len"
        const val K_PIN_FAILS = "pin_fails"
        const val K_PIN_LOCK_UNTIL = "pin_lock_until"
        const val K_SETUP_SKIPPED = "setup_skipped"
        const val K_BIO = "biometric"
        const val K_SECURE = "block_screenshots"
        const val K_AUTOLOCK = "autolock_seconds"
        const val K_CLOUD_ON = "cloud_enabled"
        const val K_CLOUD_URL = "cloud_url"
        const val K_CLOUD_BUCKET = "cloud_bucket"
        const val K_CLOUD_KEY = "cloud_key_enc"
        const val K_CLOUD_ERR = "cloud_error"
        const val K_LAST_BACKUP = "last_backup"
        const val K_LAST_SYNC = "last_sync"
    }
}
KHAZNA_EOF
mkdir -p app/src/main/java/com/khazna/docs/security
cat > app/src/main/java/com/khazna/docs/security/Biometrics.kt <<'KHAZNA_EOF'
package com.khazna.docs.security

import android.content.Context
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricManager.Authenticators.BIOMETRIC_STRONG
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity

object Biometrics {

    fun canUse(context: Context): Boolean =
        BiometricManager.from(context).canAuthenticate(BIOMETRIC_STRONG) ==
            BiometricManager.BIOMETRIC_SUCCESS

    /**
     * يعرض نافذة البصمة. [onFailure] يُستدعى عند الإلغاء أو الخطأ النهائي
     * (فيبقى إدخال الرقم السري متاحاً دائماً).
     */
    fun prompt(
        activity: FragmentActivity,
        title: String,
        subtitle: String,
        onSuccess: () -> Unit,
        onFailure: (String) -> Unit = {}
    ) {
        runCatching {
            val executor = ContextCompat.getMainExecutor(activity)
            val prompt = BiometricPrompt(
                activity, executor,
                object : BiometricPrompt.AuthenticationCallback() {
                    override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) {
                        onSuccess()
                    }

                    override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                        onFailure(errString.toString())
                    }
                }
            )
            val info = BiometricPrompt.PromptInfo.Builder()
                .setTitle(title)
                .setSubtitle(subtitle)
                .setNegativeButtonText("استخدام الرقم السري")
                .setAllowedAuthenticators(BIOMETRIC_STRONG)
                .setConfirmationRequired(false)
                .build()
            prompt.authenticate(info)
        }.onFailure { onFailure(it.message ?: "تعذّر تشغيل البصمة") }
    }
}
KHAZNA_EOF
mkdir -p app/src/main/java/com/khazna/docs/storage
cat > app/src/main/java/com/khazna/docs/storage/FileRepository.kt <<'KHAZNA_EOF'
package com.khazna.docs.storage

import android.content.Context
import android.net.Uri
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import com.khazna.docs.data.DocDao
import com.khazna.docs.data.DocEntity
import com.khazna.docs.util.Category
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.IOException
import java.security.MessageDigest
import java.util.UUID
import kotlin.coroutines.coroutineContext

sealed class ImportResult {
    data class Saved(val doc: DocEntity) : ImportResult()
    data class Duplicate(val name: String) : ImportResult()
    data class Failed(val name: String, val reason: String) : ImportResult()
}

data class IntegrityReport(
    val checked: Int,
    val missing: List<String>,
    val corrupted: List<String>
) {
    val ok: Boolean get() = missing.isEmpty() && corrupted.isEmpty()
}

/**
 * المسؤول الوحيد عن الملفات داخل الذاكرة الداخلية للتطبيق (filesDir/documents).
 *
 * قاعدة الحفظ: الملف يُنسخ كاملاً إلى ملف مؤقت .part، تُحسب SHA-256 أثناء النسخ،
 * ثم يُعاد قراءة الملف المنسوخ للتحقق من الحجم والتجزئة، وبعدها فقط يُعاد تسميته
 * إلى مكانه النهائي ويُسجَّل في قاعدة البيانات. أي فشل يحذف الملف المؤقت ولا يترك سجلاً.
 */
class FileRepository(private val context: Context, private val dao: DocDao) {

    val docsDir: File = File(context.filesDir, "documents").apply { mkdirs() }

    fun observe(q: String, cat: String, folder: String) = dao.observe(q, cat, folder)
    fun folders() = dao.folders()
    fun count() = dao.count()
    fun totalSize() = dao.totalSize()

    fun fileOf(doc: DocEntity): File = File(docsDir, doc.storedName)

    fun uriFor(doc: DocEntity): Uri =
        FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", fileOf(doc))

    /** حذف ملفات النسخ غير المكتملة التي خلّفها إغلاق مفاجئ. */
    fun cleanTemp() {
        docsDir.listFiles { f -> f.name.endsWith(".part") }?.forEach { it.delete() }
    }

    suspend fun importUri(uri: Uri): ImportResult = withContext(Dispatchers.IO) {
        var displayName = "ملف"
        try {
            var declared = -1L
            context.contentResolver.query(
                uri, arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE), null, null, null
            )?.use { c ->
                if (c.moveToFirst()) {
                    val ni = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    val si = c.getColumnIndex(OpenableColumns.SIZE)
                    if (ni >= 0 && !c.isNull(ni)) displayName = c.getString(ni)
                    if (si >= 0 && !c.isNull(si)) declared = c.getLong(si)
                }
            }
            doImport(uri, displayName, declared)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            ImportResult.Failed(displayName, e.message ?: "خطأ غير معروف")
        }
    }

    private suspend fun doImport(uri: Uri, rawName: String, declared: Long): ImportResult {
        val name = sanitizeName(rawName)
        val ext = name.substringAfterLast('.', "").lowercase().filter { it.isLetterOrDigit() }.take(10)
        val mime = context.contentResolver.getType(uri)
            ?: MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext)
            ?: "application/octet-stream"

        if (declared > 0 && docsDir.usableSpace < declared + MIN_FREE_BYTES) {
            return ImportResult.Failed(name, "مساحة التخزين غير كافية")
        }

        val id = UUID.randomUUID().toString()
        val storedName = if (ext.isEmpty()) id else "$id.$ext"
        val tmp = File(docsDir, "$id.part")
        val dest = File(docsDir, storedName)

        try {
            val md = MessageDigest.getInstance("SHA-256")
            var copied = 0L
            val input = context.contentResolver.openInputStream(uri)
                ?: return ImportResult.Failed(name, "تعذّر فتح الملف المصدر")
            input.use { src ->
                FileOutputStream(tmp).use { out ->
                    val buf = ByteArray(BUFFER)
                    while (true) {
                        val n = src.read(buf)
                        if (n < 0) break
                        out.write(buf, 0, n)
                        md.update(buf, 0, n)
                        copied += n
                        coroutineContext.ensureActive()
                    }
                    out.flush()
                    out.fd.sync()
                }
            }
            val checksum = md.digest().toHex()

            // 1) مطابقة الحجم المعلن من المصدر
            if (declared >= 0 && declared != copied) {
                return ImportResult.Failed(name, "النسخ غير مكتمل (اختلاف الحجم)")
            }
            // 2) إعادة قراءة النسخة المحفوظة والتحقق من الحجم والتجزئة
            if (tmp.length() != copied || sha256(tmp) != checksum) {
                return ImportResult.Failed(name, "فشل التحقق من سلامة النسخة")
            }
            // 3) منع التكرار
            val existing = dao.byChecksum(checksum)
            if (existing != null && fileOf(existing).isFile) {
                return ImportResult.Duplicate(name)
            }
            // 4) نقل نهائي ثم التسجيل
            if (!tmp.renameTo(dest)) return ImportResult.Failed(name, "تعذّر إنهاء الحفظ")
            val doc = DocEntity(
                id = id,
                name = name,
                extension = ext,
                mimeType = mime,
                category = Category.of(ext, mime),
                size = copied,
                checksum = checksum,
                storedName = storedName,
                folder = "",
                addedAt = System.currentTimeMillis(),
                synced = false
            )
            try {
                dao.insert(doc)
            } catch (e: Exception) {
                dest.delete()
                throw e
            }
            return ImportResult.Saved(doc)
        } finally {
            if (tmp.exists()) tmp.delete()
        }
    }

    suspend fun rename(doc: DocEntity, newName: String): Boolean {
        val clean = sanitizeName(newName)
        if (clean.isBlank() || clean == doc.name) return false
        dao.update(doc.copy(name = clean))
        return true
    }

    suspend fun moveToFolder(doc: DocEntity, folder: String) {
        dao.update(doc.copy(folder = folder.trim().take(40)))
    }

    suspend fun delete(doc: DocEntity) = withContext(Dispatchers.IO) {
        val f = fileOf(doc)
        if (f.exists() && !f.delete()) throw IOException("تعذّر حذف الملف")
        dao.delete(doc.id)
    }

    /** يفحص كل الملفات: وجودها، حجمها، وتجزئتها مقابل المسجّل في قاعدة البيانات. */
    suspend fun verifyAll(onProgress: (Int, Int) -> Unit): IntegrityReport =
        withContext(Dispatchers.IO) {
            val docs = dao.all()
            val missing = mutableListOf<String>()
            val corrupted = mutableListOf<String>()
            docs.forEachIndexed { i, d ->
                coroutineContext.ensureActive()
                onProgress(i + 1, docs.size)
                val f = fileOf(d)
                when {
                    !f.isFile -> missing += d.name
                    f.length() != d.size || sha256(f) != d.checksum -> corrupted += d.name
                }
            }
            IntegrityReport(docs.size, missing, corrupted)
        }

    companion object {
        private const val BUFFER = 256 * 1024
        private const val MIN_FREE_BYTES = 8L * 1024 * 1024

        fun sanitizeName(raw: String): String =
            raw.replace(Regex("[\\\\/:*?\"<>|\\u0000-\\u001F]"), "_").trim().take(160)

        fun sha256(file: File): String {
            val md = MessageDigest.getInstance("SHA-256")
            FileInputStream(file).use { input ->
                val buf = ByteArray(BUFFER)
                while (true) {
                    val n = input.read(buf)
                    if (n < 0) break
                    md.update(buf, 0, n)
                }
            }
            return md.digest().toHex()
        }

        fun ByteArray.toHex(): String = joinToString("") { "%02x".format(it) }
    }
}
KHAZNA_EOF
mkdir -p app/src/main/java/com/khazna/docs/ui
cat > app/src/main/java/com/khazna/docs/ui/AppRoot.kt <<'KHAZNA_EOF'
package com.khazna.docs.ui

import androidx.activity.compose.BackHandler
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.fragment.app.FragmentActivity
import com.khazna.docs.MainViewModel

private enum class Screen { Main, Settings, ChangePin, CreatePin, Cloud }

@Composable
fun AppRoot(vm: MainViewModel, activity: FragmentActivity) {
    val s by vm.settings.collectAsState()
    val locked by vm.locked.collectAsState()
    var screen by rememberSaveable { mutableStateOf(Screen.Main) }

    when {
        // أول تشغيل: إنشاء الرقم السري (مع إمكانية التخطي)
        !s.pinEnabled && !s.setupSkipped -> PinFlowScreen(
            vm = vm,
            requireOld = false,
            title = "إنشاء رقم سري",
            onDone = {},
            onSkip = { vm.skipSetup() }
        )

        locked -> LockScreen(activity, vm)

        else -> {
            BackHandler(enabled = screen != Screen.Main) {
                screen = when (screen) {
                    Screen.ChangePin, Screen.CreatePin, Screen.Cloud -> Screen.Settings
                    else -> Screen.Main
                }
            }
            when (screen) {
                Screen.Main -> MainScreen(vm, onOpenSettings = { screen = Screen.Settings })
                Screen.Settings -> SettingsScreen(
                    vm = vm,
                    activity = activity,
                    onBack = { screen = Screen.Main },
                    onChangePin = { screen = Screen.ChangePin },
                    onCreatePin = { screen = Screen.CreatePin },
                    onCloud = { screen = Screen.Cloud }
                )
                Screen.ChangePin -> PinFlowScreen(
                    vm = vm,
                    requireOld = true,
                    title = "تغيير الرقم السري",
                    onDone = { screen = Screen.Settings },
                    onBack = { screen = Screen.Settings }
                )
                Screen.CreatePin -> PinFlowScreen(
                    vm = vm,
                    requireOld = false,
                    title = "تفعيل الرقم السري",
                    onDone = { screen = Screen.Settings },
                    onBack = { screen = Screen.Settings }
                )
                Screen.Cloud -> CloudScreen(vm, onBack = { screen = Screen.Settings })
            }
        }
    }
}
KHAZNA_EOF
mkdir -p app/src/main/java/com/khazna/docs/ui
cat > app/src/main/java/com/khazna/docs/ui/CloudScreen.kt <<'KHAZNA_EOF'
@file:OptIn(ExperimentalMaterial3Api::class)

package com.khazna.docs.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.Button
import androidx.compose.material3.CenterAlignedTopAppBar
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.khazna.docs.MainViewModel

@Composable
fun CloudScreen(vm: MainViewModel, onBack: () -> Unit) {
    BackHandler(onBack = onBack)
    val s by vm.settings.collectAsState()
    val busy by vm.busy.collectAsState()
    val snack = remember { SnackbarHostState() }
    LaunchedEffect(Unit) { vm.messages.collect { snack.showSnackbar(it) } }

    var url by remember { mutableStateOf(s.cloudUrl) }
    var bucket by remember { mutableStateOf(s.cloudBucket) }
    var key by remember { mutableStateOf("") }

    Scaffold(
        topBar = {
            CenterAlignedTopAppBar(
                title = { Text("الربط السحابي", fontWeight = FontWeight.Bold) },
                navigationIcon = {
                    IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "رجوع") }
                }
            )
        },
        snackbarHost = { SnackbarHost(snack) }
    ) { padding ->
        Column(
            Modifier
                .padding(padding)
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Text(
                "أدخل بيانات مشروع Supabase الخاص بك. أنشئ Bucket خاصاً (Private) في Storage وأضف سياسة " +
                    "تسمح للمفتاح المستخدم بالرفع إليه. لن يُرسل أي شيء إلا بعد تفعيل المزامنة من الإعدادات.",
                fontSize = 13.sp,
                color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.75f)
            )
            busy?.let { LinearProgressIndicator(Modifier.fillMaxWidth()) }

            OutlinedTextField(
                value = url,
                onValueChange = { url = it },
                label = { Text("عنوان المشروع (https://xxxx.supabase.co)") },
                singleLine = true,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri),
                modifier = Modifier.fillMaxWidth()
            )
            OutlinedTextField(
                value = bucket,
                onValueChange = { bucket = it },
                label = { Text("اسم الـ Bucket") },
                singleLine = true,
                modifier = Modifier.fillMaxWidth()
            )
            OutlinedTextField(
                value = key,
                onValueChange = { key = it },
                label = { Text(if (s.cloudKeySet) "المفتاح محفوظ — اتركه فارغاً للإبقاء عليه" else "مفتاح API") },
                singleLine = true,
                visualTransformation = PasswordVisualTransformation(),
                modifier = Modifier.fillMaxWidth()
            )
            Text(
                "يُخزَّن المفتاح مشفراً بمفتاح داخل Android Keystore على جهازك.",
                fontSize = 12.sp,
                color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.65f)
            )

            Spacer(Modifier.height(4.dp))
            Button(
                onClick = { if (vm.saveCloud(url, bucket, key.ifBlank { null })) key = "" },
                modifier = Modifier.fillMaxWidth()
            ) { Text("حفظ") }
            OutlinedButton(
                onClick = { vm.testCloud() },
                enabled = busy == null && s.cloudKeySet,
                modifier = Modifier.fillMaxWidth()
            ) { Text("اختبار الاتصال") }
            OutlinedButton(
                onClick = { vm.syncNow() },
                enabled = s.cloudEnabled,
                modifier = Modifier.fillMaxWidth()
            ) { Text("مزامنة الآن") }
            if (!s.cloudEnabled) {
                Text("فعّل المزامنة من شاشة الإعدادات لتتمكن من المزامنة.", fontSize = 12.sp)
            }
        }
    }
}
KHAZNA_EOF
mkdir -p KhaznaDocs
cd KhaznaDocs
mkdir -p app/src/main/java/com/khazna/docs/ui
cat > app/src/main/java/com/khazna/docs/ui/MainScreen.kt <<'KHAZNA_EOF'
@file:OptIn(ExperimentalMaterial3Api::class)

package com.khazna.docs.ui

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Clear
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CenterAlignedTopAppBar
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExtendedFloatingActionButton
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.khazna.docs.MainViewModel
import com.khazna.docs.data.DocEntity
import com.khazna.docs.util.Category
import com.khazna.docs.util.formatDate
import com.khazna.docs.util.formatSize

private enum class DocDialog { RENAME, FOLDER, DELETE }

@Composable
fun MainScreen(vm: MainViewModel, onOpenSettings: () -> Unit) {
    val ctx = LocalContext.current
    val docs by vm.docs.collectAsState()
    val query by vm.query.collectAsState()
    val category by vm.category.collectAsState()
    val folder by vm.folder.collectAsState()
    val folders by vm.folders.collectAsState()
    val progress by vm.importProgress.collectAsState()
    val snack = remember { SnackbarHostState() }

    LaunchedEffect(Unit) { vm.messages.collect { snack.showSnackbar(it) } }

    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        if (uris.isNotEmpty()) vm.importUris(uris)
    }

    var target by remember { mutableStateOf<DocEntity?>(null) }
    var dialog by remember { mutableStateOf<DocDialog?>(null) }

    Scaffold(
        topBar = {
            CenterAlignedTopAppBar(
                title = { Text("خزنة الوثائق", fontWeight = FontWeight.Bold) },
                actions = {
                    IconButton(onClick = onOpenSettings) { Icon(Icons.Default.Settings, "الإعدادات") }
                }
            )
        },
        floatingActionButton = {
            ExtendedFloatingActionButton(
                onClick = {
                    vm.suppressLock()
                    picker.launch(arrayOf("*/*"))
                },
                icon = { Icon(Icons.Default.Add, null) },
                text = { Text("إضافة ملفات") }
            )
        },
        snackbarHost = { SnackbarHost(snack) }
    ) { padding ->
        Column(Modifier.padding(padding).fillMaxSize()) {
            OutlinedTextField(
                value = query,
                onValueChange = { vm.query.value = it },
                singleLine = true,
                placeholder = { Text("ابحث بالاسم") },
                leadingIcon = { Icon(Icons.Default.Search, null) },
                trailingIcon = {
                    if (query.isNotEmpty()) {
                        IconButton(onClick = { vm.query.value = "" }) { Icon(Icons.Default.Clear, "مسح") }
                    }
                },
                shape = RoundedCornerShape(28.dp),
                modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp)
            )

            LazyRow(
                contentPadding = PaddingValues(horizontal = 16.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                item {
                    FilterChip(
                        selected = category.isEmpty(),
                        onClick = { vm.category.value = "" },
                        label = { Text("الكل") }
                    )
                }
                items(Category.filterable) { key ->
                    FilterChip(
                        selected = category == key,
                        onClick = { vm.category.value = if (category == key) "" else key },
                        label = { Text(Category.label(key), color = categoryTint(key).fg) }
                    )
                }
            }

            if (folders.isNotEmpty()) {
                LazyRow(
                    contentPadding = PaddingValues(horizontal = 16.dp, vertical = 2.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    item { Text("المجلدات:", modifier = Modifier.padding(top = 10.dp), fontSize = 13.sp) }
                    items(folders) { name ->
                        FilterChip(
                            selected = folder == name,
                            onClick = { vm.folder.value = if (folder == name) "" else name },
                            label = { Text(name) }
                        )
                    }
                }
            }

            progress?.let { p ->
                Column(Modifier.padding(horizontal = 16.dp, vertical = 8.dp)) {
                    Text("جارٍ الحفظ والتحقق من الملفات… ${p.index}/${p.total}", fontSize = 13.sp)
                    Spacer(Modifier.height(4.dp))
                    LinearProgressIndicator(Modifier.fillMaxWidth())
                }
            }

            if (docs.isEmpty()) {
                val filtering = query.isNotBlank() || category.isNotEmpty() || folder.isNotEmpty()
                Box(Modifier.fillMaxSize().padding(32.dp), contentAlignment = Alignment.Center) {
                    Text(
                        if (filtering) "لا توجد نتائج مطابقة"
                        else "لا توجد ملفات بعد.\nاضغط «إضافة ملفات» لحفظ وثائقك بأي صيغة داخل الجهاز.",
                        color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f),
                        lineHeight = 26.sp
                    )
                }
            } else {
                LazyColumn(
                    contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 96.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    items(docs, key = { it.id }) { doc ->
                        DocRow(
                            doc = doc,
                            onOpen = { openDocument(ctx, vm, doc, share = false) },
                            onShare = { openDocument(ctx, vm, doc, share = true) },
                            onRename = { target = doc; dialog = DocDialog.RENAME },
                            onMove = { target = doc; dialog = DocDialog.FOLDER },
                            onDelete = { target = doc; dialog = DocDialog.DELETE }
                        )
                    }
                }
            }
        }
    }

    val t = target
    if (t != null && dialog != null) {
        val close = { dialog = null; target = null }
        when (dialog) {
            DocDialog.RENAME -> TextInputDialog(
                title = "إعادة تسمية",
                initial = t.name,
                label = "الاسم الجديد",
                onConfirm = { vm.rename(t, it); close() },
                onDismiss = close
            )
            DocDialog.FOLDER -> TextInputDialog(
                title = "نقل إلى مجلد",
                initial = t.folder,
                label = "اسم المجلد (اتركه فارغاً للإخراج من المجلد)",
                allowEmpty = true,
                suggestions = folders,
                onConfirm = { vm.moveToFolder(t, it); close() },
                onDismiss = close
            )
            DocDialog.DELETE -> AlertDialog(
                onDismissRequest = close,
                title = { Text("حذف الملف؟") },
                text = { Text("سيتم حذف «${t.name}» نهائياً من الجهاز ولا يمكن التراجع إلا من نسخة احتياطية.") },
                confirmButton = {
                    TextButton(onClick = { vm.delete(t); close() }) {
                        Text("حذف", color = MaterialTheme.colorScheme.error)
                    }
                },
                dismissButton = { TextButton(onClick = close) { Text("إلغاء") } }
            )
            null -> {}
        }
    }
}

@Composable
private fun DocRow(
    doc: DocEntity,
    onOpen: () -> Unit,
    onShare: () -> Unit,
    onRename: () -> Unit,
    onMove: () -> Unit,
    onDelete: () -> Unit
) {
    var menu by remember { mutableStateOf(false) }
    val tint = categoryTint(doc.category)
    Row(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.35f))
            .clickable(onClick = onOpen)
            .padding(horizontal = 12.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(
            Modifier
                .size(46.dp)
                .clip(RoundedCornerShape(12.dp))
                .background(tint.bg),
            contentAlignment = Alignment.Center
        ) {
            Text(
                (doc.extension.ifEmpty { "FILE" }).uppercase().take(4),
                fontSize = 12.sp,
                fontWeight = FontWeight.Bold,
                color = tint.fg
            )
        }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(doc.name, maxLines = 1, overflow = TextOverflow.Ellipsis, fontWeight = FontWeight.Medium)
            val folderPart = if (doc.folder.isNotEmpty()) " • ${doc.folder}" else ""
            Text(
                "${formatSize(doc.size)} • ${formatDate(doc.addedAt)}$folderPart",
                fontSize = 12.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.65f)
            )
        }
        Box {
            IconButton(onClick = { menu = true }) { Icon(Icons.Default.MoreVert, "المزيد") }
            DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                DropdownMenuItem(text = { Text("فتح") }, onClick = { menu = false; onOpen() })
                DropdownMenuItem(text = { Text("مشاركة") }, onClick = { menu = false; onShare() })
                DropdownMenuItem(text = { Text("إعادة تسمية") }, onClick = { menu = false; onRename() })
                DropdownMenuItem(text = { Text("نقل إلى مجلد") }, onClick = { menu = false; onMove() })
                DropdownMenuItem(
                    text = { Text("حذف", color = MaterialTheme.colorScheme.error) },
                    onClick = { menu = false; onDelete() }
                )
            }
        }
    }
}

@Composable
fun TextInputDialog(
    title: String,
    initial: String,
    label: String,
    allowEmpty: Boolean = false,
    suggestions: List<String> = emptyList(),
    onConfirm: (String) -> Unit,
    onDismiss: () -> Unit
) {
    var text by remember { mutableStateOf(initial) }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = {
            Column {
                OutlinedTextField(
                    value = text,
                    onValueChange = { text = it },
                    label = { Text(label) },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                if (suggestions.isNotEmpty()) {
                    Spacer(Modifier.height(8.dp))
                    LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        items(suggestions) { s ->
                            FilterChip(selected = text == s, onClick = { text = s }, label = { Text(s) })
                        }
                    }
                }
            }
        },
        confirmButton = {
            TextButton(onClick = { onConfirm(text) }, enabled = allowEmpty || text.isNotBlank()) { Text("حفظ") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("إلغاء") } }
    )
}

private fun openDocument(ctx: Context, vm: MainViewModel, doc: DocEntity, share: Boolean) {
    if (!vm.repo.fileOf(doc).isFile) {
        vm.say("الملف غير موجود. استخدم «فحص سلامة الملفات» أو استعد من نسخة احتياطية")
        return
    }
    val uri = vm.repo.uriFor(doc)
    val mime = doc.mimeType.ifBlank { "*/*" }.let { if (it == "application/octet-stream") "*/*" else it }
    vm.suppressLock()
    try {
        if (share) {
            val send = Intent(Intent.ACTION_SEND).apply {
                type = mime
                putExtra(Intent.EXTRA_STREAM, uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            ctx.startActivity(Intent.createChooser(send, "مشاركة «${doc.name}»"))
        } else {
            val view = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, mime)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            ctx.startActivity(view)
        }
    } catch (e: ActivityNotFoundException) {
        vm.say("لا يوجد تطبيق على الجهاز يدعم فتح هذا النوع من الملفات")
    }
}
KHAZNA_EOF
mkdir -p app/src/main/java/com/khazna/docs/ui
cat > app/src/main/java/com/khazna/docs/ui/PinScreens.kt <<'KHAZNA_EOF'
package com.khazna.docs.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.fragment.app.FragmentActivity
import com.khazna.docs.MainViewModel
import com.khazna.docs.security.Biometrics
import com.khazna.docs.security.PinResult
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

const val PIN_MIN = 4
const val PIN_MAX = 8

@Composable
private fun PinDots(filled: Int, total: Int) {
    Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
        repeat(total) { i ->
            Box(
                Modifier
                    .size(16.dp)
                    .clip(CircleShape)
                    .background(
                        if (i < filled) MaterialTheme.colorScheme.primary
                        else MaterialTheme.colorScheme.surfaceVariant
                    )
            )
        }
    }
}

@Composable
private fun KeyButton(label: String, enabled: Boolean, onClick: () -> Unit) {
    Box(
        modifier = Modifier
            .size(76.dp)
            .clip(CircleShape)
            .background(MaterialTheme.colorScheme.surfaceVariant.copy(alpha = if (enabled) 0.55f else 0.2f))
            .clickable(enabled = enabled, onClick = onClick),
        contentAlignment = Alignment.Center
    ) {
        Text(label, fontSize = 28.sp, fontWeight = FontWeight.Medium)
    }
}

/** لوحة أرقام بترتيب 1-2-3 ثابت (LTR) بغض النظر عن اتجاه الواجهة. */
@Composable
private fun Keypad(
    enabled: Boolean,
    onDigit: (Char) -> Unit,
    onBackspace: () -> Unit,
    bottomStart: @Composable () -> Unit
) {
    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
        Column(verticalArrangement = Arrangement.spacedBy(14.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            listOf("123", "456", "789").forEach { row ->
                Row(horizontalArrangement = Arrangement.spacedBy(22.dp)) {
                    row.forEach { c -> KeyButton(c.toString(), enabled) { onDigit(c) } }
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(22.dp), verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.size(76.dp), contentAlignment = Alignment.Center) { bottomStart() }
                KeyButton("0", enabled) { onDigit('0') }
                KeyButton("⌫", enabled) { onBackspace() }
            }
        }
    }
}

/** شاشة القفل عند فتح التطبيق: رقم سري + بصمة. */
@Composable
fun LockScreen(activity: FragmentActivity, vm: MainViewModel) {
    val s by vm.settings.collectAsState()
    var pin by remember { mutableStateOf("") }
    var error by remember { mutableStateOf("") }
    var wait by remember { mutableIntStateOf(0) }
    val scope = rememberCoroutineScope()
    val bioReady = remember { Biometrics.canUse(activity) && s.biometricEnabled }

    fun promptBio() {
        Biometrics.prompt(
            activity, "فتح خزنة الوثائق", "ضع إصبعك على المستشعر",
            onSuccess = { vm.unlock() }
        )
    }

    LaunchedEffect(Unit) { if (bioReady) promptBio() }
    LaunchedEffect(wait) {
        if (wait > 0) {
            delay(1000)
            wait -= 1
            if (wait == 0) error = ""
        }
    }

    fun submit(p: String) {
        scope.launch {
            when (val r = vm.verifyPin(p)) {
                PinResult.Ok -> vm.unlock()
                is PinResult.Wrong -> {
                    error = "الرقم السري غير صحيح. المحاولات المتبقية: ${r.attemptsLeft}"
                    pin = ""
                }
                is PinResult.Locked -> {
                    wait = r.seconds
                    error = "محاولات كثيرة خاطئة"
                    pin = ""
                }
            }
        }
    }

    Column(
        Modifier
            .fillMaxSize()
            .background(MaterialTheme.colorScheme.background)
            .systemBarsPadding()
            .padding(24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center
    ) {
        Icon(Icons.Default.Lock, null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(44.dp))
        Spacer(Modifier.height(12.dp))
        Text("خزنة الوثائق", fontSize = 24.sp, fontWeight = FontWeight.Bold)
        Spacer(Modifier.height(4.dp))
        Text("أدخل الرقم السري", color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.7f))
        Spacer(Modifier.height(24.dp))
        PinDots(pin.length, s.pinLength)
        Spacer(Modifier.height(12.dp))
        Text(
            text = if (wait > 0) "حاول بعد $wait ثانية" else error,
            color = MaterialTheme.colorScheme.error,
            textAlign = TextAlign.Center,
            modifier = Modifier.height(40.dp)
        )
        Spacer(Modifier.height(8.dp))
        Keypad(
            enabled = wait == 0,
            onDigit = { d ->
                if (pin.length < s.pinLength) {
                    pin += d
                    error = ""
                    if (pin.length == s.pinLength) submit(pin)
                }
            },
            onBackspace = { pin = pin.dropLast(1) },
            bottomStart = {
                if (bioReady) TextButton(onClick = { promptBio() }) { Text("البصمة") }
            }
        )
    }
}

private enum class Step { OLD, NEW, CONFIRM }

/**
 * تدفق إنشاء/تغيير الرقم السري.
 * requireOld = true  : تغيير الرقم (يتحقق من القديم محلياً أولاً).
 * requireOld = false : إنشاء رقم جديد (أول تشغيل أو تفعيل من الإعدادات).
 */
@Composable
fun PinFlowScreen(
    vm: MainViewModel,
    requireOld: Boolean,
    title: String,
    onDone: () -> Unit,
    onBack: (() -> Unit)? = null,
    onSkip: (() -> Unit)? = null
) {
    var step by remember { mutableStateOf(if (requireOld) Step.OLD else Step.NEW) }
    var pin by remember { mutableStateOf("") }
    var oldPin by remember { mutableStateOf("") }
    var newPin by remember { mutableStateOf("") }
    var error by remember { mutableStateOf("") }
    var wait by remember { mutableIntStateOf(0) }
    val scope = rememberCoroutineScope()
    val s by vm.settings.collectAsState()

    if (onBack != null) BackHandler { onBack() }

    LaunchedEffect(wait) {
        if (wait > 0) {
            delay(1000)
            wait -= 1
            if (wait == 0) error = ""
        }
    }

    val subtitle = when (step) {
        Step.OLD -> "أدخل الرقم السري الحالي"
        Step.NEW -> "اختر رقماً سرياً جديداً (من $PIN_MIN إلى $PIN_MAX أرقام)"
        Step.CONFIRM -> "أعد إدخال الرقم السري للتأكيد"
    }
    val maxLen = if (step == Step.OLD) maxOf(s.pinLength, PIN_MIN) else PIN_MAX

    fun next() {
        scope.launch {
            when (step) {
                Step.OLD -> when (val r = vm.verifyPin(pin)) {
                    PinResult.Ok -> {
                        oldPin = pin; pin = ""; error = ""; step = Step.NEW
                    }
                    is PinResult.Wrong -> {
                        error = "الرقم السري الحالي غير صحيح (المتبقي ${r.attemptsLeft})"; pin = ""
                    }
                    is PinResult.Locked -> {
                        wait = r.seconds; error = "محاولات كثيرة خاطئة"; pin = ""
                    }
                }
                Step.NEW -> {
                    when {
                        pin.length < PIN_MIN -> error = "الرقم قصير: $PIN_MIN أرقام على الأقل"
                        pin.all { it == pin[0] } -> error = "اختر رقماً أقوى (لا تكرر نفس الرقم)"
                        requireOld && pin == oldPin -> error = "الرقم الجديد يجب أن يختلف عن القديم"
                        else -> {
                            newPin = pin; pin = ""; error = ""; step = Step.CONFIRM
                        }
                    }
                }
                Step.CONFIRM -> {
                    if (pin == newPin) {
                        vm.setPin(newPin)
                        vm.say(if (requireOld) "تم تغيير الرقم السري" else "تم تفعيل الرقم السري")
                        onDone()
                    } else {
                        error = "الرقمان غير متطابقين، حاول من جديد"
                        pin = ""; newPin = ""; step = Step.NEW
                    }
                }
            }
        }
    }

    Column(
        Modifier
            .fillMaxSize()
            .background(MaterialTheme.colorScheme.background)
            .systemBarsPadding()
            .padding(24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center
    ) {
        Icon(Icons.Default.Lock, null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(40.dp))
        Spacer(Modifier.height(10.dp))
        Text(title, fontSize = 22.sp, fontWeight = FontWeight.Bold)
        Spacer(Modifier.height(4.dp))
        Text(
            subtitle,
            textAlign = TextAlign.Center,
            color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.7f)
        )
        Spacer(Modifier.height(22.dp))
        PinDots(pin.length, maxLen)
        Spacer(Modifier.height(10.dp))
        Text(
            text = if (wait > 0) "حاول بعد $wait ثانية" else error,
            color = MaterialTheme.colorScheme.error,
            textAlign = TextAlign.Center,
            modifier = Modifier.height(40.dp)
        )
        Keypad(
            enabled = wait == 0,
            onDigit = { d -> if (pin.length < maxLen) { pin += d; error = "" } },
            onBackspace = { pin = pin.dropLast(1) },
            bottomStart = {}
        )
        Spacer(Modifier.height(18.dp))
        Button(
            onClick = { next() },
            enabled = wait == 0 && pin.length >= PIN_MIN,
            modifier = Modifier.fillMaxWidth()
        ) { Text(if (step == Step.CONFIRM) "تأكيد" else "التالي") }
        if (onSkip != null) TextButton(onClick = onSkip) { Text("تخطي الآن (يمكن التفعيل لاحقاً من الإعدادات)") }
        if (onBack != null) TextButton(onClick = onBack) { Text("إلغاء") }
    }
}
KHAZNA_EOF
mkdir -p app/src/main/java/com/khazna/docs/ui
cat > app/src/main/java/com/khazna/docs/ui/SettingsScreen.kt <<'KHAZNA_EOF'
@file:OptIn(ExperimentalMaterial3Api::class)

package com.khazna.docs.ui

import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CenterAlignedTopAppBar
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.foundation.text.KeyboardOptions
import androidx.fragment.app.FragmentActivity
import com.khazna.docs.BuildConfig
import com.khazna.docs.MainViewModel
import com.khazna.docs.security.Biometrics
import com.khazna.docs.security.PinResult
import com.khazna.docs.util.backupStamp
import com.khazna.docs.util.formatDate
import com.khazna.docs.util.formatSize
import kotlinx.coroutines.launch

@Composable
private fun Section(
    title: String,
    icon: ImageVector,
    tint: Tint,
    content: @Composable () -> Unit
) {
    Card(
        colors = CardDefaults.cardColors(
            containerColor = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.35f)
        ),
        modifier = Modifier.fillMaxWidth()
    ) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(
                    Modifier.size(36.dp).clip(CircleShape).background(tint.bg),
                    contentAlignment = Alignment.Center
                ) { Icon(icon, null, tint = tint.fg, modifier = Modifier.size(20.dp)) }
                Spacer(Modifier.width(10.dp))
                Text(title, fontWeight = FontWeight.Bold, color = tint.fg)
            }
            content()
        }
    }
}

@Composable
private fun SwitchRow(
    title: String,
    subtitle: String? = null,
    checked: Boolean,
    enabled: Boolean = true,
    onChange: (Boolean) -> Unit
) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(title)
            if (subtitle != null) {
                Text(subtitle, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.65f))
            }
        }
        Switch(checked = checked, onCheckedChange = onChange, enabled = enabled)
    }
}

@Composable
private fun ActionButton(text: String, enabled: Boolean = true, onClick: () -> Unit) {
    OutlinedButton(onClick = onClick, enabled = enabled, modifier = Modifier.fillMaxWidth()) { Text(text) }
}

@Composable
fun SettingsScreen(
    vm: MainViewModel,
    activity: FragmentActivity,
    onBack: () -> Unit,
    onChangePin: () -> Unit,
    onCreatePin: () -> Unit,
    onCloud: () -> Unit
) {
    BackHandler(onBack = onBack)
    val s by vm.settings.collectAsState()
    val count by vm.docCount.collectAsState()
    val total by vm.totalSize.collectAsState()
    val busy by vm.busy.collectAsState()
    val integrity by vm.integrity.collectAsState()
    val unsynced by vm.unsyncedCount.collectAsState()
    val snack = remember { SnackbarHostState() }
    val scope = rememberCoroutineScope()

    LaunchedEffect(Unit) { vm.messages.collect { snack.showSnackbar(it) } }

    val bioAvailable = remember { Biometrics.canUse(activity) }
    var confirmDisablePin by remember { mutableStateOf(false) }
    var confirmRestore by remember { mutableStateOf<android.net.Uri?>(null) }
    var confirmCloud by remember { mutableStateOf(false) }

    val createBackup = rememberLauncherForActivityResult(
        ActivityResultContracts.CreateDocument("application/zip")
    ) { uri -> if (uri != null) vm.createBackup(uri) }
    val pickBackup = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenDocument()
    ) { uri -> if (uri != null) confirmRestore = uri }

    Scaffold(
        topBar = {
            CenterAlignedTopAppBar(
                title = { Text("الإعدادات", fontWeight = FontWeight.Bold) },
                navigationIcon = {
                    IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "رجوع") }
                }
            )
        },
        snackbarHost = { SnackbarHost(snack) }
    ) { padding ->
        Column(
            Modifier
                .padding(padding)
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            busy?.let {
                Column {
                    Text(it, fontSize = 13.sp)
                    Spacer(Modifier.height(4.dp))
                    LinearProgressIndicator(Modifier.fillMaxWidth())
                }
            }

            // ---------------- الأمان ----------------
            Section("الأمان", Icons.Default.Lock, sectionTint(0)) {
                SwitchRow(
                    title = "قفل التطبيق بالرقم السري",
                    subtitle = if (s.pinEnabled) "مفعّل" else "غير مفعّل",
                    checked = s.pinEnabled,
                    onChange = { on -> if (on) onCreatePin() else confirmDisablePin = true }
                )
                SwitchRow(
                    title = "فتح بالبصمة",
                    subtitle = when {
                        !s.pinEnabled -> "فعّل الرقم السري أولاً (يبقى بديلاً دائماً للبصمة)"
                        !bioAvailable -> "لا توجد بصمة مسجّلة أو غير مدعومة في هذا الجهاز"
                        else -> "تُستخدم مع الرقم السري كبديل"
                    },
                    checked = s.biometricEnabled,
                    enabled = s.pinEnabled && bioAvailable,
                    onChange = { on ->
                        if (!on) {
                            vm.setBiometric(false)
                        } else {
                            Biometrics.prompt(
                                activity, "تفعيل البصمة", "أكّد بصمتك لتفعيل الفتح بها",
                                onSuccess = { vm.setBiometric(true) },
                                onFailure = { vm.say("لم يتم تفعيل البصمة") }
                            )
                        }
                    }
                )
                ActionButton("تغيير الرقم السري", enabled = s.pinEnabled, onClick = onChangePin)
                SwitchRow(
                    title = "منع لقطات الشاشة",
                    subtitle = "يخفي محتوى التطبيق في قائمة التطبيقات الأخيرة",
                    checked = s.blockScreenshots,
                    onChange = vm::setBlockScreenshots
                )
                if (s.pinEnabled) {
                    Text("القفل التلقائي بعد مغادرة التطبيق", fontSize = 13.sp)
                    LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp), contentPadding = PaddingValues(0.dp)) {
                        items(listOf(0 to "فوراً", 15 to "15 ثانية", 60 to "دقيقة", 300 to "5 دقائق")) { (sec, label) ->
                            FilterChip(
                                selected = s.autoLockSeconds == sec,
                                onClick = { vm.setAutoLock(sec) },
                                label = { Text(label) }
                            )
                        }
                    }
                }
            }

            // ---------------- التخزين والنسخ الاحتياطي ----------------
            Section("الخزن المحلي والنسخ الاحتياطي", Icons.Default.CheckCircle, sectionTint(1)) {
                Text("الملفات المحفوظة: $count  •  الحجم: ${formatSize(total)}")
                Text(
                    "تُحفظ الملفات داخل الذاكرة الداخلية للتطبيق ولا تتأثر بمسح الكاش.",
                    fontSize = 12.sp,
                    color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.65f)
                )
                HorizontalDivider()
                ActionButton("فحص سلامة الملفات", enabled = busy == null) { vm.verifyIntegrity() }
                ActionButton("إنشاء نسخة احتياطية (.zip)", enabled = busy == null) {
                    vm.suppressLock()
                    createBackup.launch("khazna-backup-${backupStamp()}.zip")
                }
                ActionButton("استعادة من نسخة احتياطية", enabled = busy == null) {
                    vm.suppressLock()
                    pickBackup.launch(arrayOf("*/*"))
                }
                Text(
                    if (s.lastBackupAt > 0) "آخر نسخة احتياطية: ${formatDate(s.lastBackupAt)}"
                    else "لم تُنشأ نسخة احتياطية بعد",
                    fontSize = 12.sp,
                    color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.65f)
                )
            }

            // ---------------- الربط السحابي ----------------
            Section("الربط السحابي الخارجي (اختياري)", Icons.Default.Refresh, sectionTint(2)) {
                Text(
                    "يرفع نسخة من ملفاتك إلى خادمك الخاص (Supabase Storage) عند توفر الإنترنت فقط. " +
                        "يبقى الخزن المحلي هو الأساس ويعمل دائماً بدون إنترنت.",
                    fontSize = 12.sp,
                    color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.75f)
                )
                val configured = s.cloudUrl.isNotEmpty() && s.cloudBucket.isNotEmpty() && s.cloudKeySet
                SwitchRow(
                    title = "تفعيل المزامنة",
                    subtitle = if (!configured) "أكمل إعدادات الخادم أولاً" else "بانتظار الرفع: $unsynced ملف",
                    checked = s.cloudEnabled,
                    onChange = { on ->
                        if (!on) vm.setCloudEnabled(false)
                        else if (!configured) onCloud()
                        else confirmCloud = true
                    }
                )
                if (s.lastSyncAt > 0) Text("آخر مزامنة: ${formatDate(s.lastSyncAt)}", fontSize = 12.sp)
                if (s.cloudError.isNotEmpty()) {
                    Text("آخر خطأ: ${s.cloudError}", fontSize = 12.sp, color = MaterialTheme.colorScheme.error)
                }
                ActionButton("إعدادات الخادم السحابي", onClick = onCloud)
            }

            Section("حول التطبيق", Icons.Default.Info, sectionTint(3)) {
                Text("خزنة الوثائق — الإصدار ${BuildConfig.VERSION_NAME}")
                Text(
                    "ملفاتك تُحفظ على جهازك فقط ولا تُرسل لأي خادم إلا إذا فعّلت الربط السحابي بنفسك.",
                    fontSize = 12.sp,
                    color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.75f)
                )
            }
        }
    }

    // ---- حوارات ----
    if (confirmDisablePin) {
        PinConfirmDialog(
            title = "إيقاف القفل",
            message = "أدخل الرقم السري الحالي لإيقاف القفل. سيُعطَّل الفتح بالبصمة أيضاً.",
            verify = { vm.verifyPin(it) },
            onSuccess = {
                confirmDisablePin = false
                vm.disablePin()
                vm.say("تم إيقاف القفل")
            },
            onDismiss = { confirmDisablePin = false }
        )
    }

    confirmRestore?.let { uri ->
        AlertDialog(
            onDismissRequest = { confirmRestore = null },
            title = { Text("استعادة نسخة احتياطية") },
            text = {
                Text("ستُضاف ملفات النسخة إلى ملفاتك الحالية بعد التحقق من سلامة كل ملف. لن يُحذف أو يُستبدل أي ملف موجود.")
            },
            confirmButton = {
                TextButton(onClick = { confirmRestore = null; vm.restoreBackup(uri) }) { Text("استعادة") }
            },
            dismissButton = { TextButton(onClick = { confirmRestore = null }) { Text("إلغاء") } }
        )
    }

    if (confirmCloud) {
        AlertDialog(
            onDismissRequest = { confirmCloud = false },
            title = { Text("تفعيل الربط السحابي") },
            text = {
                Text("عند التفعيل سيتم رفع ملفاتك (الحالية والجديدة) إلى الخادم الذي أدخلته أنت: ${s.cloudUrl}. هل توافق؟")
            },
            confirmButton = {
                TextButton(onClick = { confirmCloud = false; vm.setCloudEnabled(true) }) { Text("موافق، فعّل") }
            },
            dismissButton = { TextButton(onClick = { confirmCloud = false }) { Text("إلغاء") } }
        )
    }

    integrity?.let { r ->
        AlertDialog(
            onDismissRequest = vm::dismissIntegrity,
            title = { Text(if (r.ok) "الملفات سليمة" else "تم العثور على مشاكل") },
            text = {
                Column(Modifier.verticalScroll(rememberScrollState())) {
                    Text("تم فحص ${r.checked} ملف.")
                    if (r.missing.isNotEmpty()) {
                        Spacer(Modifier.height(8.dp))
                        Text("مفقودة (${r.missing.size}):", fontWeight = FontWeight.Bold)
                        r.missing.take(15).forEach { Text("• $it", fontSize = 13.sp) }
                    }
                    if (r.corrupted.isNotEmpty()) {
                        Spacer(Modifier.height(8.dp))
                        Text("تالفة (${r.corrupted.size}):", fontWeight = FontWeight.Bold)
                        r.corrupted.take(15).forEach { Text("• $it", fontSize = 13.sp) }
                    }
                    if (!r.ok) {
                        Spacer(Modifier.height(8.dp))
                        Text("يمكنك استعادة هذه الملفات من نسخة احتياطية سابقة.", fontSize = 13.sp)
                    }
                }
            },
            confirmButton = { TextButton(onClick = vm::dismissIntegrity) { Text("حسناً") } }
        )
    }
}

/** حوار إدخال الرقم السري (للتأكيد قبل إيقاف القفل). */
@Composable
private fun PinConfirmDialog(
    title: String,
    message: String,
    verify: suspend (String) -> PinResult,
    onSuccess: () -> Unit,
    onDismiss: () -> Unit
) {
    var pin by remember { mutableStateOf("") }
    var error by remember { mutableStateOf("") }
    val scope = rememberCoroutineScope()
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = {
            Column {
                Text(message, fontSize = 13.sp)
                Spacer(Modifier.height(8.dp))
                OutlinedTextField(
                    value = pin,
                    onValueChange = { v -> if (v.length <= PIN_MAX && v.all { it.isDigit() }) pin = v },
                    label = { Text("الرقم السري") },
                    singleLine = true,
                    visualTransformation = PasswordVisualTransformation(),
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.NumberPassword),
                    isError = error.isNotEmpty(),
                    supportingText = { if (error.isNotEmpty()) Text(error) }
                )
            }
        },
        confirmButton = {
            TextButton(
                enabled = pin.length >= PIN_MIN,
                onClick = {
                    scope.launch {
                        when (val r = verify(pin)) {
                            PinResult.Ok -> onSuccess()
                            is PinResult.Wrong -> { error = "غير صحيح (المتبقي ${r.attemptsLeft})"; pin = "" }
                            is PinResult.Locked -> { error = "حاول بعد ${r.seconds} ثانية"; pin = "" }
                        }
                    }
                }
            ) { Text("تأكيد") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("إلغاء") } }
    )
}
KHAZNA_EOF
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
