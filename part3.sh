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
