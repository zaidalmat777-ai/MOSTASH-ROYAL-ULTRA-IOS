# MOSTASH SIGNER وMOSTASH DEVICE PROFILE

## ما تم تنفيذه

- أضيف ملف `MOSTASH_DEVICE_PROFILE.mobileconfig` بهوية MOSTASH ROYAL.
- الملف غير تدخلي: لا يحتوي MDM أو VPN أو Proxy أو شهادة جذر أو جمع UDID، و`PayloadContent` فارغ.
- أضيف قسم `MOSTASH DEVICE PROFILE` داخل حساب العميل مع زر تحميل، تعليمات تثبيت iOS، تسجيل اسم الجهاز بعد موافقة صريحة، وإلغاء الربط.
- أضيفت migration رقم `002_devices.sql` وجدول أجهزة مرتبط بحساب العميل، مع حالات `awaiting_verification` و`self_reported` و`verified` و`unlinked`.
- أضيفت مسارات API للعملاء: عرض الأجهزة، إنشاء تسجيل بموافقة صريحة، self-report، وإلغاء الربط. وأضيفت مسار للمالك لعرض الأجهزة.
- أضيف مصدر iPASide الأصلي داخل `integrations/ipaside` مع ملف MIT وترجمة طبقة التكامل. يعمل المحرك محليًا على Windows ولا تُرسل بيانات Apple ID إلى Backend MOSTASH.

## حد مهم لا يمكن تجاوزه بهذا التصميم

تثبيت ملف configuration profile عادي لا يرسل إثبات تثبيت إلى خادم MOSTASH. لذلك لا يغيّر التطبيق الحالة إلى «مسجل» بعد التحميل أو بعد الضغط على Install. `self_reported` يعني أن العميل صرّح بذلك فقط، وليس تحققًا تقنيًا. لا تصبح الحالة `verified` إلا بعد إضافة قناة attestation موثوقة ومصرح بها؛ لم يتم اختلاق هذه القناة.

الطريقة الحالية لتثبيت الملف هي: فتح الرابط في Safari، الضغط على Profile Downloaded، ثم Install من Settings > General > VPN & Device Management، ثم حذف الملف من المكان نفسه عند الحاجة. ملف التعريف ليس شهادة توقيع ولا يرفع قيود Apple.

## iPASide وLiveContainer

iPASide هو محرك التوقيع المحلي على Windows. MOSTASH يقدم ملف IPA فقط، ثم يستخدم العميل iPASide مع Apple Devices أو iTunes وجهاز موثوق. لا تدّعي صفحة المتجر تثبيت IPA مباشرة. LiveContainer متاح عبر المصدر المدمج للتطبيقات المتوافقة فقط، ولا يزيل قيود Apple أو يدعم الإضافات والإشعارات عن جميع التطبيقات.

## نتائج التحقق

- تم تحليل الملف كـ XML Property List بواسطة `plistlib`.
- تم تشغيل اختبارات Backend بعد إضافة migration ومسارات الأجهزة.
- تم تشغيل `dart format` و`flutter analyze` و`flutter test` بعد إضافة صفحة الملف.
- لم يُنفذ اختبار فعلي على iPhone 13 بنظام iOS 26.6.1 لعدم وجود جهاز متصل في بيئة البناء. لذلك لا يوجد ادعاء بتوافق هذا الجهاز.

## إعداد رابط التحميل

ابنِ Flutter مع:

```bash
flutter build ios --release --no-codesign --dart-define=MOSTASH_DEVICE_PROFILE_URL=https://your-domain.example/.well-known/MOSTASH_DEVICE_PROFILE.mobileconfig
```

يجب أن يقدم الخادم الملف بنوع MIME `application/x-apple-aspen-config` عبر HTTPS. لا تضع UDID أو بيانات تعريف حساسة في الرابط.

## المصادر

- [Apple: Install or remove configuration profiles](https://support.apple.com/guide/iphone/install-or-remove-configuration-profiles-iph6c493b19/ios)
- [Apple: Configuration Profile Reference](https://developer.apple.com/business/documentation/Configuration-Profile-Reference.pdf)
- [Apple: Register a single device](https://developer.apple.com/help/account/devices/register-a-single-device/)
- [iPASide الرسمي](https://github.com/pwnapplehat/iPASide)
- [LiveContainer الرسمي](https://github.com/LiveContainer/LiveContainer)
