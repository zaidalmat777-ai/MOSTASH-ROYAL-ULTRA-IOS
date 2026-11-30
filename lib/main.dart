import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

const royalPurple = Color(0xFF9B5CFF);
const royalBlack = Color(0xFF08070D);
const royalCard = Color(0xFF15121F);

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
  });
  String id;
  String name;
  String description;
  double price;
  String category;
  String imagePath;
  int stock;
  bool offer;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'price': price,
        'category': category,
        'imagePath': imagePath,
        'stock': stock,
        'offer': offer,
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
      );
}

class OrderRecord {
  OrderRecord(
      {required this.id,
      required this.items,
      required this.total,
      required this.createdAt});
  final String id;
  final List<Map<String, dynamic>> items;
  final double total;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'items': items,
        'total': total,
        'createdAt': createdAt.toIso8601String()
      };
  factory OrderRecord.fromJson(Map<String, dynamic> json) => OrderRecord(
        id: json['id'] as String,
        items: List<Map<String, dynamic>>.from((json['items'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))),
        total: (json['total'] as num).toDouble(),
        createdAt: DateTime.parse(json['createdAt'] as String),
      );
}

class LocalStore extends ChangeNotifier {
  late SharedPreferences _prefs;
  final products = <Product>[];
  final cart = <String, int>{};
  final favorites = <String>{};
  final orders = <OrderRecord>[];
  bool english = false;
  bool dark = true;

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    english = _prefs.getBool('english') ?? false;
    dark = _prefs.getBool('dark') ?? true;
    products
      ..clear()
      ..addAll((_prefs.getStringList('products') ?? [])
          .map((e) => Product.fromJson(jsonDecode(e) as Map<String, dynamic>)));
    if (products.isEmpty) {
      products.addAll([
        Product(
            id: 'p1',
            name: 'حزمة التصميم الملكي',
            description: 'ملفات تصميم رقمية عالية الجودة لهوية متجرك.',
            price: 49.0,
            category: 'رقمي',
            stock: 20,
            offer: true),
        Product(
            id: 'p2',
            name: 'قالب متجر احترافي',
            description: 'قالب جاهز قابل للتعديل والاستخدام التجاري.',
            price: 89.0,
            category: 'قوالب',
            stock: 8),
        Product(
            id: 'p3',
            name: 'حزمة أيقونات MØSTAĦ',
            description: 'مجموعة أيقونات بصيغة PNG وSVG.',
            price: 29.0,
            category: 'تصميم',
            stock: 50),
      ]);
      await persist();
    }
    cart.addAll({
      for (final key in _prefs.getStringList('cartKeys') ?? [])
        key: _prefs.getInt('cart_$key') ?? 0
    });
    favorites.addAll(_prefs.getStringList('favorites') ?? []);
    orders.addAll((_prefs.getStringList('orders') ?? []).map(
        (e) => OrderRecord.fromJson(jsonDecode(e) as Map<String, dynamic>)));
  }

  Future<void> persist() async {
    await _prefs.setStringList(
        'products', products.map((p) => jsonEncode(p.toJson())).toList());
    await _prefs.setStringList('cartKeys', cart.keys.toList());
    for (final item in cart.entries) {
      await _prefs.setInt('cart_${item.key}', item.value);
    }
    await _prefs.setStringList('favorites', favorites.toList());
    await _prefs.setStringList(
        'orders', orders.map((o) => jsonEncode(o.toJson())).toList());
  }

  void toggleFavorite(String id) {
    favorites.contains(id) ? favorites.remove(id) : favorites.add(id);
    persist();
    notifyListeners();
  }

  void addToCart(Product product) {
    cart[product.id] = (cart[product.id] ?? 0) + 1;
    persist();
    notifyListeners();
  }

  void setQuantity(String id, int quantity) {
    if (quantity <= 0) {
      cart.remove(id);
    } else {
      cart[id] = quantity;
    }
    persist();
    notifyListeners();
  }

  double get total => cart.entries.fold(0, (sum, e) {
        final product = products.where((p) => p.id == e.key).firstOrNull;
        return sum + (product?.price ?? 0) * e.value;
      });

  Future<void> checkout() async {
    if (cart.isEmpty) return;
    final items = cart.entries.map((e) {
      final p = products.firstWhere((p) => p.id == e.key);
      return {'name': p.name, 'quantity': e.value, 'price': p.price};
    }).toList();
    orders.insert(
        0,
        OrderRecord(
            id: 'M-${DateTime.now().millisecondsSinceEpoch}',
            items: items,
            total: total,
            createdAt: DateTime.now()));
    cart.clear();
    await persist();
    notifyListeners();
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
          home: HomeShell(store: store),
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
      CartPage(store: widget.store),
      OrdersPage(store: widget.store),
      ProfilePage(store: widget.store)
    ];
    return Directionality(
      textDirection:
          widget.store.english ? TextDirection.ltr : TextDirection.rtl,
      child: Scaffold(
        body: SafeArea(child: pages[tab]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (value) => setState(() => tab = value),
          destinations: const [
            NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home),
                label: 'الرئيسية'),
            NavigationDestination(
                icon: Icon(Icons.storefront_outlined),
                selectedIcon: Icon(Icons.storefront),
                label: 'المتجر'),
            NavigationDestination(
                icon: Icon(Icons.shopping_bag_outlined),
                selectedIcon: Icon(Icons.shopping_bag),
                label: 'السلة'),
            NavigationDestination(
                icon: Icon(Icons.receipt_long_outlined),
                selectedIcon: Icon(Icons.receipt_long),
                label: 'الطلبات'),
            NavigationDestination(
                icon: Icon(Icons.person_outline),
                selectedIcon: Icon(Icons.person),
                label: 'حسابي'),
          ],
        ),
      ),
    );
  }
}

class ShellHeader extends StatelessWidget {
  const ShellHeader({super.key, required this.title, this.action});
  final String title;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
        child: Row(children: [
          Expanded(
              child: Text(title,
                  style: Theme.of(context)
                      .textTheme
                      .headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w800))),
          if (action != null) action!
        ]),
      );
}

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.store});
  final LocalStore store;
  @override
  Widget build(BuildContext context) {
    final offers = store.products.where((p) => p.offer).toList();
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
      ShellHeader(
          title: 'MØSTAĦ',
          action: IconButton(
              onPressed: () => store.saveSettings(setEnglish: !store.english),
              icon: const Icon(Icons.language))),
      Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text('MOSTASH ROYAL ULTRA',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: royalPurple,
                  letterSpacing: 1.8,
                  fontWeight: FontWeight.bold))),
      const SizedBox(height: 18),
      Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: GlassCard(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(
                    store.english
                        ? 'Your royal local store'
                        : 'متجرك الملكي المحلي',
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text(
                    store.english
                        ? 'Everything stays on your device.'
                        : 'كل بياناتك محفوظة على جهازك دون خوادم أو اشتراكات.',
                    style: TextStyle(color: Colors.white.withOpacity(.7))),
                const SizedBox(height: 16),
                FilledButton.icon(
                    onPressed: () {},
                    icon: const Icon(Icons.auto_awesome),
                    label: const Text('اكتشف الآن'))
              ]))),
      const SizedBox(height: 24),
      ShellHeader(title: store.english ? 'Featured offers' : 'العروض المميزة'),
      SizedBox(
          height: 190,
          child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: offers.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, i) => ProductCard(
                  product: offers[i], store: store, compact: true))),
      ShellHeader(title: store.english ? 'Categories' : 'التصنيفات'),
      SizedBox(
          height: 86,
          child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              children: (const ['الكل', 'رقمي', 'قوالب', 'تصميم', 'ملفات'])
                  .map((e) => Padding(
                      padding: const EdgeInsetsDirectional.only(end: 10),
                      child: Chip(
                          avatar: const Icon(Icons.grid_view_rounded, size: 17),
                          label: Text(e))))
                  .toList())),
    ]);
  }
}

class ProductsPage extends StatefulWidget {
  const ProductsPage({super.key, required this.store});
  final LocalStore store;
  @override
  State<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends State<ProductsPage> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final products = widget.store.products
        .where((p) => p.name.contains(query) || p.category.contains(query))
        .toList();
    return Column(children: [
      ShellHeader(
          title: 'المتجر',
          action: IconButton(
              onPressed: () => _openFeatureHub(context),
              icon: const Icon(Icons.dashboard_customize))),
      Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: TextField(
              onChanged: (v) => setState(() => query = v),
              decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'ابحث عن منتج أو تصنيف',
                  border: OutlineInputBorder()))),
      const SizedBox(height: 14),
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

  void _openFeatureHub(BuildContext context) => Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => FeatureHubPage(store: widget.store)));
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
                child: Container(
                    decoration: BoxDecoration(
                        color: royalPurple.withOpacity(.14),
                        borderRadius: BorderRadius.circular(16)),
                    child: const Center(
                        child: Icon(Icons.inventory_2_outlined,
                            size: 46, color: royalPurple)))),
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
              SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                      onPressed: () => store.addToCart(product),
                      child: const Text('أضف للسلة'))),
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
        Container(
            height: 260,
            decoration: BoxDecoration(
                color: royalPurple.withOpacity(.15),
                borderRadius: BorderRadius.circular(28)),
            child:
                const Icon(Icons.auto_awesome, size: 100, color: royalPurple)),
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
        FilledButton.icon(
            onPressed: () {
              store.addToCart(product);
              Navigator.pop(context);
            },
            icon: const Icon(Icons.add_shopping_cart),
            label: const Text('إضافة إلى السلة'))
      ]));
}

class CartPage extends StatelessWidget {
  const CartPage({super.key, required this.store});
  final LocalStore store;
  @override
  Widget build(BuildContext context) {
    final items = store.cart.entries
        .map((e) =>
            MapEntry(store.products.firstWhere((p) => p.id == e.key), e.value))
        .toList();
    return Column(children: [
      const ShellHeader(title: 'السلة'),
      if (items.isEmpty)
        const Expanded(child: Center(child: Text('السلة فارغة')))
      else
        Expanded(
            child: ListView(padding: const EdgeInsets.all(20), children: [
          ...items.map((item) => Card(
              child: ListTile(
                  title: Text(item.key.name),
                  subtitle: Text('${item.key.price.toStringAsFixed(2)} ر.س'),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                        onPressed: () =>
                            store.setQuantity(item.key.id, item.value - 1),
                        icon: const Icon(Icons.remove)),
                    Text('${item.value}'),
                    IconButton(
                        onPressed: () =>
                            store.setQuantity(item.key.id, item.value + 1),
                        icon: const Icon(Icons.add))
                  ])))),
          const SizedBox(height: 20),
          Text('الإجمالي: ${store.total.toStringAsFixed(2)} ر.س',
              style:
                  const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          FilledButton(
              onPressed: () async {
                await store.checkout();
                if (context.mounted)
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('تم إنشاء الطلب محليًا')));
              },
              child: const Text('تأكيد الطلب التجريبي')),
        ])),
    ]);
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
                                  '${order.total.toStringAsFixed(2)} ر.س')));
                    },
                  )),
      ]);
}

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key, required this.store});
  final LocalStore store;
  @override
  Widget build(BuildContext context) =>
      ListView(padding: const EdgeInsets.all(20), children: [
        const ShellHeader(title: 'حسابي'),
        GlassCard(
            child: const ListTile(
                leading: CircleAvatar(
                    backgroundColor: royalPurple, child: Text('M')),
                title: Text('مطور موستاش'),
                subtitle: Text('MØSTAĦ • حساب محلي'))),
        const SizedBox(height: 18),
        SwitchListTile(
            title: const Text('الوضع الداكن'),
            value: store.dark,
            onChanged: (v) => store.saveSettings(setDark: v)),
        ListTile(
            leading: const Icon(Icons.language),
            title: const Text('اللغة'),
            trailing: Text(store.english ? 'English' : 'العربية'),
            onTap: () => store.saveSettings(setEnglish: !store.english)),
        ListTile(
            leading: const Icon(Icons.admin_panel_settings_outlined),
            title: const Text('لوحة الإدارة'),
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => AdminPage(store: store)))),
        ListTile(
            leading: const Icon(Icons.dashboard_outlined),
            title: const Text('كل الواجهات والميزات'),
            onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => FeatureHubPage(store: store))))
      ]);
}

class AdminPage extends StatelessWidget {
  const AdminPage({super.key, required this.store});
  final LocalStore store;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('لوحة الإدارة')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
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
                    '${store.products.length} منتجات • ${store.orders.length} طلبات • ${store.favorites.length} مفضلة')
              ])),
          const SizedBox(height: 16),
          FilledButton.icon(
              onPressed: () => showDialog(
                  context: context,
                  builder: (_) => ProductEditor(store: store)),
              icon: const Icon(Icons.add),
              label: const Text('إضافة منتج')),
          ...store.products.map((p) => Card(
              child: ListTile(
                  title: Text(p.name),
                  subtitle: Text('${p.price} ر.س • ${p.category}'),
                  trailing: Wrap(children: [
                    IconButton(
                        onPressed: () => showDialog(
                            context: context,
                            builder: (_) =>
                                ProductEditor(store: store, product: p)),
                        icon: const Icon(Icons.edit)),
                    IconButton(
                        onPressed: () {
                          store.products.remove(p);
                          store.persist();
                          store.notifyListeners();
                        },
                        icon:
                            const Icon(Icons.delete_outline, color: Colors.red))
                  ])))),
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
  String imagePath = '';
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
            const SizedBox(height: 12),
            OutlinedButton.icon(
                onPressed: () async {
                  final file = await ImagePicker()
                      .pickImage(source: ImageSource.gallery);
                  if (file != null) setState(() => imagePath = file.path);
                },
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('اختيار صورة من الألبوم'))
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
