JeffStudio لنظام macOS — طريقة التثبيت
=========================================

1) اسحب JeffStudio إلى مجلد Applications (التطبيقات).

2) أول تشغيل: التطبيق غير موقّع من أبل (لا يوجد حساب مطوّر)، لذلك سيمنعه macOS في المرة الأولى.
   • macOS 13 أو 14: اضغط على JeffStudio بالزر الأيمن ← فتح (Open) ← فتح.
   • macOS 15 أو أحدث: افتحه مرة، ثم اذهب إلى إعدادات النظام ← الخصوصية والأمان ← انزل للأسفل واضغط «فتح على أي حال» (Open Anyway).
   • أو من Terminal (أسرع طريقة):
       xattr -dr com.apple.quarantine /Applications/JeffStudio.app

3) اسمح بالأذونات عند الطلب: الميكروفون، وتسجيل الشاشة (للتسجيل واللقطات)، وتسجيل صوت النظام (للميكسر).

4) المايك الافتراضي لديسكورد والألعاب:
   • ثبّت BlackHole 2ch المجاني: https://existential.audio/blackhole/  أو:  brew install blackhole-2ch
   • في JeffStudio: صفحة «المايك الافتراضي» ← «استخدم BlackHole كمخرج».
   • في ديسكورد: الإعدادات ← الصوت والفيديو ← جهاز الإدخال ← BlackHole 2ch.

يتطلب macOS 13 أو أحدث (ميكسر التطبيقات يتطلب macOS 14.4+). يعمل على Apple Silicon و Intel.


JeffStudio for macOS — how to install
=====================================

1) Drag JeffStudio into Applications.

2) First launch: the app is not signed by Apple (no developer account), so macOS blocks it the first time.
   • macOS 13 or 14: right-click JeffStudio → Open → Open.
   • macOS 15 or later: open it once, then go to System Settings → Privacy & Security, scroll down and click "Open Anyway".
   • Or in Terminal (quickest):
       xattr -dr com.apple.quarantine /Applications/JeffStudio.app

3) Allow the permissions when asked: Microphone, Screen Recording (recording and screenshots),
   and System Audio Recording (mixer).

4) Virtual mic for Discord and games:
   • Install free BlackHole 2ch: https://existential.audio/blackhole/  or:  brew install blackhole-2ch
   • In JeffStudio: "Virtual mic" page → "Use BlackHole as output".
   • In Discord: Settings → Voice & Video → Input Device → BlackHole 2ch.

Requires macOS 13 or later (the app mixer needs macOS 14.4+). Runs on Apple Silicon and Intel.
