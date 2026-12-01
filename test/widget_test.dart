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
