import 'package:flutter_test/flutter_test.dart';
import 'package:mostash_royal_ultra/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('product serialization keeps local store data', () {
    final product = Product(
      id: 'test-1',
      name: 'منتج محلي',
      description: 'اختبار',
      price: 12.5,
      category: 'رقمي',
      stock: 4,
    );
    final restored = Product.fromJson(product.toJson());
    expect(restored.id, 'test-1');
    expect(restored.name, 'منتج محلي');
    expect(restored.price, 12.5);
    expect(restored.stock, 4);
  });

  test('order serialization keeps purchase details and status', () {
    final order = OrderRecord(
      id: 'M-test',
      items: [
        {'productId': 'p1', 'name': 'منتج', 'quantity': 2, 'price': 15.0}
      ],
      total: 30.0,
      createdAt: DateTime.utc(2026, 1, 1),
      status: 'بانتظار الدفع',
      paymentMethod: 'تحويل يدوي',
    );
    final restored = OrderRecord.fromJson(order.toJson());
    expect(restored.id, 'M-test');
    expect(restored.items.single['price'], 15.0);
    expect(restored.status, 'بانتظار الدفع');
    expect(restored.paymentMethod, 'تحويل يدوي');
  });

  test('local demo account hashes password and restores the signed-in session', () async {
    SharedPreferences.setMockInitialValues({});
    final store = LocalStore();
    await store.load();
    final error = await store.registerLocalAccount(
      name: 'عميل تجريبي',
      username: 'royal-user',
      email: 'royal@example.test',
      password: 'local-pass-123',
    );
    expect(error, isNull);
    expect(store.currentAccount?.email, 'royal@example.test');
    expect(store.currentAccount?.passwordDigest, isNot('local-pass-123'));

    await store.logoutLocal();
    expect(store.currentAccount, isNull);
    expect(await store.loginLocal('royal-user', 'incorrect'), isNotNull);
    expect(await store.loginLocal('royal@example.test', 'local-pass-123'), isNull);

    final restored = LocalStore();
    await restored.load();
    expect(restored.currentAccount?.username, 'royal-user');
  });

  test('profile edits persist and reject a duplicate username', () async {
    SharedPreferences.setMockInitialValues({});
    final store = LocalStore();
    await store.load();
    await store.registerLocalAccount(
      name: 'عميل أول',
      username: 'first-user',
      email: 'first@example.test',
      password: 'local-pass-123',
    );
    expect(await store.updateCurrentProfile(name: 'الاسم الجديد', username: 'first-user'), isNull);
    expect(store.currentAccount?.name, 'الاسم الجديد');
    await store.logoutLocal();
    await store.registerLocalAccount(
      name: 'عميل ثانٍ',
      username: 'second-user',
      email: 'second@example.test',
      password: 'local-pass-456',
    );
    await store.logoutLocal();
    await store.loginLocal('first-user', 'local-pass-123');
    expect(await store.updateCurrentProfile(name: 'محاولة', username: 'second-user'), isNotNull);

    final restored = LocalStore();
    await restored.load();
    expect(restored.currentAccount?.name, 'الاسم الجديد');
  });

  test('favorites and cart are isolated by local account and restored after login', () async {
    SharedPreferences.setMockInitialValues({});
    final store = LocalStore();
    await store.load();
    await store.registerLocalAccount(
      name: 'العميل أ',
      username: 'customer-a',
      email: 'customer-a@example.test',
      password: 'local-pass-123',
    );
    final product = Product(
      id: 'private-product',
      name: 'منتج محلي',
      description: 'اختبار العزل',
      price: 10,
      category: 'تطبيقات',
      stock: 4,
    );
    store.products.add(product);
    store.toggleFavorite(product.id);
    expect(store.addToCart(product), isTrue);
    await store.persist();
    await store.logoutLocal();

    await store.registerLocalAccount(
      name: 'العميل ب',
      username: 'customer-b',
      email: 'customer-b@example.test',
      password: 'local-pass-456',
    );
    expect(store.favorites, isEmpty);
    expect(store.cart, isEmpty);
    await store.logoutLocal();
    expect(await store.loginLocal('customer-a', 'local-pass-123'), isNull);
    expect(store.favorites, contains(product.id));
    expect(store.cart[product.id], 1);
  });

  test('legacy notification strings migrate and read-all clears unread count', () async {
    SharedPreferences.setMockInitialValues({
      'notifications': ['تم قبول الطلب M-legacy'],
    });
    final store = LocalStore();
    await store.load();
    expect(store.unreadNotificationCount, 1);
    await store.markAllNotificationsRead();
    expect(store.unreadNotificationCount, 0);

    final restored = LocalStore();
    await restored.load();
    expect(restored.notifications.single.message, 'تم قبول الطلب M-legacy');
    expect(restored.unreadNotificationCount, 0);
  });

  test('the requested feature hub contains 40 interfaces', () {
    expect(featureNames, hasLength(40));
    expect(featureNames.first, 'البداية والشعار');
    expect(featureNames.last, 'استعادة البيانات');
  });
}
