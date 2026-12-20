# -*- coding: utf-8 -*-
import re,glob,os,sys
AR=re.compile(r'[\u0600-\u06FF]')
SKIP={('BackupManager.kt','ملف'),('FileRepository.kt','ملف')}
def split_template(body):
    # returns (key_with_{i}, [exprs]) ; body is Kotlin source between quotes
    out=[];exprs=[];i=0
    while i<len(body):
        c=body[i]
        if c=='\\':
            out.append(body[i:i+2]);i+=2;continue
        if c=='$':
            if i+1<len(body) and body[i+1]=='{':
                d=1;j=i+2
                while j<len(body) and d:
                    if body[j]=='{':d+=1
                    elif body[j]=='}':d-=1
                    j+=1
                exprs.append(body[i+2:j-1]);out.append('{%d}'%(len(exprs)-1));i=j;continue
            m=re.match(r'\$([A-Za-z_][A-Za-z0-9_]*)',body[i:])
            if m:
                exprs.append(m.group(1));out.append('{%d}'%(len(exprs)-1));i+=m.end();continue
        out.append(c);i+=1
    return ''.join(out),exprs
LIT=re.compile(r'"((?:[^"\\]|\\.)*)"')
def process(root):
    keys=[]
    for f in sorted(glob.glob(root+'/**/*.kt',recursive=True)):
        name=os.path.basename(f)
        lines=open(f,encoding='utf8').read().split('\n')
        changed=False
        for n,l in enumerate(lines):
            def rep(m):
                body=m.group(1)
                if not AR.search(body) or (name,body) in SKIP: return m.group(0)
                key,ex=split_template(body)
                keys.append(key)
                if ex:
                    return 'trf("%s", %s)'%(key,', '.join(ex))
                return 'tr("%s")'%key
            nl=LIT.sub(rep,l)
            if nl!=l: lines[n]=nl;changed=True
        if changed:
            txt='\n'.join(lines)
            if 'import com.khazna.docs.util.tr' not in txt and not f.endswith('util/Lang.kt'):
                txt=re.sub(r'^(package [^\n]+\n)',r'\1\nimport com.khazna.docs.util.tr\nimport com.khazna.docs.util.trf\n',txt,count=1,flags=re.M)
            open(f,'w',encoding='utf8').write(txt)
    return keys

EN = {
' (تعذّر تضمين {0} ملف مفقود)': ' ({0} missing file(s) could not be included)',
'15 ثانية': '15 seconds',
'5 دقائق': '5 minutes',
'manifest كبير جداً': 'manifest is too large',
'{0} فشل أو تالف': '{0} failed or corrupted',
'{0} موجود مسبقاً': '{0} already exist',
'آخر خطأ: {0}': 'Last error: {0}',
'آخر مزامنة: {0}': 'Last sync: {0}',
'آخر نسخة احتياطية: {0}': 'Last backup: {0}',
'أخرى': 'Other',
'أدخل الرقم السري': 'Enter your PIN',
'أدخل الرقم السري الحالي': 'Enter your current PIN',
'أدخل الرقم السري الحالي لإيقاف القفل. سيُعطَّل الفتح بالبصمة أيضاً.': 'Enter your current PIN to turn off the lock. Fingerprint unlock will be disabled too.',
'أدخل بيانات مشروع Supabase الخاص بك. أنشئ Bucket خاصاً (Private) في Storage وأضف سياسة ': 'Enter your own Supabase project details. Create a private bucket in Storage and add a policy ',
'أدخل مفتاح الخادم': 'Enter the server key',
'أرشيف': 'Archives',
'أعد إدخال الرقم السري للتأكيد': 'Re-enter your PIN to confirm',
'أكمل إعدادات الخادم أولاً': 'Complete the server settings first',
'أكّد بصمتك لتفعيل الفتح بها': 'Confirm your fingerprint to enable unlocking with it',
'إضافة': 'Add',
'إعادة تسمية': 'Rename',
'إعدادات الخادم السحابي': 'Cloud server settings',
'إعدادات الخادم غير مكتملة': 'Server settings are incomplete',
'إلغاء': 'Cancel',
'إنشاء رقم سري': 'Create a PIN',
'إنشاء نسخة احتياطية (.zip)': 'Create a backup (.zip)',
'إيقاف القفل': 'Turn off lock',
'ابحث بالاسم': 'Search by name',
'اختبار الاتصال': 'Test connection',
'اختر رقماً أقوى (لا تكرر نفس الرقم)': 'Choose a stronger PIN (do not repeat the same digit)',
'اختر رقماً سرياً جديداً (من {0} إلى {1} أرقام)': 'Choose a new PIN ({0} to {1} digits)',
'اختيار ملفات من الجهاز': 'Choose files from device',
'استخدام الرقم السري': 'Use PIN',
'استعادة': 'Restore',
'استعادة من نسخة احتياطية': 'Restore from a backup',
'استعادة نسخة احتياطية': 'Restore a backup',
'اسم الـ Bucket': 'Bucket name',
'اسم الـ bucket يقبل الحروف الإنجليزية والأرقام و - و _ فقط': 'Bucket name accepts English letters, digits, - and _ only',
'اسم المجلد (اتركه فارغاً للإخراج من المجلد)': 'Folder name (leave empty to remove from folder)',
'الأمان': 'Security',
'الإعدادات': 'Settings',
'الاتصال ناجح': 'Connection successful',
'الاسم الجديد': 'New name',
'الاسم غير صالح أو لم يتغيّر': 'The name is invalid or unchanged',
'البصمة': 'Fingerprint',
'التالي': 'Next',
'التقاط صورة': 'Take a photo',
'الخزن المحلي والنسخ الاحتياطي': 'Local storage and backup',
'الربط السحابي': 'Cloud sync',
'الربط السحابي الخارجي (اختياري)': 'External cloud sync (optional)',
'الرقم الجديد يجب أن يختلف عن القديم': 'The new PIN must differ from the old one',
'الرقم السري': 'PIN',
'الرقم السري الحالي غير صحيح (المتبقي {0})': 'Current PIN is incorrect ({0} left)',
'الرقم السري غير صحيح. المحاولات المتبقية: {0}': 'Incorrect PIN. Attempts left: {0}',
'الرقم قصير: {0} أرقام على الأقل': 'PIN is too short: at least {0} digits',
'الرقمان غير متطابقين، حاول من جديد': 'The PINs do not match, try again',
'القفل التلقائي بعد مغادرة التطبيق': 'Auto-lock after leaving the app',
'الكل': 'All',
'المجلدات:': 'Folders:',
'المزيد': 'More',
'المفتاح محفوظ — اتركه فارغاً للإبقاء عليه': 'Key is saved — leave empty to keep it',
'الملف غير موجود. استخدم «فحص سلامة الملفات» أو استعد من نسخة احتياطية': 'File not found. Use "Check file integrity" or restore from a backup',
'الملفات المحفوظة: {0}  •  الحجم: {1}': 'Saved files: {0}  •  Size: {1}',
'الملفات سليمة': 'Files are intact',
'النسخ غير مكتمل (اختلاف الحجم)': 'Copy is incomplete (size mismatch)',
'بانتظار الرفع: {0} ملف': 'Waiting to upload: {0} file(s)',
'تأكيد': 'Confirm',
'تالفة ({0}):': 'Corrupted ({0}):',
'تخطي الآن (يمكن التفعيل لاحقاً من الإعدادات)': 'Skip for now (you can enable it later in Settings)',
'تسجيل فيديو': 'Record video',
'تسمح للمفتاح المستخدم بالرفع إليه. لن يُرسل أي شيء إلا بعد تفعيل المزامنة من الإعدادات.': 'that allows the key you use to upload to it. Nothing is sent until you enable sync in Settings.',
'تعذّر إنهاء الحفظ': 'Could not finish saving',
'تعذّر الحذف: {0}': 'Could not delete: {0}',
'تعذّر تشغيل البصمة': 'Could not start fingerprint',
'تعذّر حذف الملف': 'Could not delete the file',
'تعذّر فتح الملف المصدر': 'Could not open the source file',
'تعذّر فتح ملف النسخة الاحتياطية': 'Could not open the backup file',
'تعذّر فتح وجهة النسخة الاحتياطية': 'Could not open the backup destination',
'تغيير الرقم السري': 'Change PIN',
'تفعيل البصمة': 'Enable fingerprint',
'تفعيل الربط السحابي': 'Enable cloud sync',
'تفعيل الرقم السري': 'Enable PIN',
'تفعيل المزامنة': 'Enable sync',
'تم إنشاء النسخة الاحتياطية: {0} ملف{1}': 'Backup created: {0} file(s){1}',
'تم إيقاف القفل': 'Lock turned off',
'تم العثور على مشاكل': 'Problems found',
'تم تغيير الرقم السري': 'PIN changed',
'تم تفعيل الرقم السري': 'PIN enabled',
'تم حذف «{0}»': '"{0}" deleted',
'تم حفظ {0} ملف': 'Saved {0} file(s)',
'تم حفظ إعدادات الربط': 'Sync settings saved',
'تم فحص {0} ملف.': 'Checked {0} file(s).',
'تمت استعادة {0} ملف': 'Restored {0} file(s)',
'تمت جدولة المزامنة، ستبدأ عند توفر الإنترنت': 'Sync scheduled; it will start when internet is available',
'تُحفظ الملفات داخل الذاكرة الداخلية للتطبيق ولا تتأثر بمسح الكاش.': 'Files are stored in the app internal storage and are not affected by clearing the cache.',
'تُستخدم مع الرقم السري كبديل': 'Used as an alternative to the PIN',
'جارٍ إنشاء النسخة الاحتياطية…': 'Creating backup…',
'جارٍ إنشاء النسخة الاحتياطية… {0}/{1}': 'Creating backup… {0}/{1}',
'جارٍ اختبار الاتصال…': 'Testing connection…',
'جارٍ الاستعادة…': 'Restoring…',
'جارٍ الاستعادة… {0}/{1}': 'Restoring… {0}/{1}',
'جارٍ الحفظ والتحقق من الملفات… {0}/{1}': 'Saving and verifying files… {0}/{1}',
'جارٍ فحص الملفات…': 'Checking files…',
'جارٍ فحص الملفات… {0}/{1}': 'Checking files… {0}/{1}',
'حاول بعد {0} ثانية': 'Try again in {0} seconds',
'حذف': 'Delete',
'حذف الملف؟': 'Delete this file?',
'حسناً': 'OK',
'حفظ': 'Save',
'حول التطبيق': 'About',
'خزنة الوثائق': 'Documents Vault',
'خزنة الوثائق — الإصدار {0}': 'Documents Vault — version {0}',
'خطأ غير معروف': 'Unknown error',
'خطأ من الخادم': 'Server error',
'دقيقة': '1 minute',
'رجوع': 'Back',
'ستُضاف ملفات النسخة إلى ملفاتك الحالية بعد التحقق من سلامة كل ملف. لن يُحذف أو يُستبدل أي ملف موجود.': 'Backup files will be added to your current files after verifying each one. No existing file will be deleted or replaced.',
'سيتم حذف «{0}» نهائياً من الجهاز ولا يمكن التراجع إلا من نسخة احتياطية.': '"{0}" will be permanently deleted from the device and can only be recovered from a backup.',
'سيتم رفع الملفات عند توفر الإنترنت': 'Files will be uploaded when internet is available',
'صوت': 'Audio',
'صور': 'Images',
'ضع إصبعك على المستشعر': 'Place your finger on the sensor',
'عند التفعيل سيتم رفع ملفاتك (الحالية والجديدة) إلى الخادم الذي أدخلته أنت: {0}. هل توافق؟': 'When enabled, your files (current and new) will be uploaded to the server you entered: {0}. Do you agree?',
'عنوان الخادم يجب أن يبدأ بـ https://': 'Server address must start with https://',
'عنوان المشروع (https://xxxx.supabase.co)': 'Project URL (https://xxxx.supabase.co)',
'غير صحيح (المتبقي {0})': 'Incorrect ({0} left)',
'غير مفعّل': 'Off',
'فتح': 'Open',
'فتح بالبصمة': 'Unlock with fingerprint',
'فتح خزنة الوثائق': 'Unlock Documents Vault',
'فحص سلامة الملفات': 'Check file integrity',
'فشل {0}: {1}': '{0} failed: {1}',
'فشل إنشاء النسخة: {0}': 'Backup failed: {0}',
'فشل الاتصال: {0}': 'Connection failed: {0}',
'فشل التحقق من سلامة النسخة': 'Copy integrity check failed',
'فشل الفحص: {0}': 'Check failed: {0}',
'فشلت الاستعادة: {0}': 'Restore failed: {0}',
'فعّل الرقم السري أولاً (يبقى بديلاً دائماً للبصمة)': 'Enable the PIN first (it always remains the fallback for fingerprint)',
'فعّل المزامنة من شاشة الإعدادات لتتمكن من المزامنة.': 'Enable sync from the Settings screen to be able to sync.',
'فوراً': 'Immediately',
'فيديو': 'Video',
'قفل التطبيق بالرقم السري': 'Lock the app with a PIN',
'لا توجد بصمة مسجّلة أو غير مدعومة في هذا الجهاز': 'No fingerprint enrolled, or not supported on this device',
'لا توجد ملفات بعد.\\nاضغط «إضافة» لحفظ وثائقك بأي صيغة داخل الجهاز.': 'No files yet.\\nTap "Add" to save your documents of any format on the device.',
'لا توجد نتائج مطابقة': 'No matching results',
'لا يوجد تطبيق على الجهاز يدعم فتح هذا النوع من الملفات': 'No app on this device can open this file type',
'لا يوجد تطبيق كاميرا على الجهاز': 'No camera app on this device',
'لم تُنشأ نسخة احتياطية بعد': 'No backup created yet',
'لم يتم التقاط شيء': 'Nothing was captured',
'لم يتم تفعيل البصمة': 'Fingerprint was not enabled',
'لم يتم حفظ أي ملف': 'No file was saved',
'ليست نسخة احتياطية من هذا التطبيق': 'Not a backup of this app',
'محاولات كثيرة خاطئة': 'Too many wrong attempts',
'مزامنة الآن': 'Sync now',
'مساحة التخزين غير كافية': 'Not enough storage space',
'مستندات': 'Documents',
'مسح': 'Clear',
'مشاركة': 'Share',
'مشاركة «{0}»': 'Share "{0}"',
'مفتاح API': 'API key',
'مفعّل': 'On',
'مفقودة ({0}):': 'Missing ({0}):',
'ملف النسخة الاحتياطية تالف': 'The backup file is corrupted',
'ملف النسخة الاحتياطية غير صالح': 'The backup file is invalid',
'ملفاتك تُحفظ على جهازك فقط ولا تُرسل لأي خادم إلا إذا فعّلت الربط السحابي بنفسك.': 'Your files are stored on your device only and are never sent to any server unless you enable cloud sync yourself.',
'منع لقطات الشاشة': 'Block screenshots',
'موافق، فعّل': 'Agree, enable',
'نقل إلى مجلد': 'Move to folder',
'هناك عملية حفظ جارية، انتظر حتى تنتهي': 'A save is in progress, wait until it finishes',
'يبقى الخزن المحلي هو الأساس ويعمل دائماً بدون إنترنت.': 'Local storage remains the core and always works without internet.',
'يخفي محتوى التطبيق في قائمة التطبيقات الأخيرة': 'Hides app content in the recent apps list',
'يرفع نسخة من ملفاتك إلى خادمك الخاص (Supabase Storage) عند توفر الإنترنت فقط. ': 'Uploads a copy of your files to your own server (Supabase Storage) only when internet is available. ',
'يمكنك استعادة هذه الملفات من نسخة احتياطية سابقة.': 'You can restore these files from a previous backup.',
'يُخزَّن المفتاح مشفراً بمفتاح داخل Android Keystore على جهازك.': 'The key is stored encrypted using a key inside Android Keystore on your device.',
}


import sys, os
ROOT = sys.argv[1] if len(sys.argv) > 1 else 'KhaznaDocs'
SRC = ROOT + '/app/src/main/java'
PKG = SRC + '/com/khazna/docs'
RES = ROOT + '/app/src/main/res'

def edit(path, old, new, count=1):
    t = open(path, encoding='utf8').read()
    assert old in t, 'anchor not found in ' + path + ': ' + old[:50]
    open(path, 'w', encoding='utf8').write(t.replace(old, new, count))

keys = process(SRC)
used = set(keys)
miss = [k for k in used if k not in EN]
assert not miss, miss

def q(s):
    return s.replace('"', '\\"')

entries = ',\n'.join('    "%s" to "%s"' % (k, q(EN[k])) for k in sorted(used))
lang = """package com.khazna.docs.util

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

/** لغة الواجهة: عربي (افتراضي) أو إنجليزي. */
object Lang {
    var isEn by mutableStateOf(false)
        private set

    fun init(c: Context) {
        isEn = c.getSharedPreferences("khazna_lang", Context.MODE_PRIVATE).getString("lang", "ar") == "en"
    }

    fun set(c: Context, en: Boolean) {
        isEn = en
        c.getSharedPreferences("khazna_lang", Context.MODE_PRIVATE).edit().putString("lang", if (en) "en" else "ar").commit()
    }
}

fun tr(ar: String): String = if (Lang.isEn) (EN_STRINGS[ar] ?: ar) else ar

fun trf(ar: String, vararg args: Any?): String {
    var s = tr(ar)
    args.forEachIndexed { i, v -> s = s.replace("{" + i + "}", v.toString()) }
    return s
}

private val EN_STRINGS: Map<String, String> = mapOf(
""" + entries + """
)
"""
open(PKG + '/util/Lang.kt', 'w', encoding='utf8').write(lang)

# MainActivity
ma = PKG + '/MainActivity.kt'
edit(ma, 'import com.khazna.docs.ui.AppRoot', 'import com.khazna.docs.ui.AppRoot\nimport com.khazna.docs.util.Lang')
edit(ma, '        enableEdgeToEdge()\n', '        enableEdgeToEdge()\n        Lang.init(this)\n')
edit(ma, 'LocalLayoutDirection provides LayoutDirection.Rtl', 'LocalLayoutDirection provides (if (Lang.isEn) LayoutDirection.Ltr else LayoutDirection.Rtl)')

# Settings: language section
st = PKG + '/ui/SettingsScreen.kt'
edit(st, 'import androidx.compose.foundation.layout.Arrangement\n', 'import androidx.compose.foundation.layout.Arrangement\nimport com.khazna.docs.util.Lang\n')
section = """            Section("اللغة / Language", Icons.Default.Info, sectionTint(5)) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    FilterChip(
                        selected = !Lang.isEn,
                        onClick = { if (Lang.isEn) { Lang.set(activity, false); activity.recreate() } },
                        label = { Text("العربية") }
                    )
                    FilterChip(
                        selected = Lang.isEn,
                        onClick = { if (!Lang.isEn) { Lang.set(activity, true); activity.recreate() } },
                        label = { Text("English") }
                    )
                }
            }

"""
anchor = '            // ---------------- الأمان ----------------\n'
edit(st, anchor, section + anchor)

# English app name
os.makedirs(RES + '/values-en', exist_ok=True)
open(RES + '/values-en/strings.xml', 'w', encoding='utf8').write('<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <string name="app_name">Documents Vault</string>\n</resources>\n')
print('lang patch applied:', len(used), 'strings')
