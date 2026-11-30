import 'package:flutter_test/flutter_test.dart';
import 'package:mostash_royal_ultra/main.dart';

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

  test('the requested feature hub contains 40 interfaces', () {
    expect(featureNames, hasLength(40));
    expect(featureNames.first, 'البداية والشعار');
    expect(featureNames.last, 'استعادة البيانات');
  });
}
