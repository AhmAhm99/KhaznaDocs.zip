name: Build Android

on:
  workflow_dispatch:

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Create project files
        run: |
          bash part1.sh
          bash part2.sh
          bash part3.sh
          bash part4.sh

      - name: Apply camera update
        run: |
          mkdir -p KhaznaDocs
          cd KhaznaDocs
          mkdir -p app/src/main/res/xml
          cat > app/src/main/res/xml/file_paths.xml <<'KHAZNA_EOF'
          <?xml version="1.0" encoding="utf-8"?>
          <paths>
              <files-path name="documents" path="documents/" />
              <cache-path name="camera" path="camera/" />
          </paths>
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
          import java.text.SimpleDateFormat
          import java.util.Date
          import java.util.Locale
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

              /** حذف ملفات النسخ غير المكتملة التي خلّفها إغلاق مفاجئ، ولقطات الكاميرا المؤقتة. */
              fun cleanTemp() {
                  docsDir.listFiles { f -> f.name.endsWith(".part") }?.forEach { it.delete() }
                  File(context.cacheDir, "camera").listFiles()?.forEach { it.delete() }
              }

              /** ملف مؤقت تكتب فيه الكاميرا، ثم يُنسخ إلى الخزنة ويُحذف. */
              fun newCameraFile(video: Boolean): File {
                  val dir = File(context.cacheDir, "camera").apply { mkdirs() }
                  val stamp = SimpleDateFormat("yyyyMMdd_HHmmss", Locale.ENGLISH).format(Date())
                  return File(dir, if (video) "VID_$stamp.mp4" else "IMG_$stamp.jpg")
              }

              fun uriForCache(file: File): Uri =
                  FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", file)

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
          import java.io.File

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
              /** يُستدعى بعد عودة الكاميرا: ينسخ اللقطة إلى الخزنة بنفس فحوص السلامة ثم يحذف المؤقت. */
              fun finishCamera(file: File, ok: Boolean) {
                  if (!ok || !file.isFile || file.length() == 0L) {
                      file.delete()
                      if (ok) say("لم يتم التقاط شيء")
                      return
                  }
                  importUris(listOf(repo.uriForCache(file)), cleanup = file)
              }

              fun importUris(uris: List<Uri>, cleanup: File? = null) {
                  if (uris.isEmpty()) return
                  if (_importProgress.value != null) {
                      cleanup?.delete()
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
                          cleanup?.delete()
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
          import androidx.compose.runtime.saveable.rememberSaveable
          import androidx.compose.runtime.setValue
          import androidx.compose.ui.Alignment
          import androidx.compose.ui.Modifier
          import androidx.compose.ui.draw.clip
          import androidx.compose.ui.platform.LocalContext
          import androidx.compose.ui.text.font.FontWeight
          import androidx.compose.ui.text.style.TextOverflow
          import androidx.compose.ui.unit.dp
          import androidx.compose.ui.unit.sp
          import java.io.File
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

              var addMenu by remember { mutableStateOf(false) }
              var pendingCam by rememberSaveable { mutableStateOf<String?>(null) }
              val takePhoto = rememberLauncherForActivityResult(ActivityResultContracts.TakePicture()) { ok ->
                  val p = pendingCam
                  pendingCam = null
                  if (p != null) vm.finishCamera(File(p), ok)
              }
              val takeVideo = rememberLauncherForActivityResult(ActivityResultContracts.CaptureVideo()) { ok ->
                  val p = pendingCam
                  pendingCam = null
                  if (p != null) vm.finishCamera(File(p), ok)
              }
              fun startCamera(video: Boolean) {
                  val f = vm.repo.newCameraFile(video)
                  pendingCam = f.absolutePath
                  vm.suppressLock()
                  try {
                      if (video) takeVideo.launch(vm.repo.uriForCache(f)) else takePhoto.launch(vm.repo.uriForCache(f))
                  } catch (e: ActivityNotFoundException) {
                      pendingCam = null
                      f.delete()
                      vm.say("لا يوجد تطبيق كاميرا على الجهاز")
                  }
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
                      Box {
                          ExtendedFloatingActionButton(
                              onClick = { addMenu = true },
                              icon = { Icon(Icons.Default.Add, null) },
                              text = { Text("إضافة") }
                          )
                          DropdownMenu(expanded = addMenu, onDismissRequest = { addMenu = false }) {
                              DropdownMenuItem(text = { Text("اختيار ملفات من الجهاز") }, onClick = {
                                  addMenu = false
                                  vm.suppressLock()
                                  picker.launch(arrayOf("*/*"))
                              })
                              DropdownMenuItem(text = { Text("التقاط صورة") }, onClick = {
                                  addMenu = false
                                  startCamera(video = false)
                              })
                              DropdownMenuItem(text = { Text("تسجيل فيديو") }, onClick = {
                                  addMenu = false
                                  startCamera(video = true)
                              })
                          }
                      }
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
                                  else "لا توجد ملفات بعد.\nاضغط «إضافة» لحفظ وثائقك بأي صيغة داخل الجهاز.",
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

      - uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: 17

      - name: Install Android SDK 36
        run: |
          yes | "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" --licenses > /dev/null || true
          "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" "platforms;android-36" "build-tools;36.0.0"

      - uses: gradle/actions/setup-gradle@v4
        with:
          gradle-version: "8.13"

      - name: Build debug APK and release AAB
        working-directory: KhaznaDocs
        run: gradle assembleDebug bundleRelease --no-daemon

      - uses: actions/upload-artifact@v4
        with:
          name: khazna-debug-apk
          path: KhaznaDocs/app/build/outputs/apk/debug/*.apk

      - uses: actions/upload-artifact@v4
        with:
          name: khazna-release-aab-unsigned
          path: KhaznaDocs/app/build/outputs/bundle/release/*.aab
