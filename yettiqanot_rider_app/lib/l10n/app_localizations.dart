import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

class AppLocalizations {
  AppLocalizations(this.locale);

  final Locale locale;

  static const supportedLocales = <Locale>[
    Locale('uz'),
    Locale('uz', 'Cyrl'),
    Locale('ru'),
  ];

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static AppLocalizations of(BuildContext context) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    assert(l10n != null, 'AppLocalizations not found in widget tree');
    return l10n!;
  }

  static const _strings = <String, Map<String, String>>{
    'uz': {
      'appTitle': 'Yettiqanot Rider',
      'chooseLanguage': 'Ilova tilini tanlang',
      'continue': 'Davom etish',
      'langUzLatin': "O'zbekcha (Lotin)",
      'langUzCyrl': 'Ўзбекча (Кирилл)',
      'langRu': 'Русский',
      'locationChecking': 'Joylashuv tekshirilmoqda…',
      'locationDeniedTitle': 'Joylashuvga ruxsat bering',
      'locationDeniedBody':
          'Yaqin atrofdagi manzillarni ko‘rsatish va buyurtma berish uchun joylashuv kerak.',
      'allow': 'Ruxsat berish',
      'notNow': 'Hozir emas',
      'openSettings': 'Sozlamalarni ochish',
      'retry': 'Qayta urinish',
      'serviceOffTitle': 'Geolokatsiyani yoqing',
      'serviceOffBody':
          'Telefoningizda joylashuv xizmati o‘chirilgan. Davom etish uchun yoqing.',
      'blockedTitle': 'Ruxsat bloklangan',
      'blockedBody':
          'Davom etish uchun Sozlamalardan joylashuvga ruxsat bering.',
      'homeTitle': 'Bosh sahifa',
      'grantedTitle': 'Joylashuv ruxsati berildi',
      'grantedBody': 'Endi ilova interfeysini davom ettirishingiz mumkin.',
      'enterPhoneTitle': 'Raqamni kiriting',
      'enterPhoneSubtitle':
          'Biz siz bilan bog‘lanish uchun raqamingizni saqlaymiz.',
      'phoneHint': 'XX XXX XX XX',
      'phoneRequired': 'Maydonni to‘ldiring',
      'next': 'Keyingi',
      'pickupLocation': 'Olib ketish manzili',
      'whereTo': 'Qayerga?',
      'to': 'Qayerga',
      'map': 'Xarita',
      'addressNotFound': 'Manzil topilmadi',
      'placeSearchTypeHint':
          'Manzil nomini yozing (kamida 2 ta harf)',
      'destinationAddress': 'Borish manzili',
      'done': 'Tayyor',
      'swipeToMoveMap': 'Xaritani siljitish uchun suring',
      'request': 'Buyurtma berish',
      'defaultTaxi': 'Oddiy taxi',
      'enterNameTitle': 'Ismingizni kiriting',
      'nameHint': 'Ism familiya',
      'nameRequired': 'Ismni kiriting',
      'settings': 'Sozlamalar',
      'tripHistory': 'Sayohatlar tarixi',
      'tripHistorySubtitle':
          'Xizmatlarni kuzatib boring, baholang va boshqaring.',
      'tripHistoryEmpty':
          'Hozircha yakunlangan safarlar yo‘q. Birinchi buyurtmangizdan keyin ular shu yerda paydo bo‘ladi.',
      'tripHistoryError': 'Tarix yuklanmadi. Internet yoki serverni tekshiring.',
      'tripHistoryUnavailable':
          'Serverda safarlar tarixi hali yoqilmagan. Keyinroq qayta urinib ko‘ring.',
      'tripHistoryDetail': 'Safar tafsilotlari',
      'tripHistoryDetailError':
          'Safar ma’lumotlari yuklanmadi. Qayta urinib ko‘ring.',
      'tripHistoryDistanceMeters': '{n} m',
      'myPlaces': 'Mening joylarim',
      'bonuses': 'Bonuslar va chegirmalar',
      'paymentMethod': "To'lov usuli",
      'inviteFriends': "Do'starni taklif qiling",
      'becomeDriver': "Haydovchi bo'lish",
      'notRegisteredTitle': "Haydovchi bo'lish",
      'notRegisteredBody':
          "Haydovchi bo‘lish uchun YettiQanot haydovchi botida ro‘yxatdan o‘ting.",
      'registerViaTelegram': "Telegram botda ro'yxatdan o'tish",
      'back': 'Orqaga',
      'contactUs': "Biz bilan bog'lanish",
      'news': 'Bildirishnomalar',
      'notificationsSubtitle':
          'Safar holati va baholangan narx haqidagi bildirishnomalar shu yerda saqlanadi (telefoningizda).',
      'notificationsEmpty':
          'Hozircha bildirishnomalar yo‘q. Safar boshlanganda yoki narx hisoblanganda ular shu yerda paydo bo‘ladi.',
      'notificationsError':
          'Habarlar yuklanmadi. Internet yoki serverni tekshiring.',
      'notificationsUnavailable':
          'Serverda bildirishnomalar ro‘yxati hali yoqilmagan. Keyinroq qayta urinib ko‘ring.',
      'notificationFareEstimateBody': 'Baholangan narx: {price} so‘m',
      'notificationTripFinishedFareBody':
          'Safar yakunlandi. Yo‘l haqi: {price} so‘m',
      'yangiliklar': 'Yangiliklar',
      'yangiliklarSubtitle':
          'Serverdan kelgan yangiliklar va xabarlar (tarmoq kerak).',
      'yangiliklarEmpty':
          'Hozircha yangiliklar yo‘q. Keyinroq yana tekshirib ko‘ring.',
      'yangiliklarError':
          'Yangiliklar yuklanmadi. Internet yoki serverni tekshiring.',
      'yangiliklarUnavailable':
          'Bu ro‘yxat serverda yo‘q yoki hali yoqilmagan.',
      'about': 'Dastur haqida',
      'myPlacesSubtitle':
          "Ko'pincha boradigan manzillarni qo'shing: uy, ish, sevimli kafe va boshqalar.",
      'addHomeAddress': "Uy manzilini qo'shing",
      'addWorkAddress': 'Ishxona manzilini kiriting',
      'newAddress': 'Yangi manzil',
      'enterAddress': 'Manzilni kiriting',
      'name': 'Nomi',
      'houseNumber': 'Uy raqami',
      'entrance': 'Kirish',
      'note': 'Izoh',
      'create': 'Yaratish',
      'appLanguage': 'Dastur tili',
      'theme': 'Mavzu',
      'deleteAccount': "Hisobni o'chirish",
      'attention': 'Diqqat',
      'deleteAccountConfirm':
          "Hisobingizni o'chirishni xohlaysizmi? Bu amal doimiydir va bekor qilinmaydi. Barcha safarlar tarixingiz, sozlamalaringiz va saqlangan ma'lumotlaringiz yo'qoladi. Agar yordam kerak bo'lsa, iltimos, davom etishdan oldin qo'llab-quvvatlash xizmati bilan bog'laning.",
      'yes': 'Ha',
      'no': "Yo'q",
      'chooseTheme': 'Mavzu tanlang',
      'light': 'Kun',
      'dark': 'Tun',
      'aboutApp': 'Dastur haqida',
      'privacyPolicy': 'Maxfiylik siyosati',
      'legalDocumentMissing':
          'Hujjat yuklanmadi yoki serverda topilmadi. Keyinroq urinib ko‘ring.',
      'privacyPolicyServerError':
          'Server vaqtincha xato qaytarmoqda. Keyinroq qayta urining.',
      'sessionExpiredSignInAgain': 'Sessiya tugadi. Iltimos, qayta kiring.',
      'userAgreement': 'Foydalanuvchi shartnomasi',
      'weOnSocial': 'Biz ijtimoiy tarmoqlardamiz',
      'rate': 'Baholash',
      'signOut': 'Chiqish',
      'editProfile': 'Profilni tahrirlash',
      'firstName': 'Ism',
      'surname': 'Familiya',
      'dateOfBirth': 'Tug‘ilgan sana',
      'selectDateTitle': 'Sanani tanlang',
      'datePickerConfirm': 'tasdiqlash',
      'saveProfile': 'Saqlash',
      'logoutConfirmBody': 'Chiqishni xohlaysizmi?',
      'dismissCancel': 'Bekor qilish',
      'otpTitle': 'Kirish',
      'otpSubtitle':
          'Telegramdagi YettiQanot rider botidan kelgan tasdiqlash kodini kiriting.',
      'otpCodeHint': 'Kod',
      'otpSendCode': 'Kod yuborish',
      'otpVerify': 'Tasdiqlash',
      'otpResend': 'Kodni qayta yuborish',
      'otpRequired': 'Kodni kiriting',
      'apiNotConfigured':
          'Server manzili berilmagan. flutter run --dart-define=YETTIQANOT_API_BASE=...',
      'loginOpenBot': 'YettiQanot rider botini ochish',
      'loginRetryIn': '{n} soniyadan keyin urining',
      'loginErrTimeout': 'Server javob bermadi, qaytadan urining.',
      'loginErrNetwork': 'Internet aloqasi yo‘q yoki server javob bermayapti.',
      'confirmOrder': 'Buyurtmani tasdiqlash',
      'orderSubmitDestination': 'Manzil va narxni yuborish',
      'orderDispatchedToDrivers':
          'So‘rov haydovchilarga yuborildi. Haydovchi qidirilmoqda.',
      'orderNativeApiMissingTitle': 'Ilovada buyurtma API hali yo‘q',
      'orderNativeApiMissingBody':
          'Serverda POST /v1/rider/requests va keyingi qadamlar yoqilmaguncha, buyurtmani Telegramdagi @YettiQanot_taxibot orqali bering — u yerda haydovchilarga yuborish bot bilan bir xil ishlaydi.',
      'orderNativeOrderingRetry': 'Qayta urinish',
      'priceOnRequest': 'Narx yuklanmadi — internet yoki serverni tekshiring',
      'priceFromServerLoading': 'Narx serverdan hisoblanmoqda…',
      'estimatedPriceNotReturned':
          'Server narxni qaytarmadi. Manzilni tekshirib qayta urining.',
      'destinationLegalRequired':
          'Davom etish uchun maxfiylik va foydalanuvchi shartlarini qabul qiling.',
      'destinationNotFound':
          'Buyurtma yoki manzil topilmadi. Qayta urinib ko‘ring.',
      'destinationConflictPending':
          'Faol yoki kutilayotgan buyurtmangiz bor. Avval uni yakunlang yoki bekor qiling.',
      'cancelOrder': 'Buyurtmani bekor qilish',
      'etaMinutes': '~{n} daq',
      'orderConfirmed': 'Buyurtma qabul qilindi. Haydovchi qidirilmoqda.',
      'orderErrPhoneRequired':
          'Davom etish uchun profilingizda telefon raqami kerak. Sozlamalar orqali kiriting.',
      'orderErrExpiredOrConflict':
          'So‘rov eskirgan yoki boshqa buyurtma bilan ziddiyat. Sahifani yangilab qayta urining.',
      'orderAssignmentEnded':
          'Bu buyurtma bekor qilindi yoki muddati tugadi. Kerak bo‘lsa, qaytadan buyurtma bering.',
      'orderWaitForDriverTimeout':
          'Haydovchi topish uzoqroq davom etmoqda. Pastga tortib yangilang yoki bekor qiling.',
      'tripLiveConnected': 'Safar yangilanishlari ulandi.',
      'activeTripTitle': 'Joriy safar',
      'tripFinishedPriceTitle': 'Safar yakunlandi',
      'tripFinishedPriceSubtitle': 'To‘lov summasi quyida ko‘rsatilgan.',
      'tripStatus': 'Safar holati',
      'statusSearching': 'Haydovchi qidirilmoqda',
      'statusOnTheWay': 'Haydovchi yo‘lda',
      'statusArrived': 'Haydovchi keldi',
      'statusInProgress': 'Safar davom etmoqda',
      'statusFinished': 'Safar yakunlandi',
      'statusCancelled': 'Safar bekor qilindi',
      'statusUnknown': 'Noma’lum holat',
      'driver': 'Haydovchi',
      'searchingDriver': 'Haydovchi qidirilmoqda…',
      'callDriver': 'Haydovchiga qo‘ng‘iroq',
      'driverFound': 'Haydovchi topildi',
      'driverFoundBody': 'Haydovchi yo‘lga chiqdi. Sizni kutmoqda.',
      'plate': 'Davlat raqami',
      'car': 'Avtomobil',
      'driverOnMap': 'Haydovchi xaritada',
      'driverWaitingFix': 'Haydovchi joylashuvi kutilmoqda…',
      'pickupShort': 'Olib ketish',
      'destinationShort': 'Manzil',
      'riderBlockedTitle': 'Buyurtma vaqtincha cheklangan',
      'riderBlockedBody':
          'Sizdan oxirgi 24 soatda haydovchi qabul qilgandan keyin bekor qilingan buyurtmalar ko‘p bo‘lgani uchun yangi buyurtma berish vaqtincha cheklangan. Keyinroq qayta urinib ko‘ring.',
      'riderBlockedRetry': 'Qayta urinish',
      'riderBlockedTryAgainIn': 'Qayta urinish: {time} dan keyin',
      'riderBlockedStillBlocked':
          'Hozircha cheklov kuchda. Keyinroq qayta urining.',
      'fare': 'Yo‘l haqi',
      'cancelTrip': 'Safarni bekor qilish',
      'cancelTripTitle': 'Safarni bekor qilasizmi?',
      'cancelTripBody': 'Safar bekor qilinsa, qaytarib bo‘lmaydi.',
      'cancelTripBodyDriverFound':
          'Haydovchi topilganidan keyin bekor qilishlar ko‘paysa, tizim vaqtincha buyurtma berishni cheklashi mumkin. Baribir bekor qilasizmi?',
      'tripCancelled': 'Safar bekor qilindi.',
    },
    'uz_Cyrl': {
      'appTitle': 'Yettiqanot Rider',
      'chooseLanguage': 'Илова тилини танланг',
      'continue': 'Давом этиш',
      'langUzLatin': "O'zbekcha (Lotin)",
      'langUzCyrl': 'Ўзбекча (Кирилл)',
      'langRu': 'Русский',
      'locationChecking': 'Жойлашув текширилмоқда…',
      'locationDeniedTitle': 'Жойлашувга рухсат беринг',
      'locationDeniedBody':
          'Яқин атрофдаги манзилларни кўрсатиш ва буюртма бериш учун жойлашув керак.',
      'allow': 'Рухсат бериш',
      'notNow': 'Ҳозир эмас',
      'openSettings': 'Созламаларни очиш',
      'retry': 'Қайта уриниш',
      'serviceOffTitle': 'Геолокацияни ёқинг',
      'serviceOffBody':
          'Телефонингизда жойлашув хизмати ўчирилган. Давом этиш учун ёқинг.',
      'blockedTitle': 'Рухсат блокланган',
      'blockedBody': 'Давом этиш учун Созламалардан жойлашувга рухсат беринг.',
      'homeTitle': 'Бош саҳифа',
      'grantedTitle': 'Жойлашув рухсати берилди',
      'grantedBody': 'Энди илова интерфейсини давом эттиришингиз мумкин.',
      'enterPhoneTitle': 'Рақамни киритинг',
      'enterPhoneSubtitle':
          'Биз сиз билан боғланиш учун рақамингизни сақлаймиз.',
      'phoneHint': 'XX XXX XX XX',
      'phoneRequired': 'Майдонни тўлдиринг',
      'next': 'Кейинги',
      'pickupLocation': 'Олиб кетиш манзили',
      'whereTo': 'Қаерга?',
      'to': 'Қаерга',
      'map': 'Харита',
      'addressNotFound': 'Манзил топилмади',
      'placeSearchTypeHint':
          'Манзил номини ёзинг (камида 2 та ҳарф)',
      'destinationAddress': 'Бориш манзили',
      'done': 'Тайёр',
      'swipeToMoveMap': 'Харитани силжитиш учун суринг',
      'request': 'Буюртма бериш',
      'defaultTaxi': 'Оддий такси',
      'enterNameTitle': 'Исмингизни киритинг',
      'nameHint': 'Исм фамилия',
      'nameRequired': 'Исмни киритинг',
      'settings': 'Созламалар',
      'tripHistory': 'Саёҳатлар тарихи',
      'tripHistorySubtitle':
          'Хизматларни кузатиб боринг, баҳоланг ва бошқаринг.',
      'tripHistoryEmpty':
          'Ҳозирча якунланган сафарлар йўқ. Биринчи буюртмангиздан кейин улар шу ерда пайдо бўлади.',
      'tripHistoryError': 'Тарих юкланмади. Интернет ёки серверни текширинг.',
      'tripHistoryUnavailable':
          'Серверда сафарлар тарихи ҳали ёқилмаган. Кейинроқ қайта уриниб кўринг.',
      'tripHistoryDetail': 'Сафар тафсилотлари',
      'tripHistoryDetailError':
          'Сафар маълумотлари юкланмади. Қайта уриниб кўринг.',
      'tripHistoryDistanceMeters': '{n} м',
      'myPlaces': 'Менинг жойларим',
      'bonuses': 'Бонуслар ва чегирмалар',
      'paymentMethod': 'Тўлов усули',
      'inviteFriends': 'Дўстларни таклиф қилинг',
      'becomeDriver': 'Ҳайдовчи бўлиш',
      'notRegisteredTitle': 'Ҳайдовчи бўлиш',
      'notRegisteredBody':
          'Ҳайдовчи бўлиш учун YettiQanot ҳайдовчи ботида рўйхатдан ўтинг.',
      'registerViaTelegram': 'Telegram ботда рўйхатдан ўтиш',
      'back': 'Орқага',
      'contactUs': 'Биз билан боғланиш',
      'news': 'Билдиришномалар',
      'notificationsSubtitle':
          'Сафар ҳолати ва баҳоланган нарх ҳақидаги билдиришномалар шу ерда сақланади (телефонингизда).',
      'notificationsEmpty':
          'Ҳозирча билдиришномалар йўқ. Сафар бошланганда ёки нарх ҳисобланганда улар шу ерда пайдо бўлади.',
      'notificationsError':
          'Хабарлар юкланмади. Интернет ёки серверни текширинг.',
      'notificationsUnavailable':
          'Серверда билдиришномалар рўйхати ҳали ёқилмаган. Кейинроқ қайта уриниб кўринг.',
      'notificationFareEstimateBody': 'Баҳоланган нарх: {price} сўм',
      'notificationTripFinishedFareBody':
          'Сафар якунланди. Йўл ҳақи: {price} сўм',
      'yangiliklar': 'Янгиликлар',
      'yangiliklarSubtitle':
          'Сервердан келган янгиликлар ва хабарлар (тармоқ керак).',
      'yangiliklarEmpty':
          'Ҳозирча янгиликлар йўқ. Кейинроқ яна текшириб кўринг.',
      'yangiliklarError':
          'Янгиликлар юкланмади. Интернет ёки серверни текширинг.',
      'yangiliklarUnavailable':
          'Бу рўйхат серверда йўқ ёки ҳали ёқилмаган.',
      'about': 'Дастур ҳақида',
      'myPlacesSubtitle':
          'Кўпинча борадиган манзилларни қўшинг: уй, иш, севимли кафе ва бошқалар.',
      'addHomeAddress': 'Уй манзилини қўшинг',
      'addWorkAddress': 'Ишхона манзилини киритинг',
      'newAddress': 'Янги манзил',
      'enterAddress': 'Манзилни киритинг',
      'name': 'Номи',
      'houseNumber': 'Уй рақами',
      'entrance': 'Кириш',
      'note': 'Изоҳ',
      'create': 'Яратиш',
      'appLanguage': 'Дастур тили',
      'theme': 'Мавзу',
      'deleteAccount': 'Ҳисобни ўчириш',
      'attention': 'Диққат',
      'deleteAccountConfirm':
          'Ҳисобингизни ўчиришни хоҳлайсизми? Бу амал доимийдир ва бекор қилинмайди. Барча сафарлар тарихингиз, созламаларингиз ва сақланган маълумотларингиз йўқолади. Агар ёрдам керак бўлса, илтимос, давом этишдан олдин қўллаб-қувватлаш хизмати билан боғланинг.',
      'yes': 'Ҳа',
      'no': "Йўқ",
      'chooseTheme': 'Мавзу танланг',
      'light': 'Кун',
      'dark': 'Тун',
      'aboutApp': 'Дастур ҳақида',
      'privacyPolicy': 'Махфийлик сиёсати',
      'legalDocumentMissing':
          'Ҳужжат юкланмади ёки серверда топилмади. Кейинроқ уриниб кўринг.',
      'privacyPolicyServerError':
          'Сервер вақтинча хато қайтармоқда. Кейинроқ қайта урининг.',
      'sessionExpiredSignInAgain': 'Сессия тугади. Илтимос, қайта киринг.',
      'userAgreement': 'Фойдаланувчи шартномаси',
      'weOnSocial': 'Биз ижтимоий тармоқлардамиз',
      'rate': 'Баҳолаш',
      'signOut': 'Чиқиш',
      'editProfile': 'Профилни таҳрирлаш',
      'firstName': 'Исм',
      'surname': 'Фамилия',
      'dateOfBirth': 'Туғилган сана',
      'selectDateTitle': 'Санани танланг',
      'datePickerConfirm': 'тасдиқлаш',
      'saveProfile': 'Сақлаш',
      'logoutConfirmBody': 'Чиқишни хоҳлайсизми?',
      'dismissCancel': 'Бекор қилиш',
      'otpTitle': 'Кириш',
      'otpSubtitle':
          'Telegramдаги YettiQanot rider ботидан келган тасдиқлаш кодини киритинг.',
      'otpCodeHint': 'Код',
      'otpSendCode': 'Код юбориш',
      'otpVerify': 'Тасдиқлаш',
      'otpResend': 'Кодни қайта юбориш',
      'otpRequired': 'Кодни киритинг',
      'apiNotConfigured':
          'Сервер манзили берилмаган. flutter run --dart-define=YETTIQANOT_API_BASE=...',
      'loginOpenBot': 'YettiQanot rider ботини очиш',
      'loginRetryIn': '{n} сониядан кейин уриниб кўринг',
      'loginErrTimeout': 'Сервер жавоб бермади, қайтадан уриниб кўринг.',
      'loginErrNetwork': 'Интернет алоқаси йўқ ёки сервер жавоб бермаяпти.',
      'confirmOrder': 'Буюртмани тасдиқлаш',
      'orderSubmitDestination': 'Манзил ва нархни юбориш',
      'orderDispatchedToDrivers':
          'Сўров ҳайдовчиларга юборилди. Ҳайдовчи қидирилмоқда.',
      'orderNativeApiMissingTitle': 'Иловада буюртма API ҳали йўқ',
      'orderNativeApiMissingBody':
          'Серверда POST /v1/rider/requests ва кейинги қадамлар ёқилмагунча, буюртмани Telegramдаги @YettiQanot_taxibot орқали беринг — у ерда ҳайдовчиларга юбориш бот билан бир хил ишлайди.',
      'orderNativeOrderingRetry': 'Қайта уриниш',
      'priceOnRequest': 'Нарх юкланмади — интернет ёки серверни текширинг',
      'priceFromServerLoading': 'Нарх сервердан ҳисобланмоқда…',
      'estimatedPriceNotReturned':
          'Сервер нархни қайтармади. Манзилни текшириб қайта урининг.',
      'destinationLegalRequired':
          'Давом этиш учун махфийлик ва фойдаланувчи шартларини қабул қилинг.',
      'destinationNotFound':
          'Буюртма ёки манзил топилмади. Қайта уриниб кўринг.',
      'destinationConflictPending':
          'Фаол ёки кутилаётган буюртмангиз бор. Аввал уни якунланг ёки бекор қилинг.',
      'cancelOrder': 'Буюртмани бекор қилиш',
      'etaMinutes': '~{n} дақ',
      'orderConfirmed': 'Буюртма қабул қилинди. Ҳайдовчи қидирилмоқда.',
      'orderErrPhoneRequired':
          'Давом этиш учун профилингизда телефон рақами керак. Созламалар орқали киритинг.',
      'orderErrExpiredOrConflict':
          'Сўров эскирган ёки бошқа буюртма билан зиддият. Саҳифани янгилаб қайта урининг.',
      'orderAssignmentEnded':
          'Бу буюртма бекор қилинди ёки муддати тугади. Керак бўлса, қайтадан буюртма беринг.',
      'orderWaitForDriverTimeout':
          'Ҳайдовчи топиш узоқроқ давом этмоқда. Пастга суриб янгиланг ёки бекор қилинг.',
      'tripLiveConnected': 'Сафар янгиланишлари уланди.',
      'activeTripTitle': 'Жорий сафар',
      'tripFinishedPriceTitle': 'Сафар якунланди',
      'tripFinishedPriceSubtitle': 'Тўлов суммаси қуйида кўрсатилган.',
      'tripStatus': 'Сафар ҳолати',
      'statusSearching': 'Ҳайдовчи қидирилмоқда',
      'statusOnTheWay': 'Ҳайдовчи йўлда',
      'statusArrived': 'Ҳайдовчи келди',
      'statusInProgress': 'Сафар давом этмоқда',
      'statusFinished': 'Сафар якунланди',
      'statusCancelled': 'Сафар бекор қилинди',
      'statusUnknown': 'Номаълум ҳолат',
      'driver': 'Ҳайдовчи',
      'searchingDriver': 'Ҳайдовчи қидирилмоқда…',
      'callDriver': 'Ҳайдовчига қўнғироқ',
      'driverFound': 'Ҳайдовчи топилди',
      'driverFoundBody': 'Ҳайдовчи йўлга чиқди. Сизни кутмоқда.',
      'plate': 'Давлат рақами',
      'car': 'Автомобиль',
      'driverOnMap': 'Ҳайдовчи харитада',
      'driverWaitingFix': 'Ҳайдовчи жойлашуви кутилмоқда…',
      'pickupShort': 'Олиб кетиш',
      'destinationShort': 'Манзил',
      'riderBlockedTitle': 'Буюртма вақтинча чекланган',
      'riderBlockedBody':
          'Сиздан охирги 24 соатда ҳайдовчи қабул қилгандан кейин бекор қилинган буюртмалар кўп бўлгани учун янги буюртма бериш вақтинча чекланган. Кейинроқ қайта уриниб кўринг.',
      'riderBlockedRetry': 'Қайта уриниш',
      'riderBlockedTryAgainIn': 'Қайта уриниш: {time} дан кейин',
      'riderBlockedStillBlocked':
          'Ҳозирча чеклов кучда. Кейинроқ қайта уриниб кўринг.',
      'fare': 'Йўл ҳақи',
      'cancelTrip': 'Сафарни бекор қилиш',
      'cancelTripTitle': 'Сафарни бекор қиласизми?',
      'cancelTripBody': 'Сафар бекор қилинса, қайтариб бўлмайди.',
      'cancelTripBodyDriverFound':
          'Ҳайдовчи топилганидан кейин бекор қилишлар кўпайса, тизим вақтинча буюртма беришни чеклаши мумкин. Барибир бекор қиласизми?',
      'tripCancelled': 'Сафар бекор қилинди.',
    },
    'ru': {
      'appTitle': 'Yettiqanot Rider',
      'chooseLanguage': 'Выберите язык приложения',
      'continue': 'Продолжить',
      'langUzLatin': "Узбекский (латиница)",
      'langUzCyrl': 'Узбекский (кириллица)',
      'langRu': 'Русский',
      'locationChecking': 'Проверяем доступ к геолокации…',
      'locationDeniedTitle': 'Разрешите геолокацию',
      'locationDeniedBody':
          'Нам нужна геолокация, чтобы показать ближайшие точки и оформить заказ.',
      'allow': 'Разрешить',
      'notNow': 'Не сейчас',
      'openSettings': 'Открыть настройки',
      'retry': 'Повторить',
      'serviceOffTitle': 'Включите геолокацию',
      'serviceOffBody':
          'Службы геолокации на телефоне выключены. Включите их, чтобы продолжить.',
      'blockedTitle': 'Доступ заблокирован',
      'blockedBody': 'Разрешите геолокацию в настройках, чтобы продолжить.',
      'homeTitle': 'Главная',
      'grantedTitle': 'Доступ к геолокации получен',
      'grantedBody': 'Теперь можно продолжать делать интерфейс приложения.',
      'enterPhoneTitle': 'Введите номер',
      'enterPhoneSubtitle': 'Мы сохраним номер, чтобы знать, куда позвонить.',
      'phoneHint': 'XX XXX XX XX',
      'phoneRequired': 'Заполните поле',
      'next': 'Далее',
      'pickupLocation': 'Место подачи',
      'whereTo': 'Куда едем?',
      'to': 'Куда',
      'map': 'Карта',
      'addressNotFound': 'Адрес не найден',
      'placeSearchTypeHint':
          'Введите адрес (минимум 2 символа)',
      'destinationAddress': 'Адрес назначения',
      'done': 'Готово',
      'swipeToMoveMap': 'Перемещайте карту свайпом',
      'request': 'Заказать',
      'defaultTaxi': 'Обычное такси',
      'enterNameTitle': 'Введите имя',
      'nameHint': 'Имя Фамилия',
      'nameRequired': 'Введите имя',
      'settings': 'Настройки',
      'tripHistory': 'История поездок',
      'tripHistorySubtitle': 'Отслеживайте, оценивайте и управляйте поездками.',
      'tripHistoryEmpty':
          'Пока нет завершённых поездок. Они появятся здесь после первого заказа.',
      'tripHistoryError':
          'Не удалось загрузить историю. Проверьте сеть или сервер.',
      'tripHistoryUnavailable':
          'История поездок на сервере пока не включена. Попробуйте позже.',
      'tripHistoryDetail': 'Детали поездки',
      'tripHistoryDetailError':
          'Не удалось загрузить поездку. Попробуйте снова.',
      'tripHistoryDistanceMeters': '{n} м',
      'myPlaces': 'Мои места',
      'bonuses': 'Бонусы и скидки',
      'paymentMethod': 'Способ оплаты',
      'inviteFriends': 'Пригласить друзей',
      'becomeDriver': 'Стать водителем',
      'notRegisteredTitle': 'Стать водителем',
      'notRegisteredBody':
          'Чтобы стать водителем, зарегистрируйтесь в Telegram-боте YettiQanot.',
      'registerViaTelegram': 'Зарегистрироваться в Telegram-боте',
      'back': 'Назад',
      'contactUs': 'Связаться с нами',
      'news': 'Уведомления',
      'notificationsSubtitle':
          'Здесь сохраняются уведомления о статусе поездки и расчётной цене (на устройстве).',
      'notificationsEmpty':
          'Пока уведомлений нет. Они появятся, когда поездка начнётся или будет рассчитана цена.',
      'notificationsError':
          'Не удалось загрузить сообщения. Проверьте сеть или сервер.',
      'notificationsUnavailable':
          'Список уведомлений на сервере пока не включён. Попробуйте позже.',
      'notificationFareEstimateBody': 'Расчётная цена: {price} сум',
      'notificationTripFinishedFareBody':
          'Поездка завершена. Стоимость: {price} сум',
      'yangiliklar': 'Новости',
      'yangiliklarSubtitle':
          'Новости и сообщения с сервера (нужен интернет).',
      'yangiliklarEmpty': 'Пока новостей нет. Загляните позже.',
      'yangiliklarError':
          'Не удалось загрузить новости. Проверьте сеть или сервер.',
      'yangiliklarUnavailable':
          'Этот список отсутствует на сервере или ещё не включён.',
      'about': 'О приложении',
      'myPlacesSubtitle':
          'Добавляйте адреса, куда часто ездите: дом, работа, любимое кафе и т.д.',
      'addHomeAddress': 'Добавить домашний адрес',
      'addWorkAddress': 'Добавить адрес работы',
      'newAddress': 'Новый адрес',
      'enterAddress': 'Введите адрес',
      'name': 'Название',
      'houseNumber': 'Дом',
      'entrance': 'Подъезд',
      'note': 'Комментарий',
      'create': 'Создать',
      'appLanguage': 'Язык приложения',
      'theme': 'Тема',
      'deleteAccount': 'Удалить аккаунт',
      'attention': 'Внимание',
      'deleteAccountConfirm':
          'Вы хотите удалить аккаунт? Это действие необратимо. Вся история поездок, настройки и сохранённые данные будут удалены. Если нужна помощь, пожалуйста, свяжитесь со службой поддержки перед продолжением.',
      'yes': 'Да',
      'no': 'Нет',
      'chooseTheme': 'Выберите тему',
      'light': 'День',
      'dark': 'Ночь',
      'aboutApp': 'О приложении',
      'privacyPolicy': 'Политика конфиденциальности',
      'legalDocumentMissing':
          'Документ не загружен или не найден на сервере. Попробуйте позже.',
      'privacyPolicyServerError':
          'Сервер временно вернул ошибку. Попробуйте позже.',
      'sessionExpiredSignInAgain': 'Сессия истекла. Войдите снова.',
      'userAgreement': 'Пользовательское соглашение',
      'weOnSocial': 'Мы в соцсетях',
      'rate': 'Оценить',
      'signOut': 'Выйти',
      'editProfile': 'Редактировать профиль',
      'firstName': 'Имя',
      'surname': 'Фамилия',
      'dateOfBirth': 'Дата рождения',
      'selectDateTitle': 'Выберите дату',
      'datePickerConfirm': 'подтвердить',
      'saveProfile': 'Сохранить',
      'logoutConfirmBody': 'Выйти из аккаунта?',
      'dismissCancel': 'Отмена',
      'otpTitle': 'Вход',
      'otpSubtitle': 'Введите код из Telegram-бота YettiQanot для пассажиров.',
      'otpCodeHint': 'Код',
      'otpSendCode': 'Отправить код',
      'otpVerify': 'Подтвердить',
      'otpResend': 'Отправить код снова',
      'otpRequired': 'Введите код',
      'apiNotConfigured':
          'Не задан адрес API. flutter run --dart-define=YETTIQANOT_API_BASE=...',
      'loginOpenBot': 'Открыть YettiQanot Rider бот',
      'loginRetryIn': 'Повторить через {n} с',
      'loginErrTimeout': 'Сервер не отвечает, попробуйте снова.',
      'loginErrNetwork': 'Нет соединения с интернетом или сервер не отвечает.',
      'confirmOrder': 'Подтвердить заказ',
      'orderSubmitDestination': 'Отправить адрес и цену',
      'orderDispatchedToDrivers': 'Заявка отправлена водителям. Ищем водителя.',
      'orderNativeApiMissingTitle': 'API заказа в приложении недоступен',
      'orderNativeApiMissingBody':
          'Пока на сервере не включены POST /v1/rider/requests и следующие шаги, оформляйте заказ в Telegram: @YettiQanot_taxibot — там рассылка водителям работает как в боте.',
      'orderNativeOrderingRetry': 'Повторить',
      'priceOnRequest': 'Цена не загружена — проверьте сеть или сервер',
      'priceFromServerLoading': 'Считаем цену на сервере…',
      'estimatedPriceNotReturned':
          'Сервер не вернул цену. Проверьте адрес и попробуйте снова.',
      'destinationLegalRequired':
          'Примите политику конфиденциальности и пользовательское соглашение.',
      'destinationNotFound': 'Заказ или адрес не найдены. Попробуйте снова.',
      'destinationConflictPending':
          'Уже есть активная или ожидающая заявка. Завершите или отмените её.',
      'cancelOrder': 'Отменить заказ',
      'etaMinutes': '~{n} мин',
      'orderConfirmed': 'Заказ принят. Ищем водителя.',
      'orderErrPhoneRequired':
          'Нужен номер телефона в профиле. Укажите его в настройках.',
      'orderErrExpiredOrConflict':
          'Заявка устарела или конфликтует с другой. Обновите и попробуйте снова.',
      'orderAssignmentEnded':
          'Заказ отменён или истёк. При необходимости оформите новый.',
      'orderWaitForDriverTimeout':
          'Поиск водителя затянулся. Потяните вниз, чтобы обновить, или отмените.',
      'tripLiveConnected': 'Подключены обновления поездки.',
      'activeTripTitle': 'Текущая поездка',
      'tripFinishedPriceTitle': 'Поездка завершена',
      'tripFinishedPriceSubtitle': 'Итоговая стоимость указана ниже.',
      'tripStatus': 'Статус поездки',
      'statusSearching': 'Ищем водителя',
      'statusOnTheWay': 'Водитель в пути',
      'statusArrived': 'Водитель приехал',
      'statusInProgress': 'Поездка началась',
      'statusFinished': 'Поездка завершена',
      'statusCancelled': 'Поездка отменена',
      'statusUnknown': 'Неизвестный статус',
      'driver': 'Водитель',
      'searchingDriver': 'Ищем водителя…',
      'callDriver': 'Позвонить водителю',
      'driverFound': 'Водитель найден',
      'driverFoundBody': 'Водитель уже едет к вам.',
      'plate': 'Гос. номер',
      'car': 'Автомобиль',
      'driverOnMap': 'Водитель на карте',
      'driverWaitingFix': 'Ожидаем местоположение водителя…',
      'pickupShort': 'Подача',
      'destinationShort': 'Куда',
      'riderBlockedTitle': 'Заказы временно ограничены',
      'riderBlockedBody':
          'За последние 24 часа было слишком много отмен после принятия водителем, поэтому новые заказы временно недоступны. Попробуйте позже.',
      'riderBlockedRetry': 'Повторить',
      'riderBlockedTryAgainIn': 'Повтор через {time}',
      'riderBlockedStillBlocked':
          'Ограничение всё ещё активно. Попробуйте позже.',
      'fare': 'Стоимость',
      'cancelTrip': 'Отменить поездку',
      'cancelTripTitle': 'Отменить поездку?',
      'cancelTripBody': 'Это действие нельзя отменить.',
      'cancelTripBodyDriverFound':
          'Если часто отменять после того, как водитель найден, система может временно ограничить новые заказы. Всё равно отменить?',
      'tripCancelled': 'Поездка отменена.',
    },
  };

  String _keyFor(Locale l) {
    if (l.languageCode == 'uz' && l.countryCode == 'Cyrl') return 'uz_Cyrl';
    return l.languageCode;
  }

  String t(String key) {
    final k = _keyFor(locale);
    final table = _strings[k] ?? _strings['uz']!;
    return table[key] ?? _strings['uz']![key] ?? key;
  }
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) {
    return AppLocalizations.supportedLocales.any(
      (l) =>
          l.languageCode == locale.languageCode &&
          (l.countryCode == null || l.countryCode == locale.countryCode),
    );
  }

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(AppLocalizations(locale));
  }

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}
