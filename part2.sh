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
