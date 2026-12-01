import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

const royalPurple = Color(0xFF9B5CFF);
const royalBlack = Color(0xFF17171D);
const royalCard = Color(0xFF15121F);
const ownerEmail = String.fromEnvironment('MOSTASH_OWNER_EMAIL');
const deviceProfileUrl = String.fromEnvironment('MOSTASH_DEVICE_PROFILE_URL');
const signerGuideUrl = String.fromEnvironment('MOSTASH_SIGNER_GUIDE_URL');
const bankName = String.fromEnvironment('MOSTASH_BANK_NAME', defaultValue: 'الراجحي');
const bankAccountHolder = String.fromEnvironment('MOSTASH_BANK_ACCOUNT_HOLDER', defaultValue: 'مبارك');
const bankIban = String.fromEnvironment('MOSTASH_BANK_IBAN', defaultValue: 'SA47 8000 0858 6081 1714 3151');

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = LocalStore();
  await store.load();
  runApp(MostashRoyalUltra(store: store));
}

class Product {
  Product({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
    required this.category,
    this.imagePath = '',
      this.stock = 0,
      this.offer = false,
      this.published = true,
      this.videoPath = '',
      this.ipaBundleId = '',
      this.ipaVersion = '',
      this.ipaStatus = 'غير موقع',
      this.ipaDownloadUrl = '',
  });
  String id;
  String name;
  String description;
  double price;
  String category;
  String imagePath;
  int stock;
  bool offer;
  bool published;
  String videoPath;
  String ipaBundleId;
  String ipaVersion;
  String ipaStatus;
  String ipaDownloadUrl;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'price': price,
        'category': category,
        'imagePath': imagePath,
        'stock': stock,
        'offer': offer,
        'published': published,
        'videoPath': videoPath,
        'ipaBundleId': ipaBundleId,
        'ipaVersion': ipaVersion,
        'ipaStatus': ipaStatus,
        'ipaDownloadUrl': ipaDownloadUrl,
      };

  factory Product.fromJson(Map<String, dynamic> json) => Product(
        id: json['id'] as String,
        name: json['name'] as String,
        description: json['description'] as String? ?? '',
        price: (json['price'] as num).toDouble(),
        category: json['category'] as String? ?? 'عام',
        imagePath: json['imagePath'] as String? ?? '',
        stock: json['stock'] as int? ?? 0,
        offer: json['offer'] as bool? ?? false,
        published: json['published'] as bool? ?? true,
        videoPath: json['videoPath'] as String? ?? '',
        ipaBundleId: json['ipaBundleId'] as String? ?? '',
        ipaVersion: json['ipaVersion'] as String? ?? '',
        ipaStatus: json['ipaStatus'] as String? ?? 'غير موقع',
        ipaDownloadUrl: json['ipaDownloadUrl'] as String? ?? '',
      );
}

class OrderRecord {
  OrderRecord(
      {required this.id,
      required this.items,
      required this.total,
      required this.createdAt,
      this.status = 'بانتظار الدفع',
      this.paymentMethod = 'غير محدد',
      this.customerId = 'local-customer',
      this.rejectionReason = '',
      this.receiptPath = '',
      this.transferName = '',
      this.bankReference = ''});
  final String id;
  final List<Map<String, dynamic>> items;
  final double total;
  final DateTime createdAt;
  String status;
  final String paymentMethod;
  String customerId;
  String rejectionReason;
  final String receiptPath;
  final String transferName;
  final String bankReference;

  Map<String, dynamic> toJson() => {
        'id': id,
        'items': items,
        'total': total,
        'createdAt': createdAt.toIso8601String(),
        'status': status,
        'paymentMethod': paymentMethod,
        'customerId': customerId,
        'rejectionReason': rejectionReason,
        'receiptPath': receiptPath,
        'transferName': transferName,
        'bankReference': bankReference,
      };
  factory OrderRecord.fromJson(Map<String, dynamic> json) => OrderRecord(
        id: json['id'] as String,
        items: List<Map<String, dynamic>>.from((json['items'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))),
        total: (json['total'] as num).toDouble(),
        createdAt: DateTime.parse(json['createdAt'] as String),
        status: json['status'] as String? ?? 'بانتظار الدفع',
        paymentMethod: json['paymentMethod'] as String? ?? 'غير محدد',
        customerId: json['customerId'] as String? ?? 'local-customer',
        rejectionReason: json['rejectionReason'] as String? ?? '',
        receiptPath: json['receiptPath'] as String? ?? '',
        transferName: json['transferName'] as String? ?? '',
        bankReference: json['bankReference'] as String? ?? '',
      );
}

class DeviceRegistration {
  DeviceRegistration({required this.id, required this.name, required this.createdAt, this.status = 'بانتظار التحقق'});
  final String id;
  final String name;
  final DateTime createdAt;
  String status;
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'createdAt': createdAt.toIso8601String(), 'status': status};
  factory DeviceRegistration.fromJson(Map<String, dynamic> json) => DeviceRegistration(
        id: json['id'] as String,
        name: json['name'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
        status: json['status'] as String? ?? 'بانتظار التحقق',
      );
}

class LocalAccount {
  const LocalAccount({
    required this.id,
    required this.name,
    required this.username,
    required this.email,
    required this.passwordSalt,
    required this.passwordDigest,
    required this.createdAt,
    this.avatarPath = '',
  });

  final String id;
  final String name;
  final String username;
  final String email;
  final String passwordSalt;
  final String passwordDigest;
  final DateTime createdAt;
  final String avatarPath;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'username': username,
        'email': email,
        'passwordSalt': passwordSalt,
        'passwordDigest': passwordDigest,
        'createdAt': createdAt.toIso8601String(),
        'avatarPath': avatarPath,
      };

  factory LocalAccount.fromJson(Map<String, dynamic> json) => LocalAccount(
        id: json['id'] as String,
        name: json['name'] as String,
        username: json['username'] as String,
        email: json['email'] as String,
        passwordSalt: json['passwordSalt'] as String,
        passwordDigest: json['passwordDigest'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
        avatarPath: json['avatarPath'] as String? ?? '',
      );
}

class StoreNotification {
  StoreNotification({required this.id, required this.message, required this.createdAt, this.read = false});
  final String id;
  final String message;
  final DateTime createdAt;
  bool read;

  Map<String, dynamic> toJson() => {
        'id': id,
        'message': message,
        'createdAt': createdAt.toIso8601String(),
        'read': read,
      };

  factory StoreNotification.fromJson(Map<String, dynamic> json) => StoreNotification(
        id: json['id'] as String,
        message: json['message'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
        read: json['read'] as bool? ?? false,
      );
}

const _notificationChannel = MethodChannel('mostash_royal/notifications');

Future<bool> requestSystemNotificationPermission() async {
  try {
    return await _notificationChannel.invokeMethod<bool>('requestPermission') ?? false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}

Future<String> getSystemNotificationPermission() async {
  try {
    return await _notificationChannel.invokeMethod<String>('permissionStatus') ?? 'unavailable';
  } on PlatformException {
    return 'unavailable';
  } on MissingPluginException {
    return 'unavailable';
  }
}

Future<void> openSystemNotificationSettings() async {
  try {
    await _notificationChannel.invokeMethod<void>('openSettings');
  } on PlatformException {
    // The platform may not expose system settings in this environment.
  } on MissingPluginException {
    // Not available outside the native iOS runner.
  }
}

String _passwordDigest(String password, String salt) {
  var bytes = crypto.sha256.convert(utf8.encode('$salt:$password')).bytes;
  for (var round = 0; round < 10000; round++) {
    bytes = crypto.sha256.convert([...bytes, ...utf8.encode('$salt:$round')]).bytes;
  }
  return bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
}

class LocalStore extends ChangeNotifier {
  late SharedPreferences _prefs;
  final products = <Product>[];
  final cart = <String, int>{};
  final favorites = <String>{};
  final orders = <OrderRecord>[];
  final notifications = <StoreNotification>[];
  final searchHistory = <String>[];
  final accounts = <LocalAccount>[];
  String? currentAccountId;
  bool notificationPromptAnswered = false;
  final complaints = <Map<String, dynamic>>[];
  final devices = <DeviceRegistration>[];
  bool english = false;
  bool dark = true;
  bool ownerUnlocked = false;

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    english = _prefs.getBool('english') ?? false;
    dark = _prefs.getBool('dark') ?? true;
    currentAccountId = _prefs.getString('currentAccountId');
    notificationPromptAnswered = _prefs.getBool('notificationPromptAnswered') ?? false;
    accounts.addAll((_prefs.getStringList('localAccounts') ?? []).map((e) => LocalAccount.fromJson(jsonDecode(e) as Map<String, dynamic>)));
    products
      ..clear()
      ..addAll((_prefs.getStringList('products') ?? [])
          .map((e) => Product.fromJson(jsonDecode(e) as Map<String, dynamic>)));
    await _loadPersonalData();
  }

  Future<void> _loadPersonalData() async {
    cart.clear();
    favorites.clear();
    orders.clear();
    notifications.clear();
    searchHistory.clear();
    complaints.clear();
    devices.clear();
    final accountId = currentAccountId;
    final prefix = accountId == null ? null : 'account_${accountId}_';
    final initialized = accountId == null || (_prefs.getBool('accountDataInitialized_$accountId') ?? false);
    final legacyOwner = accountId == null ? null : _prefs.getString('legacyAccountDataOwner');
    final canReadLegacy = accountId == null || legacyOwner == null || legacyOwner == accountId;
    List<String> readList(String key) {
      if (prefix != null && initialized) return _prefs.getStringList('$prefix$key') ?? <String>[];
      if (prefix != null) {
        final scoped = _prefs.getStringList('$prefix$key');
        if (scoped != null) return scoped;
      }
      return canReadLegacy ? (_prefs.getStringList(key) ?? <String>[]) : <String>[];
    }
    final cartKeys = readList('cartKeys');
    cart.addAll({
      for (final key in cartKeys)
        key: _prefs.getInt('${prefix ?? ''}cart_$key') ?? _prefs.getInt('cart_$key') ?? 0
    });
    favorites.addAll(readList('favorites'));
    searchHistory.addAll(readList('searchHistory').where((value) => value.trim().isNotEmpty).take(20));
    orders.addAll(readList('orders').map((e) => OrderRecord.fromJson(jsonDecode(e) as Map<String, dynamic>)));
    if (accountId != null) {
      for (final order in orders) {
        if (order.customerId == 'local-customer') order.customerId = accountId;
      }
    }
    // Migrate legacy string notifications in-place; old entries are retained and start unread.
    for (final raw in readList('notifications')) {
      dynamic decoded;
      try { decoded = jsonDecode(raw); } catch (_) { decoded = raw; }
      if (decoded is Map<String, dynamic> && decoded['id'] is String) {
        notifications.add(StoreNotification.fromJson(decoded));
      } else {
        final message = decoded is String ? decoded : raw;
        notifications.add(StoreNotification(
          id: 'legacy-${notifications.length}-${message.hashCode}',
          message: message,
          createdAt: DateTime.now(),
        ));
      }
    }
    complaints.addAll(readList('complaints').map((e) => Map<String, dynamic>.from(jsonDecode(e) as Map)));
    devices.addAll(readList('devices').map((e) => DeviceRegistration.fromJson(jsonDecode(e) as Map<String, dynamic>)));
    if (accountId != null && !initialized) {
      if (legacyOwner == null) await _prefs.setString('legacyAccountDataOwner', accountId);
      await persist();
    }
  }

  String _personalKey(String key) => currentAccountId == null ? key : 'account_${currentAccountId}_$key';

  Future<void> persist() async {
    await _prefs.setStringList(
        'products', products.map((p) => jsonEncode(p.toJson())).toList());
    await _prefs.setStringList(_personalKey('cartKeys'), cart.keys.toList());
    for (final item in cart.entries) {
      await _prefs.setInt(_personalKey('cart_${item.key}'), item.value);
    }
    await _prefs.setStringList(_personalKey('favorites'), favorites.toList());
    await _prefs.setStringList(_personalKey('searchHistory'), searchHistory.take(20).toList());
    await _prefs.setStringList(
        _personalKey('orders'), orders.map((o) => jsonEncode(o.toJson())).toList());
    await _prefs.setStringList(_personalKey('notifications'), notifications.map((n) => jsonEncode(n.toJson())).toList());
    await _prefs.setStringList(
        'localAccounts', accounts.map((a) => jsonEncode(a.toJson())).toList());
    await _prefs.setStringList(_personalKey('complaints'), complaints.map(jsonEncode).toList());
    await _prefs.setStringList(
        _personalKey('devices'), devices.map((d) => jsonEncode(d.toJson())).toList());
    if (currentAccountId != null) await _prefs.setBool('accountDataInitialized_$currentAccountId', true);
  }

  LocalAccount? get currentAccount {
    final id = currentAccountId;
    if (id == null) return null;
    for (final account in accounts) {
      if (account.id == id) return account;
    }
    return null;
  }

  bool get isOwnerAccount {
    final account = currentAccount;
    return account != null &&
        ownerEmail.trim().isNotEmpty &&
        account.email.toLowerCase() == ownerEmail.trim().toLowerCase();
  }

  int get unreadNotificationCount => notifications.where((notification) => !notification.read).length;

  Future<String?> registerLocalAccount({
    required String name,
    required String username,
    required String email,
    required String password,
    String avatarPath = '',
  }) async {
    final cleanName = name.trim();
    final cleanUsername = username.trim();
    final cleanEmail = email.trim().toLowerCase();
    if (cleanName.isEmpty || cleanUsername.isEmpty || !RegExp(r'^\S+@\S+\.\S+$').hasMatch(cleanEmail) || password.length < 8) {
      return 'تحقق من الاسم واسم المستخدم والبريد وكلمة المرور (8 أحرف على الأقل).';
    }
    if (accounts.any((a) => a.email.toLowerCase() == cleanEmail)) return 'البريد مستخدم في حساب محلي على هذا الجهاز.';
    if (accounts.any((a) => a.username.toLowerCase() == cleanUsername.toLowerCase())) return 'اسم المستخدم مستخدم بالفعل.';
    final random = Random.secure();
    final salt = List<int>.generate(16, (_) => random.nextInt(256)).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final account = LocalAccount(
      id: 'local-${DateTime.now().microsecondsSinceEpoch}',
      name: cleanName,
      username: cleanUsername,
      email: cleanEmail,
      passwordSalt: salt,
      passwordDigest: _passwordDigest(password, salt),
      createdAt: DateTime.now(),
      avatarPath: avatarPath,
    );
    accounts.add(account);
    currentAccountId = account.id;
    await _prefs.setString('currentAccountId', account.id);
    await persist();
    notifyListeners();
    return null;
  }

  Future<String?> loginLocal(String emailOrUsername, String password) async {
    final query = emailOrUsername.trim().toLowerCase();
    LocalAccount? match;
    for (final account in accounts) {
      if (account.email.toLowerCase() == query || account.username.toLowerCase() == query) {
        match = account;
        break;
      }
    }
    if (match == null || _passwordDigest(password, match.passwordSalt) != match.passwordDigest) {
      return 'بيانات الدخول غير صحيحة.';
    }
    currentAccountId = match.id;
    await _prefs.setString('currentAccountId', match.id);
    await _loadPersonalData();
    notifyListeners();
    return null;
  }

  Future<void> logoutLocal() async {
    await persist();
    currentAccountId = null;
    ownerUnlocked = false;
    await _prefs.remove('currentAccountId');
    cart.clear();
    favorites.clear();
    orders.clear();
    notifications.clear();
    searchHistory.clear();
    complaints.clear();
    devices.clear();
    notifyListeners();
  }

  Future<String?> updateCurrentProfile({
    required String name,
    required String username,
    String? avatarPath,
  }) async {
    final current = currentAccount;
    if (current == null) return 'لا توجد جلسة حساب محلية.';
    final cleanName = name.trim();
    final cleanUsername = username.trim();
    if (cleanName.isEmpty || cleanUsername.isEmpty) return 'الاسم واسم المستخدم مطلوبان.';
    if (accounts.any((a) => a.id != current.id && a.username.toLowerCase() == cleanUsername.toLowerCase())) {
      return 'اسم المستخدم مستخدم بالفعل.';
    }
    final updated = LocalAccount(
      id: current.id,
      name: cleanName,
      username: cleanUsername,
      email: current.email,
      passwordSalt: current.passwordSalt,
      passwordDigest: current.passwordDigest,
      createdAt: current.createdAt,
      avatarPath: avatarPath ?? current.avatarPath,
    );
    final index = accounts.indexWhere((a) => a.id == current.id);
    if (index < 0) return 'تعذر العثور على الحساب المحلي.';
    accounts[index] = updated;
    await persist();
    notifyListeners();
    return null;
  }

  Future<void> saveNotificationPromptChoice() async {
    notificationPromptAnswered = true;
    await _prefs.setBool('notificationPromptAnswered', true);
    notifyListeners();
  }

  Future<void> markAllNotificationsRead() async {
    for (final notification in notifications) {
      notification.read = true;
    }
    await persist();
    notifyListeners();
  }

  Future<void> markNotificationRead(StoreNotification notification) async {
    notification.read = true;
    await persist();
    notifyListeners();
  }

  Future<void> addDevice(String name) async {
    devices.insert(0, DeviceRegistration(
        id: 'local-${DateTime.now().microsecondsSinceEpoch}',
        name: name,
        createdAt: DateTime.now()));
    await persist();
    notifyListeners();
  }

  Future<void> addComplaint(String title, String body) async {
    complaints.insert(0, {'title': title, 'body': body, 'status': 'مفتوحة', 'createdAt': DateTime.now().toIso8601String()});
    addNotification('تم إرسال الشكوى: $title');
    await persist();
  }

  Future<void> unlinkDevice(DeviceRegistration device) async {
    device.status = 'تم إلغاء الربط';
    await persist();
    notifyListeners();
  }

  void toggleFavorite(String id) {
    favorites.contains(id) ? favorites.remove(id) : favorites.add(id);
    persist();
    notifyListeners();
  }

  Future<void> addSearchTerm(String value) async {
    final term = value.trim();
    if (term.length < 2) return;
    searchHistory.removeWhere((item) => item.toLowerCase() == term.toLowerCase());
    searchHistory.insert(0, term);
    if (searchHistory.length > 20) searchHistory.removeRange(20, searchHistory.length);
    await persist();
    notifyListeners();
  }

  Future<void> clearFavorites() async {
    favorites.clear();
    await persist();
    notifyListeners();
  }

  Future<void> clearCart() async {
    cart.clear();
    await persist();
    notifyListeners();
  }

  bool addToCart(Product product) {
    if (!product.published || product.stock <= 0) return false;
    final current = cart[product.id] ?? 0;
    if (current >= product.stock) return false;
    cart[product.id] = current + 1;
    persist();
    notifyListeners();
    return true;
  }

  void setQuantity(String id, int quantity) {
    final product = products.where((p) => p.id == id).firstOrNull;
    if (quantity <= 0) {
      cart.remove(id);
    } else {
      if (product == null || !product.published || product.stock <= 0) {
        cart.remove(id);
      } else {
        cart[id] = quantity.clamp(1, product.stock).toInt();
      }
    }
    persist();
    notifyListeners();
  }

  double get total => cart.entries.fold(0, (sum, e) {
        final product = products.where((p) => p.id == e.key).firstOrNull;
        return sum + (product?.price ?? 0) * e.value;
      });

  bool canReceiveProduct(String productId) => orders.any((order) =>
      const ['مقبول', 'جاهز للتسليم', 'مكتمل'].contains(order.status) &&
      order.items.any((item) => item['productId'] == productId));

  List<Product> get publishedProducts =>
      products.where((product) => product.published).toList();

  List<String> get categories => publishedProducts
      .map((product) => product.category.trim())
      .where((category) => category.isNotEmpty)
      .toSet()
      .toList();

  int get cartCount => cart.values.fold(0, (sum, value) => sum + value);

  double get revenue => orders
      .where((order) => order.status == 'مكتمل')
      .fold(0, (sum, order) => sum + order.total);

  void addNotification(String message) {
    if (notifications.any((notification) => notification.message == message)) return;
    notifications.insert(0, StoreNotification(
      id: 'ntf-${DateTime.now().microsecondsSinceEpoch}',
      message: message,
      createdAt: DateTime.now(),
    ));
    if (notifications.length > 500) notifications.removeRange(500, notifications.length);
    persist();
    notifyListeners();
  }

  Future<void> removeNotification(StoreNotification notification) async {
    notifications.removeWhere((item) => item.id == notification.id);
    await persist();
    notifyListeners();
  }

  Future<void> updateOrderStatus(OrderRecord order, String status,
      {String reason = ''}) async {
    order.status = status;
    order.rejectionReason = reason;
    addNotification('تحديث الطلب ${order.id}: $status');
    await persist();
  }

  Future<OrderRecord?> placeOrder({String receiptPath = '', String transferName = '', String bankReference = ''}) async {
    if (cart.isEmpty) return null;
    final entries = cart.entries.toList();
    if (entries.any((e) {
      final p = products.where((p) => p.id == e.key).firstOrNull;
      return p == null || !p.published || e.value > p.stock;
    })) return null;
    final items = entries.map((e) {
      final p = products.firstWhere((p) => p.id == e.key);
      return {
        'productId': p.id,
        'name': p.name,
        'description': p.description,
        'quantity': e.value,
        'price': p.price
      };
    }).toList();
    final order = OrderRecord(
            id: 'M-${DateTime.now().millisecondsSinceEpoch}',
            items: items,
            total: total,
            createdAt: DateTime.now(),
            status: 'بانتظار الدفع',
            paymentMethod: 'تحويل بنكي',
            customerId: currentAccountId ?? 'legacy-customer',
            receiptPath: receiptPath,
            transferName: transferName.trim(),
            bankReference: bankReference.trim());
    orders.insert(0, order);
    for (final entry in entries) {
      final product = products.firstWhere((p) => p.id == entry.key);
      product.stock -= entry.value;
    }
    cart.clear();
    addNotification('تم إنشاء الطلب ${order.id} بانتظار مراجعة الدفع');
    await persist();
    notifyListeners();
    return order;
  }

  Future<void> checkout() async {
    await placeOrder();
  }

  Future<void> saveSettings({bool? setEnglish, bool? setDark}) async {
    if (setEnglish != null) english = setEnglish;
    if (setDark != null) dark = setDark;
    await _prefs.setBool('english', english);
    await _prefs.setBool('dark', dark);
    notifyListeners();
  }
}

class MostashRoyalUltra extends StatelessWidget {
  const MostashRoyalUltra({super.key, required this.store});
  final LocalStore store;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: store,
        builder: (context, _) => MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'MOSTASH ROYAL ULTRA',
          theme: ThemeData(
            brightness: store.dark ? Brightness.dark : Brightness.light,
            scaffoldBackgroundColor:
                store.dark ? royalBlack : const Color(0xFFF7F4FC),
            colorScheme: ColorScheme.fromSeed(
                seedColor: royalPurple,
                brightness: store.dark ? Brightness.dark : Brightness.light),
            fontFamily: 'Arial',
            useMaterial3: true,
          ),
          locale: Locale(store.english ? 'en' : 'ar'),
          home: SplashGate(store: store),
        ),
      );
}

class SplashGate extends StatefulWidget {
  const SplashGate({super.key, required this.store});
  final LocalStore store;
  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> with SingleTickerProviderStateMixin {
  late final AnimationController controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..forward();
  bool ready = false;

  @override
  void initState() {
    super.initState();
    _prepareFirstRun();
  }

  Future<void> _prepareFirstRun() async {
    await Future<void>.delayed(const Duration(seconds: 7));
    if (!mounted) return;
    if (!widget.store.notificationPromptAnswered) {
      final allow = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: const Text('فعّل إشعارات موستاش'),
          content: const Text('ابقَ على اطلاع دائم بآخر تحديثات متجر موستاش، وحالة طلباتك وعمليات الشراء والعروض الحصرية والتنبيهات المهمة.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('عدم السماح')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('سماح')),
          ],
        ),
      );
      if (allow == true) {
        await requestSystemNotificationPermission();
      }
      await widget.store.saveNotificationPromptChoice();
    }
    if (mounted) setState(() => ready = true);
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (ready) {
      return widget.store.currentAccount == null
          ? AuthPortal(store: widget.store)
          : HomeShell(store: widget.store);
    }
    return Scaffold(
      body: Center(
        child: FadeTransition(
          opacity: controller,
          child: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(mainAxisSize: MainAxisSize.min, children: const [
                Text('🦅', style: TextStyle(fontSize: 46)),
                SizedBox(width: 12),
                Text('♛', style: TextStyle(fontSize: 80, color: Color(0xFFFFC857))),
                SizedBox(width: 12),
                Text('ϟ', style: TextStyle(fontSize: 64, color: Color(0xFFE1C7FF))),
              ]),
              SizedBox(height: 12),
              Text('MØSTAĦ', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900, letterSpacing: 4)),
              Text('ROYAL ULTRA', style: TextStyle(color: royalPurple, letterSpacing: 3)),
            ],
          ),
        ),
      ),
    );
  }
}

class AuthPortal extends StatefulWidget {
  const AuthPortal({super.key, required this.store});
  final LocalStore store;
  @override
  State<AuthPortal> createState() => _AuthPortalState();
}

class _AuthPortalState extends State<AuthPortal> {
  bool registerMode = false;
  bool busy = false;
  bool termsAccepted = false;
  String avatarPath = '';
  final name = TextEditingController();
  final username = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  final confirmation = TextEditingController();

  @override
  void dispose() {
    name.dispose();
    username.dispose();
    email.dispose();
    password.dispose();
    confirmation.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (busy) return;
    if (!termsAccepted) {
      _message('يجب الموافقة على الشروط والأحكام وسياسة الخصوصية أولاً.');
      return;
    }
    if (registerMode && password.text != confirmation.text) {
      _message('كلمتا المرور غير متطابقتين.');
      return;
    }
    setState(() => busy = true);
    String? error;
    if (registerMode) {
      error = await widget.store.registerLocalAccount(
        name: name.text,
        username: username.text,
        email: email.text,
        password: password.text,
        avatarPath: avatarPath,
      );
    } else {
      error = await widget.store.loginLocal(email.text, password.text);
    }
    if (!mounted) return;
    setState(() => busy = false);
    if (error != null) {
      _message(error);
    } else {
      _message(registerMode ? 'تم إنشاء الحساب المحلي بنجاح.' : 'تم تسجيل الدخول.');
    }
  }

  void _message(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('♛', style: TextStyle(fontSize: 68, color: Color(0xFFFFC857))),
                  const Text('MØSTAĦ', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900, letterSpacing: 3)),
                  const Text('ROYAL ULTRA', style: TextStyle(color: royalPurple, letterSpacing: 3)),
                  const SizedBox(height: 24),
                  GlassCard(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(registerMode ? 'إنشاء حساب محلي' : 'تسجيل الدخول', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          const Text('حساب تجريبي يُحفظ على هذا الجهاز فقط. لا تستخدم كلمة مرور حساب حقيقي.'),
                          const SizedBox(height: 16),
                          if (registerMode) ...[
                            TextField(controller: name, textInputAction: TextInputAction.next, decoration: const InputDecoration(labelText: 'الاسم الكامل')),
                            TextField(controller: username, textInputAction: TextInputAction.next, decoration: const InputDecoration(labelText: 'اسم المستخدم')),
                          ],
                          TextField(controller: email, keyboardType: TextInputType.emailAddress, textInputAction: TextInputAction.next, decoration: InputDecoration(labelText: registerMode ? 'البريد الإلكتروني' : 'البريد الإلكتروني أو اسم المستخدم')),
                          TextField(controller: password, obscureText: true, textInputAction: registerMode ? TextInputAction.next : TextInputAction.done, onSubmitted: (_) { if (!registerMode) _submit(); }, decoration: const InputDecoration(labelText: 'كلمة المرور')),
                          if (registerMode) ...[
                            TextField(controller: confirmation, obscureText: true, decoration: const InputDecoration(labelText: 'تأكيد كلمة المرور')),
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              onPressed: () async {
                                final image = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
                                if (image != null && mounted) setState(() => avatarPath = image.path);
                              },
                              icon: const Icon(Icons.account_circle_outlined),
                              label: Text(avatarPath.isEmpty ? 'اختيار صورة الحساب (اختياري)' : 'تم اختيار صورة الحساب'),
                            ),
                          ],
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            value: termsAccepted,
                            onChanged: (value) => setState(() => termsAccepted = value ?? false),
                            title: const Text('أوافق على الشروط والأحكام وسياسة الخصوصية الخاصة بمتجر MOSTASH ROYAL', style: TextStyle(fontSize: 12)),
                            secondary: termsAccepted ? const Icon(Icons.check_circle, color: Colors.green) : null,
                            controlAffinity: ListTileControlAffinity.leading,
                          ),
                          const SizedBox(height: 18),
                          FilledButton(
                            onPressed: busy || !termsAccepted ? null : _submit,
                            child: busy ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text(registerMode ? 'إنشاء الحساب' : 'دخول'),
                          ),
                          TextButton(
                            onPressed: busy ? null : () => setState(() => registerMode = !registerMode),
                            child: Text(registerMode ? 'لديك حساب؟ تسجيل الدخول' : 'إنشاء حساب جديد'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.store});
  final LocalStore store;
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int tab = 0;
  @override
  Widget build(BuildContext context) {
    final pages = [
      HomePage(store: widget.store),
      ProductsPage(store: widget.store),
      FavoritesPage(store: widget.store),
      CartPage(store: widget.store),
      ProfilePage(store: widget.store, onNavigate: (value) => setState(() => tab = value))
    ];
    return Directionality(
      textDirection:
          widget.store.english ? TextDirection.ltr : TextDirection.rtl,
      child: Scaffold(
        body: SafeArea(child: pages[tab]),
        bottomNavigationBar: _RoyalBottomBar(
            selected: tab,
            cartCount: widget.store.cart.values.fold(0, (a, b) => a + b),
            onSelected: (value) => setState(() => tab = value)),
      ),
    );
  }
}

class _RoyalBottomBar extends StatelessWidget {
  const _RoyalBottomBar(
      {required this.selected,
      required this.cartCount,
      required this.onSelected});
  final int selected;
  final int cartCount;
  final ValueChanged<int> onSelected;
  @override
  Widget build(BuildContext context) {
    final items = [
      (Icons.home_rounded, 'الرئيسية'),
      (Icons.apps_rounded, 'التطبيقات'),
      (Icons.favorite_rounded, 'المفضلة'),
      (Icons.shopping_bag_rounded, 'السلة'),
      (Icons.person_rounded, 'حسابي')
    ];
    return Container(
      decoration: const BoxDecoration(
          color: Color(0xFF0D0A14),
          border: Border(top: BorderSide(color: Color(0xFF34204F)))),
      padding: const EdgeInsets.fromLTRB(8, 9, 8, 10),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
        for (var i = 0; i < items.length; i++)
          Expanded(
              child: InkWell(
                  onTap: () => onSelected(i),
                  borderRadius: BorderRadius.circular(18),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Stack(clipBehavior: Clip.none, children: [
                      Icon(items[i].$1,
                          size: 22,
                          color: selected == i ? royalPurple : Colors.white54),
                      if (i == 3 && cartCount > 0)
                        Positioned(
                            right: -9,
                            top: -8,
                            child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 5, vertical: 2),
                                decoration: const BoxDecoration(
                                    color: Colors.pinkAccent,
                                    shape: BoxShape.circle),
                                child: Text('$cartCount',
                                    style: const TextStyle(
                                        fontSize: 9,
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold))))
                    ]),
                    const SizedBox(height: 4),
                    Text(items[i].$2,
                        style: TextStyle(
                            fontSize: 10,
                            color: selected == i ? royalPurple : Colors.white54,
                            fontWeight: selected == i
                                ? FontWeight.bold
                                : FontWeight.normal)),
                  ]))),
      ]),
    );
  }
}

class ShellHeader extends StatelessWidget {
  const ShellHeader(
      {super.key,
      required this.title,
      this.action,
      this.showBrand = false,
      this.onBrandLongPress,
      this.onBrandTap,
      this.onNotifications,
      this.onNotificationsLongPress,
      this.onAccount,
      this.notificationCount = 0});
  final String title;
  final Widget? action;
  final bool showBrand;
  final VoidCallback? onBrandLongPress;
  final VoidCallback? onBrandTap;
  final VoidCallback? onNotifications;
  final VoidCallback? onNotificationsLongPress;
  final VoidCallback? onAccount;
  final int notificationCount;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
      child: Row(children: [
        Expanded(
            child: showBrand
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                        GestureDetector(
                            onLongPress: onBrandLongPress,
                            onTap: onBrandTap,
                            child: Row(mainAxisSize: MainAxisSize.min, children: const [
                              Text('♛', style: TextStyle(fontSize: 20, color: royalPurple)),
                              SizedBox(width: 6),
                              Text('MØSTAĦ', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: 2, color: Colors.white)),
                            ])),
                        Text('ROYAL ULTRA STORE',
                            style: TextStyle(
                                fontSize: 9,
                                letterSpacing: 2.2,
                                color: royalPurple,
                                fontWeight: FontWeight.bold))
                      ])
                : Text(title,
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w800))),
        if (showBrand) ...[
          GestureDetector(
            onLongPress: onNotificationsLongPress,
            child: IconButton(
              onPressed: onNotifications,
              icon: Badge(
                  label: Text('$notificationCount'),
                  child: Icon(Icons.notifications_none_rounded))),
          ),
          IconButton(
              onPressed: onAccount,
              icon: const Icon(Icons.account_circle_outlined, size: 27))
        ],
        if (action != null) action!,
      ]));
}

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.store});
  final LocalStore store;

  @override
  Widget build(BuildContext context) {
    final categories = ['الكل', ...store.categories].toSet().map((label) => (
          label.contains('لعبة') || label.contains('ألعاب')
              ? Icons.sports_esports_rounded
              : label.toLowerCase().contains('yalla')
                  ? Icons.emoji_events_rounded
                  : Icons.apps_rounded,
          label,
        )).toList();
    final products = store.publishedProducts;
    return ListView(
      padding: const EdgeInsets.only(bottom: 30),
      children: [
        _ReferenceHeader(
          store: store,
          onHome: () => Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => HomeShell(store: store)), (route) => false),
          onOwnerGate: () => _openOwnerGate(context),
        ),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: _PromoBanner(store: store, onTap: () => _openCategory(context, 'عروض'))),
        const SizedBox(height: 18),
        const _SectionTitle(title: 'التصنيفات'),
        SizedBox(
          height: 58,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            scrollDirection: Axis.horizontal,
            itemCount: categories.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) => _CategoryChip(icon: categories[i].$1, label: categories[i].$2, selected: i == 0, onTap: () => _openCategory(context, categories[i].$2)),
          ),
        ),
        const SizedBox(height: 20),
        _SectionTitle(
          title: 'أحدث التطبيقات',
          action: InkWell(onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductsPage(store: store))), child: const Text('عرض الكل', style: TextStyle(color: royalPurple, fontSize: 12))),
        ),
        if (products.isEmpty)
          const Padding(padding: EdgeInsets.all(30), child: Center(child: Text('لا توجد تطبيقات منشورة حاليًا')))
        else
          ...products.map((product) => _HomeAppCard(product: product, store: store)),
      ],
    );
  }

  void _openCategory(BuildContext context, String category) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => ProductsPage(store: store, category: category == 'الكل' ? null : category)));
  }

  Future<void> _openOwnerGate(BuildContext context) async {
    if (!context.mounted || !store.isOwnerAccount) return;
    store.ownerUnlocked = true;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => AdminPage(store: store)));
    store.ownerUnlocked = false;
  }
}

class _ReferenceHeader extends StatelessWidget {
  const _ReferenceHeader({required this.store, required this.onHome, required this.onOwnerGate});
  final LocalStore store;
  final VoidCallback onHome;
  final VoidCallback onOwnerGate;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 154,
    child: Stack(children: [
      Positioned.fill(child: CustomPaint(painter: _HeaderGlowPainter())),
      Positioned(
        top: 12,
        right: 16,
        child: Row(children: [
          _AdminNotificationButton(
            store: store,
            onOwnerLongPress: onOwnerGate,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => NotificationsPage(store: store))),
          ),
          IconButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProductsPage(store: store))),
            icon: const Icon(Icons.search_rounded, color: Color(0xFFD7B0FF), size: 29),
          ),
        ]),
      ),
      Positioned.fill(
        top: 38,
        child: GestureDetector(
          onTap: onHome,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: const [
              Text('♛', style: TextStyle(fontSize: 38, color: Color(0xFFFFC857), shadows: [Shadow(color: Color(0xFFFFE8A3), blurRadius: 18)])),
              SizedBox(width: 9),
              Text('MOSTASH', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: Color(0xFFFFD26B), letterSpacing: 1.3, shadows: [Shadow(color: Color(0xFFFF9D2E), blurRadius: 12)])),
              Text(' ROYAL', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: Color(0xFFB867FF), letterSpacing: 1.1, shadows: [Shadow(color: Color(0xFF8C36FF), blurRadius: 14)])),
            ]),
            const SizedBox(height: 4),
            const Text('متجرك الملكي بأفضل الأسعار', style: TextStyle(fontSize: 15, color: Colors.white, fontWeight: FontWeight.w600)),
            const SizedBox(height: 5),
            Container(width: 220, height: 1, color: const Color(0xFFFFD86B)),
          ]),
        ),
      ),
    ]),
  );
}

class _AdminNotificationButton extends StatefulWidget {
  const _AdminNotificationButton({required this.store, required this.onOwnerLongPress, required this.onTap});

  final LocalStore store;
  final VoidCallback onOwnerLongPress;
  final VoidCallback onTap;

  @override
  State<_AdminNotificationButton> createState() => _AdminNotificationButtonState();
}

class _AdminNotificationButtonState extends State<_AdminNotificationButton> {
  bool _openedForGesture = false;

  void _openOwnerPanelOnce() {
    if (_openedForGesture || !widget.store.isOwnerAccount) return;
    _openedForGesture = true;
    widget.onOwnerLongPress();
  }

  @override
  Widget build(BuildContext context) {
    final icon = IconButton(
      onPressed: widget.onTap,
      icon: Badge(
        label: widget.store.unreadNotificationCount == 0
            ? null
            : Text('${widget.store.unreadNotificationCount}'),
        child: const Icon(Icons.notifications_rounded,
            color: Color(0xFFD7B0FF), size: 27),
      ),
    );

    if (!widget.store.isOwnerAccount) return icon;

    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: <Type, GestureRecognizerFactory>{
        LongPressGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
          () => LongPressGestureRecognizer(
            duration: const Duration(milliseconds: 650),
          ),
          (recognizer) {
            recognizer.onLongPress = _openOwnerPanelOnce;
            recognizer.onLongPressEnd = (_) => _openedForGesture = false;
          },
        ),
      },
      child: icon,
    );
  }
}

class _HeaderGlowPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..shader = const RadialGradient(colors: [Color(0x663F00A8), Color(0x0010182B)]).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, p);
    final glow = Paint()..color = const Color(0x667B35FF)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 28);
    canvas.drawCircle(Offset(size.width * .18, size.height * .2), 42, glow);
    canvas.drawCircle(Offset(size.width * .84, size.height * .5), 54, glow);
  }
  @override
  bool shouldRepaint(covariant _HeaderGlowPainter oldDelegate) => false;
}

class _PromoBanner extends StatefulWidget {
  const _PromoBanner({required this.store, required this.onTap});
  final LocalStore store;
  final VoidCallback onTap;
  @override
  State<_PromoBanner> createState() => _PromoBannerState();
}

class _PromoBannerState extends State<_PromoBanner> {
  Timer? _timer;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) setState(() => _page = (_page + 1) % 3);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final offers = widget.store.publishedProducts.where((p) => p.offer).take(3).toList();
    final offer = offers.isEmpty ? null : offers[_page % offers.length];
    return InkWell(
      onTap: widget.onTap,
      borderRadius: BorderRadius.circular(30),
      child: Container(
        height: 286,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF0A1230), Color(0xFF20104A), Color(0xFF06372F)]),
          border: Border.all(color: const Color(0xFFC288FF), width: 2),
          boxShadow: const [BoxShadow(color: Color(0x88721BFF), blurRadius: 25), BoxShadow(color: Color(0x6636E7A6), blurRadius: 16)],
        ),
        child: Stack(children: [
          Positioned.fill(child: CustomPaint(painter: _BannerGlowPainter())),
          Positioned(left: -18, bottom: -26, child: Container(width: 220, height: 180, decoration: const BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Color(0xCC5123C9), Color(0x00241B55)])))),
          Positioned(right: -20, top: -38, child: Container(width: 190, height: 190, decoration: const BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Color(0xAA19D69F), Color(0x00203E48)])))),
          Positioned(left: 14, bottom: 14, child: const Text('♛', style: TextStyle(fontSize: 120, color: Color(0x66A87CFF), shadows: [Shadow(color: Color(0xFF8D3BFF), blurRadius: 24)]))),
          Positioned.fill(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 22), child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7), decoration: BoxDecoration(color: const Color(0xCC841CFF), borderRadius: BorderRadius.circular(22), boxShadow: const [BoxShadow(color: Color(0xFFB026FF), blurRadius: 14)]), child: Text(offer == null ? 'MOSTASH ROYAL' : 'عرض خاص  ♛', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900))),
            const Spacer(),
            Text(offer == null ? 'منتجاتك الرقمية\nبلمسة ملكية' : offer.name, textAlign: TextAlign.right, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 27, height: 1.05, fontWeight: FontWeight.w900, color: Colors.white, shadows: [Shadow(color: Color(0xFF9F35FF), blurRadius: 12)])),
            const SizedBox(height: 8),
            Text(offer == null ? 'اكتشف التطبيقات المنشورة الآن' : '${offer.price.toStringAsFixed(2)} ر.س', style: const TextStyle(fontSize: 18, color: Color(0xFFFFD76B), fontWeight: FontWeight.bold)),
            const SizedBox(height: 14),
            Align(alignment: Alignment.centerRight, child: Container(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10), decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), gradient: const LinearGradient(colors: [Color(0xFFB92EFF), Color(0xFF5E16C6)]), border: Border.all(color: const Color(0xFFE4BDFF)), boxShadow: const [BoxShadow(color: Color(0xFF8B25FF), blurRadius: 14)]), child: const Text('استكشف العرض الآن  ‹', style: TextStyle(fontWeight: FontWeight.bold)))),
            const SizedBox(height: 9),
            Center(child: Row(mainAxisSize: MainAxisSize.min, children: [for (var i = 0; i < 3; i++) Container(width: i == (_page % 3) ? 22 : 8, height: 8, margin: const EdgeInsets.symmetric(horizontal: 4), decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), color: i == (_page % 3) ? const Color(0xFFBD42FF) : Colors.white38))])),
          ]))),
        ]),
      ),
    );
  }
}

class _BannerGlowPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = const Color(0x33FFFFFF);
    for (var i = 0; i < 18; i++) {
      final x = (i * 47.0) % size.width;
      final y = (i * 29.0) % size.height;
      canvas.drawCircle(Offset(x, y), i.isEven ? 1.8 : 1, p);
    }
    final line = Paint()..color = const Color(0x556E39FF)..strokeWidth = 1.2;
    canvas.drawLine(Offset(0, size.height * .72), Offset(size.width * .55, 0), line);
    canvas.drawLine(Offset(size.width * .35, size.height), Offset(size.width, size.height * .25), line);
  }
  @override
  bool shouldRepaint(covariant _BannerGlowPainter oldDelegate) => false;
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({required this.icon, required this.label, required this.selected, required this.onTap});
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(22),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: selected ? const LinearGradient(colors: [Color(0xFF9A36FF), Color(0xFF491B92)]) : const LinearGradient(colors: [Color(0xFF211F35), Color(0xFF0D1928)]),
        border: Border.all(color: selected ? const Color(0xFFE7B5FF) : Colors.white24),
        boxShadow: selected ? const [BoxShadow(color: Color(0x663F00FF), blurRadius: 14)] : null,
      ),
      child: Row(children: [Icon(icon, size: 18, color: Colors.white), const SizedBox(width: 6), Text(label, style: const TextStyle(fontWeight: FontWeight.bold))]),
    ),
  );
}

class _HomeAppCard extends StatelessWidget {
  const _HomeAppCard({required this.product, required this.store});
  final Product product;
  final LocalStore store;
  @override
  Widget build(BuildContext context) {
    final hasInstallLink = product.ipaDownloadUrl.trim().isNotEmpty &&
        store.canReceiveProduct(product.id);
    return Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    child: InkWell(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductDetailPage(product: product, store: store))),
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(colors: [Color(0xFF111C37), Color(0xFF1D1233), Color(0xFF102D2C)]),
          border: Border.all(color: const Color(0x885E87FF)),
          boxShadow: const [BoxShadow(color: Color(0x443D00FF), blurRadius: 16)],
        ),
        child: Row(children: [
          _ProductVisual(product: product),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(product.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text(product.ipaVersion.isEmpty ? 'تطبيق رقمي' : 'الإصدار: ${product.ipaVersion}', style: const TextStyle(color: Colors.white70)),
            Text(product.description.isEmpty ? 'منتج رقمي منشور' : product.description, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right, style: const TextStyle(color: Colors.white60, fontSize: 12)),
            const SizedBox(height: 7),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              Text('${product.price.toStringAsFixed(0)} ر.س', style: const TextStyle(color: Color(0xFFFFD86B), fontWeight: FontWeight.bold)),
              const SizedBox(width: 8),
              IconButton(onPressed: () => store.toggleFavorite(product.id), icon: Icon(store.favorites.contains(product.id) ? Icons.favorite : Icons.favorite_border, color: const Color(0xFFB77CFF))),
            ]),
          ])),
          const SizedBox(width: 8),
          SizedBox(width: 82, child: FilledButton(onPressed: product.stock > 0 || hasInstallLink ? () async {
            if (hasInstallLink) {
              final uri = Uri.tryParse(product.ipaDownloadUrl);
              final opened = uri != null && await launchUrl(uri, mode: LaunchMode.externalApplication);
              if (!opened && context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر فتح رابط التثبيت. تحقق من الرابط أو طريقة التوزيع.')));
            } else {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => ProductDetailPage(product: product, store: store)));
            }
          } : null, child: Text(hasInstallLink ? 'تثبيت' : 'التفاصيل'))),
        ]),
      ),
    ),
  );
  }
}

class _ProductVisual extends StatelessWidget {
  const _ProductVisual({required this.product, this.size = 76});
  final Product product;
  final double size;
  @override
  Widget build(BuildContext context) {
    final path = product.imagePath;
    final image = path.isNotEmpty && File(path).existsSync() ? Image.file(File(path), fit: BoxFit.cover) : const Icon(Icons.apps_rounded, size: 42, color: Colors.white);
    return Container(width: size, height: size, clipBehavior: Clip.antiAlias, decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), gradient: const LinearGradient(colors: [Color(0xFF361B58), Color(0xFF17131F)])), child: image);
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.action});
  final String title;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Row(children: [
        Text(title,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
        const Spacer(),
        if (action != null) action!
      ]));
}

class _RoyalHero extends StatelessWidget {
  const _RoyalHero({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: const LinearGradient(
              colors: [Color(0xFF24113F), Color(0xFF0E0A16)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight),
          border: Border.all(color: royalPurple.withOpacity(.7)),
          boxShadow: [
            BoxShadow(
                color: royalPurple.withOpacity(.18),
                blurRadius: 24,
                spreadRadius: 2)
          ]),
      child: Row(children: [
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                  color: royalPurple.withOpacity(.2),
                  borderRadius: BorderRadius.circular(20)),
              child: const Text('♛  MOSTASH EXCLUSIVE',
                  style: TextStyle(
                      color: royalPurple,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      letterSpacing: .5))),
          const SizedBox(height: 14),
          const Text('عالمك الرقمي',
              style: TextStyle(fontSize: 25, fontWeight: FontWeight.w900)),
          const SizedBox(height: 7),
          Text('اكتشف منتجات موستاش الملكية.',
              style: TextStyle(color: Colors.white70, fontSize: 12)),
          const SizedBox(height: 16),
          FilledButton(onPressed: onTap, child: const Text('اكتشف التطبيقات'))
        ])),
        const SizedBox(width: 12),
        Container(
            width: 80,
            height: 100,
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: royalPurple.withOpacity(.15),
                boxShadow: [
                  BoxShadow(color: royalPurple.withOpacity(.45), blurRadius: 32)
                ]),
            child: const Center(
                child: Text('♛',
                    style: TextStyle(
                        fontSize: 58,
                        color: royalPurple,
                        shadows: [
                          Shadow(color: Colors.white54, blurRadius: 12)
                        ]))))
      ]));
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile(
      {required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GlassCard(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
      child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(24),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 28, color: royalPurple),
            const SizedBox(height: 8),
            Text(label,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11, color: Colors.white70))
          ])));
}

class ProductsPage extends StatefulWidget {
  const ProductsPage({super.key, required this.store, this.category});
  final LocalStore store;
  final String? category;
  @override
  State<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends State<ProductsPage> {
  String query = '';
  String sortBy = 'newest';
  @override
  Widget build(BuildContext context) {
    final normalizedQuery = query.trim().toLowerCase();
    final products = widget.store.publishedProducts
        .where(_matchesCategory)
        .where((p) => normalizedQuery.isEmpty ||
            p.name.toLowerCase().contains(normalizedQuery) ||
            p.category.toLowerCase().contains(normalizedQuery) ||
            p.description.toLowerCase().contains(normalizedQuery))
        .toList()
      ..sort((a, b) {
        if (sortBy == 'price_low') return a.price.compareTo(b.price);
        if (sortBy == 'price_high') return b.price.compareTo(a.price);
        return a.name.compareTo(b.name);
      });
    return Column(children: [
      ShellHeader(
          title: widget.category == null ? 'التطبيقات' : widget.category!,
          action: const SizedBox.shrink()),
      Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: TextField(
              onChanged: (v) => setState(() => query = v),
              onSubmitted: (value) { widget.store.addSearchTerm(value); },
              decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'ابحث عن منتج أو تصنيف',
                  border: OutlineInputBorder()))),
      if (query.trim().isEmpty && widget.store.searchHistory.isNotEmpty)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
          child: Row(children: [
            const Text('بحث سابق: ', style: TextStyle(color: Colors.white60, fontSize: 12)),
            for (final term in widget.store.searchHistory.take(6))
              Padding(padding: const EdgeInsetsDirectional.only(start: 6), child: ActionChip(label: Text(term), onPressed: () => setState(() => query = term))),
          ]),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
        child: Row(children: [
          const Text('الفرز:', style: TextStyle(color: Colors.white70)),
          const SizedBox(width: 8),
          DropdownButton<String>(value: sortBy, items: const [
            DropdownMenuItem(value: 'newest', child: Text('الاسم')),
            DropdownMenuItem(value: 'price_low', child: Text('السعر الأقل')),
            DropdownMenuItem(value: 'price_high', child: Text('السعر الأعلى')),
          ], onChanged: (value) { if (value != null) setState(() => sortBy = value); }),
        ]),
      ),
      const SizedBox(height: 14),
      if (products.isEmpty)
        const Expanded(
          child: Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: GlassCard(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.search_off_rounded, size: 42, color: royalPurple),
                  SizedBox(height: 12),
                  Text('لا توجد منتجات مطابقة', style: TextStyle(fontWeight: FontWeight.w800)),
                  SizedBox(height: 5),
                  Text('جرّب كلمة بحث أو تصنيفًا مختلفًا.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white60)),
                ]),
              ),
            ),
          ),
        )
      else
        Expanded(
          child: GridView.builder(
              padding: const EdgeInsets.all(20),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 240,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 14,
                  childAspectRatio: .78),
              itemCount: products.length,
              itemBuilder: (_, i) =>
                  ProductCard(product: products[i], store: widget.store)))
    ]);
  }

  bool _matchesCategory(Product product) {
    final category = widget.category;
    if (category == null || category == 'الكل') return true;
    if (category == 'عروض') return product.offer;
    return product.category == category;
  }
}

class ProductCard extends StatelessWidget {
  const ProductCard(
      {super.key,
      required this.product,
      required this.store,
      this.compact = false});
  final Product product;
  final LocalStore store;
  final bool compact;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => ProductDetailPage(product: product, store: store))),
        child: GlassCard(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
                child: Center(
                    child: AspectRatio(
                        aspectRatio: 1,
                        child: ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: Stack(fit: StackFit.expand, children: [
                              if (product.imagePath.isNotEmpty && File(product.imagePath).existsSync())
                                Image.file(File(product.imagePath), fit: BoxFit.cover)
                              else
                                Container(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topRight,
                                      end: Alignment.bottomLeft,
                                      colors: [royalPurple.withOpacity(.36), const Color(0xFF14101C)],
                                    ),
                                  ),
                                  child: const Icon(Icons.apps_rounded, size: 46, color: royalPurple),
                                ),
                              if (product.offer)
                                Positioned(top: 8, right: 8, child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(color: const Color(0xFF8C45D9), borderRadius: BorderRadius.circular(12)),
                                  child: const Text('عرض', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                                )),
                            ])),
                    ))),
            const SizedBox(height: 10),
            Text(product.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Row(children: [
              Text('${product.price.toStringAsFixed(2)} ر.س',
                  style: const TextStyle(
                      color: royalPurple, fontWeight: FontWeight.bold)),
              const Spacer(),
              IconButton(
                  onPressed: () => store.toggleFavorite(product.id),
                  icon: Icon(
                      store.favorites.contains(product.id)
                          ? Icons.favorite
                          : Icons.favorite_border,
                      color: Colors.pinkAccent))
            ]),
            if (!compact)
              Row(children: [
                Expanded(child: OutlinedButton(
                  onPressed: product.stock > 0 && product.published ? () {
                    final added = store.addToCart(product);
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(added ? 'تمت إضافة المنتج إلى السلة' : 'لا تتوفر كمية إضافية')));
                  } : null,
                  child: const Text('أضف للسلة'),
                )),
                const SizedBox(width: 6),
                Expanded(child: FilledButton(
                  onPressed: product.stock > 0 && product.published ? () async {
                    if (store.addToCart(product)) {
                      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => OrderReviewPage(store: store)));
                    }
                  } : null,
                  child: const Text('شراء الآن'),
                )),
              ]),
          ]),
        ),
      );
}

class ProductDetailPage extends StatelessWidget {
  const ProductDetailPage(
      {super.key, required this.product, required this.store});
  final Product product;
  final LocalStore store;
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('تفاصيل المنتج')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: SizedBox(
            height: 260,
            width: double.infinity,
            child: product.imagePath.isNotEmpty && File(product.imagePath).existsSync()
                ? Image.file(File(product.imagePath), fit: BoxFit.cover)
                : Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [royalPurple.withOpacity(.3), royalCard]),
                    ),
                    child: const Icon(Icons.auto_awesome, size: 100, color: royalPurple),
                  ),
          ),
        ),
        const SizedBox(height: 22),
        Text(product.name,
            style: Theme.of(context)
                .textTheme
                .headlineSmall
                ?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        Text(product.description),
        const SizedBox(height: 18),
        Text('${product.price.toStringAsFixed(2)} ر.س',
            style: const TextStyle(
                fontSize: 25, color: royalPurple, fontWeight: FontWeight.bold)),
        const SizedBox(height: 24),
        if (product.videoPath.isNotEmpty)
          OutlinedButton.icon(
            onPressed: () async {
              final opened = await launchUrl(Uri.file(product.videoPath), mode: LaunchMode.externalApplication);
              if (!opened && context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر فتح الفيديو على هذا الجهاز.')));
            },
            icon: const Icon(Icons.play_circle_outline),
            label: const Text('معاينة الفيديو'),
          ),
        if (store.canReceiveProduct(product.id) && product.ipaDownloadUrl.isNotEmpty)
          FilledButton.icon(
            onPressed: () async {
              final uri = Uri.tryParse(product.ipaDownloadUrl);
              final opened = uri != null && await launchUrl(uri, mode: LaunchMode.externalApplication);
              if (!opened && context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر فتح رابط التثبيت؛ تحقق من صلاحية الملف وتوزيعه.')));
            },
            icon: const Icon(Icons.download_for_offline_outlined),
            label: const Text('استلام التطبيق'),
          )
        else
          FilledButton.icon(
              onPressed: product.stock > 0 && product.published
                  ? () {
                      final added = store.addToCart(product);
                      if (added) Navigator.pop(context);
                      else ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('المنتج غير متوفر حالياً.')));
                    }
                  : null,
              icon: const Icon(Icons.add_shopping_cart),
              label: const Text('إضافة إلى السلة'))
      ]));
}

class FavoritesPage extends StatelessWidget {
  const FavoritesPage({super.key, required this.store});
  final LocalStore store;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          final items = store.publishedProducts
              .where((p) => store.favorites.contains(p.id))
              .toList();
          return Column(children: [
            ShellHeader(
              title: 'المفضلة',
              action: items.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'إزالة جميع العناصر',
                      onPressed: store.clearFavorites,
                      icon: const Icon(Icons.delete_sweep_outlined, color: Colors.white70),
                    ),
            ),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: GlassCard(
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            Container(
                              width: 78,
                              height: 78,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: royalPurple.withOpacity(.15),
                                boxShadow: [BoxShadow(color: royalPurple.withOpacity(.24), blurRadius: 26)],
                              ),
                              child: const Icon(Icons.favorite_border_rounded, size: 38, color: royalPurple),
                            ),
                            const SizedBox(height: 16),
                            const Text('قائمتك الملكية بانتظارك', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 8),
                            const Text('أضف المنتجات التي تهمك إلى المفضلة لتجدها هنا بسرعة.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white60)),
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProductsPage(store: store))),
                              icon: const Icon(Icons.explore_outlined),
                              label: const Text('استكشف المنتجات'),
                            ),
                          ]),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (_, index) => _FavoriteProductCard(product: items[index], store: store),
                    ),
            ),
          ]);
        },
      );
}

class _FavoriteProductCard extends StatelessWidget {
  const _FavoriteProductCard({required this.product, required this.store});
  final Product product;
  final LocalStore store;

  @override
  Widget build(BuildContext context) => GlassCard(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _ProductVisual(product: product, size: 88),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(product.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 5),
                Text(product.description.isEmpty ? product.category : product.description,
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white60, fontSize: 12, height: 1.35)),
                const SizedBox(height: 7),
                Text('${product.price.toStringAsFixed(2)} ر.س', style: const TextStyle(color: Color(0xFFFFD86B), fontSize: 15, fontWeight: FontWeight.w900)),
              ]),
            ),
            IconButton(
              tooltip: 'إزالة من المفضلة',
              onPressed: () => store.toggleFavorite(product.id),
              icon: const Icon(Icons.favorite, color: Color(0xFFFF5E9C)),
            ),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProductDetailPage(product: product, store: store))),
                icon: const Icon(Icons.open_in_new, size: 17),
                label: const Text('عرض المنتج'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                onPressed: product.stock > 0 && product.published
                    ? () {
                        final added = store.addToCart(product);
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(added ? 'أضيف المنتج إلى السلة' : 'لا تتوفر كمية إضافية')));
                      }
                    : null,
                icon: const Icon(Icons.add_shopping_cart, size: 17),
                label: const Text('أضف للسلة'),
              ),
            ),
          ]),
        ]),
      );
}

class CartPage extends StatelessWidget {
  const CartPage({super.key, required this.store});
  final LocalStore store;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          final items = store.cart.entries
              .map((entry) {
                final product = store.products.where((p) => p.id == entry.key).firstOrNull;
                return product == null ? null : MapEntry(product, entry.value);
              })
              .whereType<MapEntry<Product, int>>()
              .toList();
          return Column(children: [
            ShellHeader(
              title: 'السلة',
              action: items.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'إفراغ السلة',
                      onPressed: store.clearCart,
                      icon: const Icon(Icons.delete_sweep_outlined, color: Colors.white70),
                    ),
            ),
            if (items.isEmpty)
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: GlassCard(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Container(
                          width: 78,
                          height: 78,
                          decoration: BoxDecoration(shape: BoxShape.circle, color: royalPurple.withOpacity(.15)),
                          child: const Icon(Icons.shopping_bag_outlined, size: 38, color: royalPurple),
                        ),
                        const SizedBox(height: 16),
                        const Text('سلتك فارغة حالياً', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 8),
                        const Text('أضف المنتجات التي ترغب بها، وستظهر تفاصيلها وكمياتها هنا.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white60)),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProductsPage(store: store))),
                          icon: const Icon(Icons.storefront_outlined),
                          label: const Text('تصفح المتجر'),
                        ),
                      ]),
                    ),
                  ),
                ),
              )
            else ...[
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, index) => _CartProductCard(product: items[index].key, quantity: items[index].value, store: store),
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  child: GlassCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(children: [
                      Row(children: [const Text('الإجمالي الفرعي'), const Spacer(), Text('${store.total.toStringAsFixed(2)} ر.س', style: const TextStyle(fontWeight: FontWeight.bold))]),
                      const SizedBox(height: 6),
                      const Row(children: [Text('الخصومات'), Spacer(), Text('لا يوجد خصم مسجل')]),
                      const Divider(height: 18),
                      Row(children: [const Text('المجموع النهائي', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)), const Spacer(), Text('${store.total.toStringAsFixed(2)} ر.س', style: const TextStyle(fontSize: 18, color: Color(0xFFFFD86B), fontWeight: FontWeight.w900))]),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => OrderReviewPage(store: store))),
                          icon: const Icon(Icons.lock_outline),
                          label: const Text('متابعة إلى التحويل البنكي'),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
            ],
          ]);
        },
      );
}

class _CartProductCard extends StatelessWidget {
  const _CartProductCard({required this.product, required this.quantity, required this.store});
  final Product product;
  final int quantity;
  final LocalStore store;

  @override
  Widget build(BuildContext context) => GlassCard(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _ProductVisual(product: product, size: 76),
            const SizedBox(width: 11),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(product.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(product.description.isEmpty ? product.category : product.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white60, fontSize: 11)),
              const SizedBox(height: 6),
              Text('${product.price.toStringAsFixed(2)} ر.س للوحدة', style: const TextStyle(color: Color(0xFFFFD86B), fontWeight: FontWeight.bold)),
            ])),
            IconButton(
              tooltip: 'حذف المنتج من السلة',
              onPressed: () => store.setQuantity(product.id, 0),
              icon: const Icon(Icons.delete_outline, color: Colors.white60),
            ),
          ]),
          const Divider(height: 20),
          Row(children: [
            const Text('الكمية', style: TextStyle(color: Colors.white70)),
            const SizedBox(width: 8),
            _QuantityButton(icon: Icons.remove, onTap: () => store.setQuantity(product.id, quantity - 1)),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Text('$quantity', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
            _QuantityButton(icon: Icons.add, onTap: () => store.setQuantity(product.id, quantity + 1)),
            const Spacer(),
            Text('${(product.price * quantity).toStringAsFixed(2)} ر.س', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
          ]),
        ]),
      );
}

class _QuantityButton extends StatelessWidget {
  const _QuantityButton({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: royalPurple.withOpacity(.16),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(width: 34, height: 34, child: Icon(icon, size: 18, color: const Color(0xFFD7B0FF))),
        ),
      );
}

class OrderReviewPage extends StatefulWidget {
  const OrderReviewPage({super.key, required this.store});
  final LocalStore store;
  @override
  State<OrderReviewPage> createState() => _OrderReviewPageState();
}

class _OrderReviewPageState extends State<OrderReviewPage> {
  String receiptPath = '';
  final transferName = TextEditingController();
  final bankReference = TextEditingController();

  @override
  void dispose() {
    transferName.dispose();
    bankReference.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final items = store.cart.entries.map((entry) {
      final product = store.products.where((p) => p.id == entry.key).firstOrNull;
      return product == null ? null : MapEntry(product, entry.value);
    }).whereType<MapEntry<Product, int>>().toList();
    return Scaffold(
      appBar: AppBar(title: const Text('مراجعة الطلب')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        const Text('راجع المنتجات قبل التأكيد', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        for (final item in items) Card(child: ListTile(title: Text(item.key.name), subtitle: Text('${item.value} × ${item.key.price.toStringAsFixed(2)} ر.س'))),
        const Divider(),
        Text('الإجمالي: ${store.total.toStringAsFixed(2)} ر.س', style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
        const SizedBox(height: 16),
        GlassCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('بيانات التحويل\nالبنك: $bankName\nاسم صاحب الحساب: $bankAccountHolder\nIBAN: $bankIban'),
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(const ClipboardData(text: bankIban));
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم نسخ IBAN')));
            },
            icon: const Icon(Icons.copy),
            label: const Text('نسخ IBAN'),
          ),
        ])),
        const SizedBox(height: 12),
        TextField(
          controller: transferName,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(labelText: 'اسم صاحب التحويل', hintText: 'اكتب الاسم كما يظهر في التحويل'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: bankReference,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(labelText: 'المرجع البنكي', hintText: 'رقم العملية أو المرجع البنكي'),
        ),
        OutlinedButton.icon(
          onPressed: () async {
            try {
              final file = await ImagePicker().pickImage(source: ImageSource.gallery);
              if (file != null && mounted) setState(() => receiptPath = file.path);
            } catch (error) {
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر اختيار إثبات التحويل: $error')));
            }
          },
          icon: const Icon(Icons.upload_file),
          label: Text(receiptPath.isEmpty ? 'إرفاق صورة التحويل' : 'استبدال صورة التحويل'),
        ),
        if (receiptPath.isNotEmpty) Padding(
          padding: const EdgeInsets.only(top: 12),
          child: ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.file(File(receiptPath), height: 180, fit: BoxFit.cover)),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: items.isEmpty || receiptPath.isEmpty || transferName.text.trim().isEmpty || bankReference.text.trim().isEmpty ? null : () async {
            final order = await store.placeOrder(receiptPath: receiptPath, transferName: transferName.text, bankReference: bankReference.text);
            if (order != null && context.mounted) {
              await Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => OrderDetailPage(order: order, store: store)));
            }
          },
          icon: const Icon(Icons.check_circle_outline),
          label: const Text('تأكيد وإنشاء الطلب'),
        ),
      ]),
    );
  }
}

class OrderDetailPage extends StatelessWidget {
  const OrderDetailPage({super.key, required this.order, required this.store});
  final OrderRecord order;
  final LocalStore store;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: const Text('تفاصيل الطلب')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
      GlassCard(child: ListTile(leading: const Icon(Icons.receipt_long, color: royalPurple), title: Text(order.id), subtitle: Text('${order.total.toStringAsFixed(2)} ر.س • ${order.status}'))),
      const SizedBox(height: 16),
      const Text('مراحل الطلب', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
      for (final stage in ['بانتظار الدفع', 'قيد المراجعة', 'مقبول', 'جاهز للتسليم', 'مكتمل', 'مرفوض'])
        ListTile(
          leading: Icon(order.status == stage ? Icons.radio_button_checked : Icons.radio_button_unchecked, color: order.status == stage ? royalPurple : Colors.white38),
          title: Text(stage), dense: true,
        ),
        if (order.status == 'مرفوض' && order.rejectionReason.isNotEmpty) Text('سبب الرفض: ${order.rejectionReason}'),
        const SizedBox(height: 12),
        if (order.status == 'مقبول' || order.status == 'جاهز للتسليم' || order.status == 'مكتمل') ...[
          const Text('التسليم', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          for (final item in order.items) _OrderDeliveryAction(item: item, store: store),
        ]
        else
          const Text('لا يتاح استلام المنتج قبل مراجعة التحويل البنكي وقبول الطلب.'),
      ]),
    ),
  );
}

class _OrderDeliveryAction extends StatelessWidget {
  const _OrderDeliveryAction({required this.item, required this.store});
  final Map<String, dynamic> item;
  final LocalStore store;

  @override
  Widget build(BuildContext context) {
    final productId = item['productId'];
    final product = productId is String
        ? store.products.where((p) => p.id == productId).firstOrNull
        : null;
    if (product == null || product.ipaDownloadUrl.trim().isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: GlassCard(
          padding: const EdgeInsets.all(14),
          child: Text('لم يربط المالك ملف تسليم قابلًا للتنزيل بمنتج ${item['name'] ?? ''} بعد.'),
        ),
      );
    }
    if (!store.canReceiveProduct(product.id)) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: () async {
            final uri = Uri.tryParse(product.ipaDownloadUrl);
            final opened = uri != null && await launchUrl(uri, mode: LaunchMode.externalApplication);
            if (!opened && context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر فتح ملف التسليم؛ تحقق من رابط الملف وإمكانية الوصول إليه.')));
          },
          icon: const Icon(Icons.download_for_offline_outlined),
          label: Text('استلام ${item['name'] ?? 'المنتج'}'),
        ),
      ),
    );
  }
}

class OrdersPage extends StatelessWidget {
  const OrdersPage({super.key, required this.store});
  final LocalStore store;
  @override
  Widget build(BuildContext context) => Column(children: [
        const ShellHeader(title: 'الطلبات'),
        Expanded(
            child: store.orders.isEmpty
                ? const Center(child: Text('لا توجد طلبات بعد'))
                : ListView.builder(
                    padding: const EdgeInsets.all(20),
                    itemCount: store.orders.length,
                    itemBuilder: (_, i) {
                      final order = store.orders[i];
                      return Card(
                          child: ListTile(
                              leading: const CircleAvatar(
                                  child: Icon(Icons.receipt_long)),
                              title: Text(order.id),
                              subtitle: Text(
                                  '${order.items.length} منتجات • ${order.createdAt.day}/${order.createdAt.month}/${order.createdAt.year}'),
                              trailing: Text(
                                  '${order.total.toStringAsFixed(2)} ر.س'),
                              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                                  builder: (_) => OrderDetailPage(order: order, store: store)))));
                    },
                  )),
      ]);
}

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key, required this.store});
  final LocalStore store;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        title: const Text('الإشعارات'),
        actions: [
          if (store.unreadNotificationCount > 0)
            TextButton(onPressed: store.markAllNotificationsRead, child: const Text('تحديد الكل كمقروء')),
        ],
      ),
      body: store.notifications.isEmpty
          ? const Center(child: Text('لا توجد إشعارات'))
          : ListView.builder(
              padding: const EdgeInsets.all(20),
              itemCount: store.notifications.length,
              itemBuilder: (_, index) {
                final notification = store.notifications[index];
                return Card(
                  color: notification.read ? null : const Color(0xFF21182F),
                  child: ListTile(
                    leading: Icon(notification.read ? Icons.notifications_none : Icons.notifications_active, color: royalPurple),
                    title: Text(notification.message),
                    subtitle: Text('${notification.createdAt.day}/${notification.createdAt.month}/${notification.createdAt.year}'),
                    onTap: () => store.markNotificationRead(notification),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => store.removeNotification(notification),
                    ),
                  ),
                );
              },
            ),
    ),
  );
}

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key, required this.store, required this.onNavigate});
  final LocalStore store;
  final ValueChanged<int> onNavigate;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          final account = store.currentAccount;
          final avatarExists = account != null && account.avatarPath.isNotEmpty && File(account.avatarPath).existsSync();
          return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
            const ShellHeader(title: 'حسابي'),
            GlassCard(
              padding: const EdgeInsets.all(16),
              child: Column(children: [
                Row(children: [
                  CircleAvatar(
                    radius: 34,
                    backgroundColor: royalPurple.withOpacity(.3),
                    backgroundImage: avatarExists ? FileImage(File(account!.avatarPath)) : null,
                    child: avatarExists ? null : Text((account?.name.isNotEmpty ?? false) ? account!.name.substring(0, 1).toUpperCase() : '?', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(account?.name ?? 'حساب محلي', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 3),
                    Text('@${account?.username ?? ''}', style: const TextStyle(color: Color(0xFFD7B0FF))),
                    Text(account?.email ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white60, fontSize: 12)),
                  ])),
                  IconButton(tooltip: 'تعديل الملف الشخصي', onPressed: account == null ? null : () => showDialog(context: context, builder: (_) => _EditProfileDialog(store: store)), icon: const Icon(Icons.edit_outlined, color: royalPurple)),
                ]),
                const SizedBox(height: 14),
                Row(children: [
                  _ProfileMetric(label: 'طلباتي', value: '${store.orders.length}', icon: Icons.receipt_long_outlined),
                  const SizedBox(width: 8),
                  _ProfileMetric(label: 'المفضلة', value: '${store.favorites.length}', icon: Icons.favorite_border),
                  const SizedBox(width: 8),
                  _ProfileMetric(label: 'غير مقروء', value: '${store.unreadNotificationCount}', icon: Icons.notifications_none),
                ]),
              ]),
            ),
            const SizedBox(height: 16),
            _ProfileMenuCard(children: [
              _ProfileMenuTile(icon: Icons.receipt_long_outlined, title: 'طلباتي وسجل الشراء', subtitle: '${store.orders.length} طلب محفوظ محلياً', onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => OrdersPage(store: store)))),
              _ProfileMenuTile(icon: Icons.favorite_border, title: 'المفضلة', subtitle: '${store.favorites.length} منتج', onTap: () => onNavigate(2)),
              _ProfileMenuTile(icon: Icons.notifications_active_outlined, title: 'الإشعارات', subtitle: '${store.unreadNotificationCount} غير مقروء', onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => NotificationsPage(store: store)))),
              _ProfileMenuTile(icon: Icons.account_balance_wallet_outlined, title: 'المحفظة', subtitle: 'الدفع الحالي تحويل بنكي يدوي؛ لا يوجد رصيد محفظة', onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WalletInfoPage()))),
              _ProfileMenuTile(icon: Icons.support_agent_outlined, title: 'الدعم والشكاوى', subtitle: 'تسجيل محلي على هذا الجهاز فقط', onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ComplaintPage(store: store)))),
              _ProfileMenuTile(icon: Icons.settings_outlined, title: 'الإعدادات', subtitle: 'اللغة والمظهر والإشعارات', onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SettingsPage(store: store)))),
            ]),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFFF8A9B), side: BorderSide(color: const Color(0xFFFF8A9B).withOpacity(.5)), padding: const EdgeInsets.symmetric(vertical: 14)),
              onPressed: () async {
                await store.logoutLocal();
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تسجيل الخروج من الحساب المحلي.')));
              },
              icon: const Icon(Icons.logout),
              label: const Text('تسجيل الخروج'),
            ),
          ]);
        },
      );
}

class _ProfileMetric extends StatelessWidget {
  const _ProfileMetric({required this.label, required this.value, required this.icon});
  final String label;
  final String value;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Expanded(child: Container(
    padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
    decoration: BoxDecoration(color: royalPurple.withOpacity(.09), borderRadius: BorderRadius.circular(14), border: Border.all(color: royalPurple.withOpacity(.15))),
    child: Column(children: [Icon(icon, size: 17, color: royalPurple), const SizedBox(height: 4), Text(value, style: const TextStyle(fontWeight: FontWeight.w900)), Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: Colors.white60))]),
  ));
}

class _ProfileMenuCard extends StatelessWidget {
  const _ProfileMenuCard({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => GlassCard(padding: EdgeInsets.zero, child: Column(children: [
    for (var i = 0; i < children.length; i++) ...[
      children[i],
      if (i != children.length - 1) Divider(height: 1, indent: 58, color: royalPurple.withOpacity(.13)),
    ],
  ]));
}

class _ProfileMenuTile extends StatelessWidget {
  const _ProfileMenuTile({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ListTile(
    leading: Container(width: 38, height: 38, decoration: BoxDecoration(color: royalPurple.withOpacity(.13), borderRadius: BorderRadius.circular(12)), child: Icon(icon, color: const Color(0xFFD7B0FF), size: 20)),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
    subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Colors.white54)),
    trailing: const Icon(Icons.chevron_left, color: Colors.white38),
    onTap: onTap,
  );
}

class _EditProfileDialog extends StatefulWidget {
  const _EditProfileDialog({required this.store});
  final LocalStore store;
  @override
  State<_EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends State<_EditProfileDialog> {
  late final TextEditingController name = TextEditingController(text: widget.store.currentAccount?.name ?? '');
  late final TextEditingController username = TextEditingController(text: widget.store.currentAccount?.username ?? '');
  late String avatarPath = widget.store.currentAccount?.avatarPath ?? '';
  bool busy = false;
  @override
  void dispose() { name.dispose(); username.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('تعديل الملف الشخصي'),
    content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(controller: name, decoration: const InputDecoration(labelText: 'الاسم الكامل')),
      TextField(controller: username, decoration: const InputDecoration(labelText: 'اسم المستخدم')),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        onPressed: busy ? null : () async {
          try {
            final image = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
            if (image != null && mounted) setState(() => avatarPath = image.path);
          } catch (error) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر اختيار الصورة: $error')));
          }
        },
        icon: const Icon(Icons.photo_camera_back_outlined),
        label: Text(avatarPath.isEmpty ? 'اختيار صورة الحساب' : 'تغيير صورة الحساب'),
      ),
    ])),
    actions: [
      TextButton(onPressed: busy ? null : () => Navigator.pop(context), child: const Text('إلغاء')),
      FilledButton(
        onPressed: busy ? null : () async {
          setState(() => busy = true);
          final error = await widget.store.updateCurrentProfile(name: name.text, username: username.text, avatarPath: avatarPath);
          if (!mounted) return;
          if (error != null) { setState(() => busy = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error))); return; }
          Navigator.pop(context);
        },
        child: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('حفظ'),
      ),
    ],
  );
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.store});
  final LocalStore store;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(animation: store, builder: (context, _) => Scaffold(
    appBar: AppBar(title: const Text('الإعدادات')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      GlassCard(child: Column(children: [
        SwitchListTile(title: const Text('الوضع الداكن'), value: store.dark, onChanged: (value) => store.saveSettings(setDark: value)),
        const Divider(),
        ListTile(leading: const Icon(Icons.language, color: royalPurple), title: const Text('اللغة'), subtitle: Text(store.english ? 'English' : 'العربية'), trailing: const Icon(Icons.swap_horiz), onTap: () => store.saveSettings(setEnglish: !store.english)),
      ])),
      const SizedBox(height: 12),
      GlassCard(child: ListTile(
        leading: const Icon(Icons.notifications_active_outlined, color: royalPurple),
        title: const Text('إذن إشعارات iPhone'),
        subtitle: const Text('يفتح إعدادات النظام عند الحاجة. لا يعني الإذن وحده أن Push قد تم إعداده.'),
        onTap: () async {
          final permission = await getSystemNotificationPermission();
          if (permission == 'authorized' || permission == 'provisional') {
            if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أكد iPhone أن الإشعارات مسموح بها.')));
          } else if (permission == 'denied') {
            await openSystemNotificationSettings();
          } else {
            final granted = await requestSystemNotificationPermission();
            if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(granted ? 'أكد iPhone السماح بالإشعارات.' : 'لم يؤكد iPhone السماح بالإشعارات.')));
          }
        },
      )),
    ]),
  ));
}

class WalletInfoPage extends StatelessWidget {
  const WalletInfoPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('المحفظة')),
    body: Padding(padding: const EdgeInsets.all(20), child: GlassCard(child: Column(mainAxisSize: MainAxisSize.min, children: const [
      Icon(Icons.account_balance_wallet_outlined, size: 48, color: royalPurple),
      SizedBox(height: 14),
      Text('لا توجد محفظة أو رصيد إلكتروني مفعّل', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800), textAlign: TextAlign.center),
      SizedBox(height: 8),
      Text('طريقة الدفع الحالية هي التحويل البنكي اليدوي وإرفاق إثبات التحويل. لم نعرض رصيداً غير موجود أو ننشئ بوابة دفع.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white60)),
    ]))),
  );
}

class ComplaintPage extends StatefulWidget {
  const ComplaintPage({super.key, required this.store});
  final LocalStore store;
  @override
  State<ComplaintPage> createState() => _ComplaintPageState();
}

class _ComplaintPageState extends State<ComplaintPage> {
  final title = TextEditingController();
  final body = TextEditingController();
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('إرسال شكوى للمالك')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          TextField(controller: title, decoration: const InputDecoration(labelText: 'عنوان الشكوى')),
          const SizedBox(height: 12),
          TextField(controller: body, maxLines: 6, decoration: const InputDecoration(labelText: 'محتوى الشكوى', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () async {
              if (title.text.trim().isEmpty || body.text.trim().isEmpty) return;
              await widget.store.addComplaint(title.text.trim(), body.text.trim());
              if (context.mounted) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ الشكوى وإرسالها للمراجعة'))); Navigator.pop(context); }
            },
            icon: const Icon(Icons.send),
            label: const Text('إرسال الشكوى'),
          ),
          const Divider(height: 32),
          for (final complaint in widget.store.complaints) Card(child: ListTile(title: Text(complaint['title'] as String), subtitle: Text('${complaint['body']}\nالحالة: ${complaint['status']}'))),
        ]),
      );
}

class SignerPage extends StatelessWidget {
  const SignerPage({super.key, required this.store});
  final LocalStore store;

  Future<void> _openGuide(BuildContext context) async {
    if (signerGuideUrl.isEmpty) {
      if (context.mounted) showDialog<void>(
          context: context,
          builder: (_) => const AlertDialog(
              title: Text('إعداد MOSTASH SIGNER'),
              content: Text('اضبط MOSTASH_SIGNER_GUIDE_URL وقت البناء لرابط دليل Windows/iPASide. التوقيع لا يتم داخل خادم MOSTASH ولا من صفحة iPhone.')));
      return;
    }
    final uri = Uri.tryParse(signerGuideUrl);
    if (uri == null || !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر فتح دليل MOSTASH SIGNER')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final apps = store.publishedProducts.where((p) => p.category.contains('تطبيق') || p.category.toLowerCase().contains('app')).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('MOSTASH SIGNER')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        const GlassCard(child: Padding(padding: EdgeInsets.all(16), child: Text('التوقيع والتثبيت يتمان محليًا على Windows عبر iPASide بعد تنزيل IPA وتوصيل iPhone موثوق. لا تُرسل Apple ID أو رموز التحقق إلى MOSTASH. الصلاحية المجانية المعتادة 7 أيام وبحد أقصى 3 تطبيقات مستقلة، وLiveContainer للتطبيقات المتوافقة فقط.'))),
        const SizedBox(height: 12),
        FilledButton.icon(onPressed: () => _openGuide(context), icon: const Icon(Icons.open_in_new), label: const Text('فتح دليل Windows وiPASide')),
        const SizedBox(height: 16),
        const GlassCard(child: Padding(padding: EdgeInsets.all(14), child: Text('مهم: زر التنزيل يسلّم ملف IPA فقط. لا يوجد تثبيت مباشر من المتجر ولا تجاوز لتوقيع Apple. بعد التنزيل انقل الملف إلى iPASide على Windows لإجراء التوقيع المحلي وفق حسابك وجهازك.'))),
        const SizedBox(height: 16),
        Text('تطبيقات المتجر', style: Theme.of(context).textTheme.titleLarge),
        if (apps.isEmpty) const Padding(padding: EdgeInsets.only(top: 12), child: Text('لا توجد تطبيقات منشورة مرتبطة بملف IPA بعد. يرفع المالك IPA من Backend ثم يظهر هنا بعد مزامنة الكتالوج.')),
        for (final product in apps) Card(child: ListTile(
          leading: const Icon(Icons.apps, color: royalPurple),
          title: Text(product.name),
          subtitle: Text('${product.ipaStatus}${product.ipaVersion.isEmpty ? '' : ' • v${product.ipaVersion}'}${product.ipaBundleId.isEmpty ? '' : '\n${product.ipaBundleId}'}'),
          isThreeLine: product.ipaBundleId.isNotEmpty,
          trailing: product.ipaDownloadUrl.isEmpty ? const Icon(Icons.cloud_off) : IconButton(icon: const Icon(Icons.download), onPressed: () async { final uri = Uri.tryParse(product.ipaDownloadUrl); if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication); }),
        )),
      ]),
    );
  }
}

class DeviceProfilePage extends StatelessWidget {
  const DeviceProfilePage({super.key, required this.store});
  final LocalStore store;

  Future<void> _openProfile(BuildContext context) async {
    if (deviceProfileUrl.isEmpty) {
      if (context.mounted) {
        showDialog<void>(
            context: context,
            builder: (_) => const AlertDialog(
                  title: Text('رابط الملف غير مضبوط'),
                  content: Text('اضبط MOSTASH_DEVICE_PROFILE_URL وقت البناء لفتح ملف .mobileconfig من خادمك. لا يمكن تثبيت أصل داخل التطبيق مباشرة على iOS.'),
                ));
      }
      return;
    }
    final uri = Uri.tryParse(deviceProfileUrl);
    if (uri == null || !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر فتح رابط ملف التعريف')));
    }
  }

  Future<void> _register(BuildContext context) async {
    final controller = TextEditingController(text: 'جهازي');
    final consented = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('تسجيل جهاز بموافقة صريحة'),
        content: TextField(controller: controller, decoration: const InputDecoration(labelText: 'اسم الجهاز')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('أوافق وأسجل الاسم')),
        ],
      ),
    );
    if (consented == true && controller.text.trim().isNotEmpty) await store.addDevice(controller.text.trim());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('MOSTASH DEVICE PROFILE')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          const GlassCard(child: Padding(
            padding: EdgeInsets.all(16),
            child: Text('هذا الملف تعريفي فقط. لا يجمع UDID ولا يفعّل MDM أو VPN أو Proxy، وتنزيله لا يثبت أن التثبيت اكتمل. بعد التنزيل: افتح الإعدادات، اضغط Profile Downloaded، ثم Install.'))),
          const SizedBox(height: 12),
          FilledButton.icon(onPressed: () => _openProfile(context), icon: const Icon(Icons.download), label: const Text('تحميل ملف التعريف')),
          OutlinedButton.icon(onPressed: () => _register(context), icon: const Icon(Icons.verified_user_outlined), label: const Text('تسجيل اسم الجهاز بموافقة صريحة')),
          const SizedBox(height: 12),
          const Text('الحالة لا تصبح «مسجلاً» بمجرد تثبيت ملف عادي؛ الحالة المتاحة هنا تنتظر تحققًا مدعومًا من خادم أو تطبيق مقترن.'),
          const SizedBox(height: 12),
          for (final device in store.devices)
            Card(child: ListTile(
              leading: const Icon(Icons.phone_iphone),
              title: Text(device.name),
              subtitle: Text('${device.status} • ${device.createdAt.day}/${device.createdAt.month}/${device.createdAt.year}'),
              trailing: IconButton(icon: const Icon(Icons.link_off), tooltip: 'إلغاء الربط', onPressed: () => store.unlinkDevice(device)),
            )),
        ]),
      );
}

class AdminPage extends StatelessWidget {
  const AdminPage({super.key, required this.store});
  final LocalStore store;

  @override
  Widget build(BuildContext context) {
    final pendingOrders =
        store.orders.where((order) => order.status == 'بانتظار الدفع').toList();
    if (!store.ownerUnlocked) {
      return Scaffold(
        appBar: AppBar(title: const Text('لوحة الإدارة')),
        body: const Center(child: Text('الوصول إلى لوحة المالك يتطلب تحققًا.')),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('لوحة الإدارة')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('إدارة المتجر',
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Text(
                    '${store.products.length} منتجات • ${store.publishedProducts.length} منشورة'),
                Text(
                    '${store.orders.length} طلبات • ${store.revenue.toStringAsFixed(2)} ر.س إيرادات مكتملة'),
                Text('${pendingOrders.length} بانتظار الدفع'),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => showDialog(
                context: context, builder: (_) => ProductEditor(store: store)),
            icon: const Icon(Icons.add),
            label: const Text('إضافة منتج'),
          ),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => MediaManagerPage(store: store))),
            icon: const Icon(Icons.perm_media_outlined),
            label: const Text('إدارة الوسائط والأكواد'),
          ),
          for (final order in store.orders) _orderCard(context, order),
          const Divider(),
          for (final product in store.products) _productCard(context, product),
          const Divider(),
          const Text('أجهزة العملاء', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          for (final device in store.devices)
            ListTile(
              leading: const Icon(Icons.phone_iphone),
              title: Text(device.name),
              subtitle: Text('${device.status} • ${device.createdAt.toIso8601String()}'),
              trailing: device.status == 'تم إلغاء الربط'
                  ? null
                  : IconButton(
                      tooltip: 'إلغاء الربط',
                      icon: const Icon(Icons.link_off),
                      onPressed: () => store.unlinkDevice(device)),
            ),
        ],
      ),
    );
  }

  Widget _orderCard(BuildContext context, OrderRecord order) => Card(
        child: ListTile(
          leading: const Icon(Icons.receipt_long),
          title: Text(order.id),
          subtitle:
              Text('${order.total.toStringAsFixed(2)} ر.س • ${order.status}'),
          trailing: order.status == 'بانتظار الدفع'
              ? Wrap(
                  children: [
                    IconButton(
                        tooltip: 'قبول',
                        onPressed: () =>
                            store.updateOrderStatus(order, 'مقبول'),
                        icon: const Icon(Icons.check, color: Colors.green)),
                    IconButton(
                        tooltip: 'رفض',
                        onPressed: () => store.updateOrderStatus(order, 'مرفوض',
                            reason: 'رفض من لوحة المالك'),
                        icon: const Icon(Icons.close, color: Colors.red)),
                  ],
                )
              : null,
        ),
      );

  Widget _productCard(BuildContext context, Product product) => Card(
        child: ListTile(
          title: Text('${product.name} ${product.published ? '' : '(مخفي)'}'),
          subtitle: Text(
              '${product.price} ر.س • ${product.category} • مخزون ${product.stock}'),
          trailing: Wrap(
            children: [
              IconButton(
                  onPressed: () => showDialog(
                      context: context,
                      builder: (_) =>
                          ProductEditor(store: store, product: product)),
                  icon: const Icon(Icons.edit)),
              IconButton(
                  onPressed: () {
                    store.products.remove(product);
                    store.persist();
                    store.notifyListeners();
                  },
                  icon: const Icon(Icons.delete_outline, color: Colors.red)),
            ],
          ),
        ),
      );
}

class MediaManagerPage extends StatelessWidget {
  const MediaManagerPage({super.key, required this.store});
  final LocalStore store;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة الوسائط والأكواد')),
    body: ListView(padding: const EdgeInsets.all(20), children: [
      const GlassCard(child: Padding(padding: EdgeInsets.all(14), child: Text('اختر منتجًا لتحرير الصورة والفيديو والبيانات الرقمية. تحفظ المسارات محليًا مع المنتج، بينما رفعها إلى التخزين المركزي يتم عبر مسارات Backend المحمية.'))),
      const SizedBox(height: 12),
      for (final product in store.products) Card(child: ListTile(
        leading: Icon(product.imagePath.isEmpty ? Icons.image_not_supported : Icons.image, color: royalPurple),
        title: Text(product.name),
        subtitle: Text('${product.imagePath.isEmpty ? 'لا توجد صورة' : 'صورة محفوظة'} • ${product.videoPath.isEmpty ? 'لا يوجد فيديو' : 'فيديو محفوظ'}'),
        trailing: IconButton(icon: const Icon(Icons.edit), onPressed: () => showDialog(context: context, builder: (_) => ProductEditor(store: store, product: product))),
      )),
    ]),
  );
}

class ProductEditor extends StatefulWidget {
  const ProductEditor({super.key, required this.store, this.product});
  final LocalStore store;
  final Product? product;
  @override
  State<ProductEditor> createState() => _ProductEditorState();
}

class _ProductEditorState extends State<ProductEditor> {
  late final name = TextEditingController(text: widget.product?.name ?? '');
  late final description =
      TextEditingController(text: widget.product?.description ?? '');
  late final price =
      TextEditingController(text: widget.product?.price.toString() ?? '0');
  late final category =
      TextEditingController(text: widget.product?.category ?? 'رقمي');
  late final stock =
      TextEditingController(text: widget.product?.stock.toString() ?? '0');
  late final ipaBundleId = TextEditingController(text: widget.product?.ipaBundleId ?? '');
  late final ipaVersion = TextEditingController(text: widget.product?.ipaVersion ?? '');
  late final ipaDownloadUrl = TextEditingController(text: widget.product?.ipaDownloadUrl ?? '');
  late String ipaStatus = widget.product?.ipaStatus ?? 'غير موقع';
  late String imagePath = widget.product?.imagePath ?? '';
  late String videoPath = widget.product?.videoPath ?? '';
  late bool published = widget.product?.published ?? true;
  @override
  Widget build(BuildContext context) => AlertDialog(
          title: Text(widget.product == null ? 'إضافة منتج' : 'تعديل منتج'),
          content: SingleChildScrollView(
              child: Column(children: [
            TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'الاسم')),
            TextField(
                controller: description,
                decoration: const InputDecoration(labelText: 'الوصف')),
            TextField(
                controller: price,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'السعر')),
            TextField(
                controller: category,
                decoration: const InputDecoration(labelText: 'التصنيف')),
            TextField(
                controller: stock,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'المخزون')),
            const Divider(),
            const Align(alignment: Alignment.centerRight, child: Text('بيانات MOSTASH SIGNER')),
            TextField(controller: ipaBundleId, decoration: const InputDecoration(labelText: 'Bundle ID للتطبيق')),
            TextField(controller: ipaVersion, decoration: const InputDecoration(labelText: 'إصدار IPA')),
            TextField(controller: ipaDownloadUrl, decoration: const InputDecoration(labelText: 'رابط تنزيل IPA المصادق عليه')),
            DropdownButtonFormField<String>(value: ipaStatus, decoration: const InputDecoration(labelText: 'حالة التطبيق'), items: const [
              DropdownMenuItem(value: 'غير موقع', child: Text('غير موقع')),
              DropdownMenuItem(value: 'جاهز للتثبيت', child: Text('جاهز للتثبيت')),
              DropdownMenuItem(value: 'مثبت', child: Text('مثبت')),
              DropdownMenuItem(value: 'يحتاج تجديد', child: Text('يحتاج تجديد')),
              DropdownMenuItem(value: 'منتهي', child: Text('منتهي')),
            ], onChanged: (value) => setState(() => ipaStatus = value ?? 'غير موقع')),
            SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('نشر المنتج للعملاء'),
                value: published,
                onChanged: (value) => setState(() => published = value)),
            const SizedBox(height: 12),
            OutlinedButton.icon(
                onPressed: () async {
                  try {
                    final file = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 90);
                    if (file != null && mounted) setState(() => imagePath = file.path);
                  } catch (error) {
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر اختيار الصورة: $error')));
                  }
                },
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(imagePath.isEmpty ? 'اختيار صورة من الألبوم' : 'تم اختيار الصورة')),
            OutlinedButton.icon(
                onPressed: () async {
                  try {
                    final result = await FilePicker.platform.pickFiles(type: FileType.video, withData: false);
                    final file = result?.files.single;
                    if (file?.path != null && file!.size <= 500 * 1024 * 1024 && mounted) setState(() => videoPath = file.path!);
                    else if (file != null && mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('الفيديو أكبر من 500 ميجابايت')));
                  } catch (error) {
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر اختيار الفيديو: $error')));
                  }
                },
                icon: const Icon(Icons.video_library_outlined),
                label: Text(videoPath.isEmpty ? 'اختيار فيديو' : 'تم اختيار الفيديو'))
          ])),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('إلغاء')),
            FilledButton(
                onPressed: () {
                  final old = widget.product;
                  final p = old ??
                      Product(
                          id: 'p-${DateTime.now().microsecondsSinceEpoch}',
                          name: '',
                          description: '',
                          price: 0,
                          category: 'عام');
                  p.name = name.text;
                  p.description = description.text;
                  p.price = double.tryParse(price.text) ?? 0;
                  p.category = category.text;
                  p.stock = int.tryParse(stock.text) ?? 0;
                  p.imagePath = imagePath;
                  p.videoPath = videoPath;
                  p.published = published;
                  p.ipaBundleId = ipaBundleId.text.trim();
                  p.ipaVersion = ipaVersion.text.trim();
                  p.ipaDownloadUrl = ipaDownloadUrl.text.trim();
                  p.ipaStatus = ipaStatus;
                  if (old == null) widget.store.products.add(p);
                  widget.store.persist();
                  widget.store.notifyListeners();
                  Navigator.pop(context);
                },
                child: const Text('حفظ'))
          ]);
}

const featureNames = [
  'البداية والشعار',
  'الرئيسية',
  'العروض',
  'المتجر',
  'التصنيفات',
  'تفاصيل المنتج',
  'معرض الصور',
  'البحث',
  'النتائج',
  'الفلاتر',
  'السلة',
  'ملخص السلة',
  'المفضلة',
  'الطلبات',
  'تفاصيل الطلب',
  'تأكيد الطلب التجريبي',
  'الحساب',
  'الملف الشخصي',
  'الإعدادات',
  'اختيار اللغة',
  'المظهر',
  'المساعدة',
  'معلومات التطبيق',
  'الخصوصية',
  'لوحة الإدارة',
  'إدارة المنتجات',
  'إضافة منتج',
  'تعديل منتج',
  'حذف منتج',
  'التصنيفات',
  'الصور',
  'الأسعار',
  'العروض',
  'المخزون',
  'إدارة الطلبات',
  'سجل النشاط',
  'الإحصائيات',
  'إعدادات المتجر',
  'النسخ الاحتياطي',
  'استعادة البيانات'
];

class FeatureHubPage extends StatelessWidget {
  const FeatureHubPage({super.key, required this.store});
  final LocalStore store;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('MOSTASH ROYAL ULTRA')),
        body: GridView.builder(
          padding: const EdgeInsets.all(20),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 230,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 1.35),
          itemCount: featureNames.length,
          itemBuilder: (_, i) => GlassCard(
              child: InkWell(
                  onTap: () => _openFeature(context, i),
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CircleAvatar(
                            backgroundColor: royalPurple.withOpacity(.18),
                            child: Icon(_iconFor(i), color: royalPurple)),
                        const SizedBox(height: 10),
                        Text('${i + 1}. ${featureNames[i]}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontWeight: FontWeight.bold))
                      ]))),
        ),
      );

  void _openFeature(BuildContext context, int i) {
    if (i == 24 || i == 25 || i == 26 || i == 27 || i == 28 || i == 34) {
      Navigator.push(
          context, MaterialPageRoute(builder: (_) => AdminPage(store: store)));
    } else if (i == 10 || i == 11) {
      Navigator.push(
          context, MaterialPageRoute(builder: (_) => CartPage(store: store)));
    } else if (i == 13 || i == 14) {
      Navigator.push(
          context, MaterialPageRoute(builder: (_) => OrdersPage(store: store)));
    } else {
      Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) =>
                  FeatureDetailPage(title: featureNames[i], store: store)));
    }
  }

  IconData _iconFor(int index) => [
        Icons.auto_awesome,
        Icons.home,
        Icons.local_offer,
        Icons.storefront,
        Icons.category,
        Icons.info_outline,
        Icons.photo_library,
        Icons.search,
        Icons.list_alt,
        Icons.tune,
        Icons.shopping_bag,
        Icons.receipt,
        Icons.favorite,
        Icons.receipt_long,
        Icons.description,
        Icons.check_circle,
        Icons.person,
        Icons.badge,
        Icons.settings,
        Icons.language,
        Icons.palette,
        Icons.help,
        Icons.info,
        Icons.privacy_tip,
        Icons.admin_panel_settings,
        Icons.inventory,
        Icons.add_box,
        Icons.edit,
        Icons.delete,
        Icons.category,
        Icons.image,
        Icons.sell,
        Icons.local_offer,
        Icons.warehouse,
        Icons.assignment,
        Icons.history,
        Icons.analytics,
        Icons.store,
        Icons.backup,
        Icons.restore
      ].elementAt(index);
}

class FeatureDetailPage extends StatelessWidget {
  const FeatureDetailPage(
      {super.key, required this.title, required this.store});
  final String title;
  final LocalStore store;
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        GlassCard(
            child: Column(children: [
          const Icon(Icons.auto_awesome, size: 64, color: royalPurple),
          const SizedBox(height: 16),
          Text(title,
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          const Text(
              'هذه الواجهة تعمل محليًا داخل MOSTASH ROYAL ULTRA، وتستخدم بيانات الجهاز دون اتصال خارجي.'),
          const SizedBox(height: 18),
          OutlinedButton.icon(
              onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('تم حفظ الإجراء محليًا'))),
              icon: const Icon(Icons.check),
              label: const Text('تنفيذ محلي'))
        ]))
      ]));
}

class GlassCard extends StatelessWidget {
  const GlassCard(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(20)});
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Container(
      padding: padding,
      decoration: BoxDecoration(
          color: royalCard.withOpacity(.9),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: royalPurple.withOpacity(.24)),
          boxShadow: [
            BoxShadow(
                color: royalPurple.withOpacity(.12),
                blurRadius: 24,
                spreadRadius: 1)
          ]),
      child: child);
}
