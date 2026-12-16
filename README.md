# حصة · Hissa

سجّل المحاضرة، صوّر السبورة وكل صورة تنربط بثانيتها، حط نجمة على النقاط المهمة، وبعدها لخّصها بـ Gemini.
Record a lecture, snap the whiteboard (each photo is pinned to its exact second), star the key moments, then summarize it with Gemini.

- SwiftUI + SwiftData, iOS 17+، بدون أي مكتبات خارجية.
- بدون iCloud، بدون Push، بدون App Groups، بدون Extensions أو Widgets أو Live Activities.
- كل البيانات محلية (SwiftData + ملفات داخل Documents)، ومفتاح Gemini في Keychain.
- عربي (RTL) وإنجليزي (LTR)، والتبديل من الإعدادات داخل التطبيق.

## هيكل الملفات

```
Hissa/
├── project.yml                      ← XcodeGen (بدل ملف .xcodeproj)
├── .github/workflows/build-ipa.yml  ← يبني IPA غير موقّع على GitHub Actions
└── Hissa/
    ├── App/            HissaApp, RootView
    ├── Design/         Theme, Components, AuraBackground, SignatureWave
    ├── Models/         Models (Course, Lecture, LecturePhoto, LectureMarker), AISummary
    ├── Services/       AudioRecorder, AudioPlayer, Camera, FileStore, Keychain,
    │                   GeminiClient, LectureAIViewModel, MediaProcessing, Haptics, Localization
    ├── Features/
    │   ├── Welcome/    OnboardingNameView, CinematicSplashView
    │   ├── Home/       HomeView, CourseCard, CourseEditorSheet
    │   ├── Course/     CourseDetailView
    │   ├── Recording/  RecordingView, LiveVisualizer, CameraCaptureView, StealthModeView
    │   ├── Lecture/    LectureDetailView, VisualScrubber, AISummaryCards, PhotoViewer
    │   └── Settings/   SettingsView
    └── Resources/      Assets.xcassets, ar.lproj, en.lproj
```

## الرفع على GitHub وبناء الـ IPA

1. أنشئ مستودع جديد على GitHub (خاص أو عام).
2. ارفع محتوى هذا المجلد كله، ومعه مجلد `.github` (مخفي، تأكد إنه انرفع).
3. افتح تبويب **Actions** واختر **Build unsigned IPA** ثم **Run workflow** (أو يشتغل تلقائياً مع كل push على main).
4. بعد ما يخلص، افتح التشغيل ونزّل الملف **Hissa-unsigned-ipa** من قسم Artifacts.
5. فك الضغط، ووقّع `Hissa-unsigned.ipa` بالأداة اللي تستخدمها للتوقيع الشخصي، وثبّته.

إذا فشل البناء، ينرفع ملف `xcodebuild-log` في نفس الصفحة وفيه سبب الخطأ.

## Gemini

- من الإعدادات الصق مفتاحك من Google AI Studio.
- الصوت ينرفع دائماً عبر Files API (رفع على دفعات) لأن الطلب المباشر محدود بـ 20MB، والملف ينحذف من حساب قوقل بعد التلخيص.
- صور السبورة تنضغط وتنرسل مع الطلب (حد أقصى 30 صورة)، وكل صورة معها رقمها وثانيتها.
- الموديل الافتراضي `gemini-2.5-flash`، وإذا ما كان متاح للمفتاح يجرّب `gemini-3.8-flash` تلقائياً. تقدر تغيّره من الإعدادات.
