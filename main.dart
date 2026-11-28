import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

void main() => runApp(const BillBookApp());

class BillBookApp extends StatelessWidget {
  const BillBookApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BillBook',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF5B45D6),
        scaffoldBackgroundColor: const Color(0xFFF6F5FB),
        appBarTheme: const AppBarTheme(centerTitle: false),
      ),
      home: const HomePage(),
    );
  }
}

class Product {
  String id;
  String name;
  double price;
  String unit;
  String? imagePath;
  Product({required this.id, required this.name, required this.price,
    this.unit = 'Pcs', this.imagePath});

  Map<String, dynamic> toJson() => {
    'id': id, 'name': name, 'price': price, 'unit': unit, 'imagePath': imagePath
  };
  factory Product.fromJson(Map<String, dynamic> j) => Product(
    id: j['id'], name: j['name'], price: (j['price'] as num).toDouble(),
    unit: j['unit'] ?? 'Pcs', imagePath: j['imagePath']);
}

class BillLine {
  Product product;
  int qty;
  BillLine(this.product, this.qty);
  double get total => product.price * qty;
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int tab = 0;
  List<Product> products = [];
  final Map<String, int> cart = {};
  final picker = ImagePicker();
  bool loading = true;

  Future<Directory> get _dir async => getApplicationDocumentsDirectory();
  Future<File> get _dataFile async => File('${(await _dir).path}/billbook_data.json');
  String money(num n) => '₹${n.toStringAsFixed(n % 1 == 0 ? 0 : 2)}';

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final f = await _dataFile;
      if (await f.exists()) {
        final data = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        products = (data['products'] as List? ?? [])
            .map((e) => Product.fromJson(Map<String, dynamic>.from(e))).toList();
      }
    } catch (_) {}
    if (mounted) setState(() => loading = false);
  }

  Future<void> _save() async {
    final f = await _dataFile;
    await f.writeAsString(jsonEncode({'products': products.map((e) => e.toJson()).toList()}));
  }

  Future<String?> _pickImage() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(child: Wrap(children: [
        ListTile(leading: const Icon(Icons.camera_alt), title: const Text('Camera'),
          onTap: () => Navigator.pop(ctx, ImageSource.camera)),
        ListTile(leading: const Icon(Icons.photo_library), title: const Text('Gallery'),
          onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
      ])));
    if (source == null) return null;
    final x = await picker.pickImage(source: source, imageQuality: 85);
    if (x == null) return null;
    final dir = Directory('${(await _dir).path}/product_photos');
    await dir.create(recursive: true);
    final target = '${dir.path}/${DateTime.now().microsecondsSinceEpoch}_${x.name}';
    return (await File(x.path).copy(target)).path;
  }

  Future<void> _addProduct([Product? existing]) async {
    final name = TextEditingController(text: existing?.name ?? '');
    final price = TextEditingController(text: existing?.price.toString() ?? '');
    final unit = TextEditingController(text: existing?.unit ?? 'Pcs');
    String? image = existing?.imagePath;
    final result = await showDialog<bool>(context: context, builder: (ctx) =>
      StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
        title: Text(existing == null ? 'Add item' : 'Edit item'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          GestureDetector(
            onTap: () async { final p = await _pickImage(); if (p != null) refresh(() => image = p); },
            child: Container(height: 110, width: 110, decoration: BoxDecoration(
              color: Colors.deepPurple.withOpacity(.08), borderRadius: BorderRadius.circular(16)),
              child: image != null && File(image!).existsSync()
                ? ClipRRect(borderRadius: BorderRadius.circular(16), child: Image.file(File(image!), fit: BoxFit.cover))
                : const Icon(Icons.add_a_photo, size: 34)),
          ),
          const SizedBox(height: 8),
          const Text('Tap to add photo from Camera or Gallery'),
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Item name')),
          TextField(controller: price, keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Rate (₹)')),
          TextField(controller: unit, decoration: const InputDecoration(labelText: 'Unit (Pcs, Kg, Box...)')),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ])));
    if (result == true && name.text.trim().isNotEmpty && (double.tryParse(price.text) ?? -1) >= 0) {
      setState(() {
        if (existing == null) {
          products.add(Product(id: DateTime.now().microsecondsSinceEpoch.toString(),
            name: name.text.trim(), price: double.parse(price.text), unit: unit.text.trim().isEmpty ? 'Pcs' : unit.text.trim(), imagePath: image));
        } else {
          existing.name = name.text.trim(); existing.price = double.parse(price.text);
          existing.unit = unit.text.trim().isEmpty ? 'Pcs' : unit.text.trim(); existing.imagePath = image;
        }
      });
      await _save();
    }
    name.dispose(); price.dispose(); unit.dispose();
  }

  void _addToCart(Product p) => setState(() => cart[p.id] = (cart[p.id] ?? 0) + 1);
  double get total => cart.entries.fold(0.0, (sum, entry) {
    final matches = products.where((p) => p.id == entry.key);
    if (matches.isEmpty) return sum;
    return sum + matches.first.price * entry.value;
  });

  Future<void> _shareBill() async {
    final lines = cart.entries.map((e) {
      final p = products.firstWhere((p) => p.id == e.key);
      return BillLine(p, e.value);
    }).toList();
    if (lines.isEmpty) return;
    final doc = pw.Document();
    doc.addPage(pw.Page(pageFormat: PdfPageFormat.a4, build: (_) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Center(child: pw.Text('BillBook', style: pw.TextStyle(fontSize: 25, fontWeight: pw.FontWeight.bold))),
        pw.SizedBox(height: 8),
        pw.Text('Bill date: ${DateFormat('dd-MM-yyyy  hh:mm a').format(DateTime.now())}'),
        pw.SizedBox(height: 18),
        pw.Table.fromTextArray(headers: ['Item', 'Qty', 'Rate', 'Amount'],
          data: lines.map((l) => [l.product.name, '${l.qty} ${l.product.unit}', money(l.product.price), money(l.total)]).toList()),
        pw.SizedBox(height: 16),
        pw.Align(alignment: pw.Alignment.centerRight, child: pw.Text('Grand Total: ${money(total)}',
          style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold))),
        pw.Spacer(), pw.Center(child: pw.Text('Thank you!')),
      ])));
    final bytes = await doc.save();
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/BillBook_${DateTime.now().millisecondsSinceEpoch}.pdf');
    await file.writeAsBytes(bytes);
    await Share.shareXFiles([XFile(file.path)], text: 'BillBook invoice');
  }

  Future<void> _backup() async {
    final dir = await _dir;
    final encoder = ZipFileEncoder();
    final out = '${(await getTemporaryDirectory()).path}/BillBook_Backup.zip';
    encoder.create(out);
    final data = await _dataFile;
    if (await data.exists()) encoder.addFile(data, 'billbook_data.json');
    final photos = Directory('${dir.path}/product_photos');
    if (await photos.exists()) encoder.addDirectory(photos, includeDirName: false);
    encoder.close();
    await Share.shareXFiles([XFile(out)], text: 'BillBook full backup including product photos');
  }

  Future<void> _restore() async {
    final picked = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['zip']);
    if (picked == null || picked.files.single.path == null) return;
    try {
      final archive = ZipDecoder().decodeBytes(await File(picked.files.single.path!).readAsBytes());
      final dir = await _dir;
      for (final item in archive) {
        if (!item.isFile) continue;
        final name = item.name.replaceAll('\\', '/');
        if (name.contains('..')) continue;
        final outPath = name == 'billbook_data.json'
          ? '${dir.path}/billbook_data.json' : '${dir.path}/product_photos/${name.split('/').last}';
        final out = File(outPath);
        await out.parent.create(recursive: true);
        await out.writeAsBytes(item.content as List<int>);
      }
      products.clear(); cart.clear(); await _load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Backup restored')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Restore failed: $e')));
    }
  }

  Widget _productTile(Product p) => Card(child: ListTile(
    leading: p.imagePath != null && File(p.imagePath!).existsSync()
      ? ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.file(File(p.imagePath!), width: 52, height: 52, fit: BoxFit.cover))
      : const CircleAvatar(child: Icon(Icons.inventory_2)),
    title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
    subtitle: Text('${money(p.price)} / ${p.unit}'),
    onTap: () => showDialog(context: context, builder: (_) => AlertDialog(
      title: Text(p.name),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        if (p.imagePath != null && File(p.imagePath!).existsSync())
          Image.file(File(p.imagePath!), height: 180, fit: BoxFit.contain)
        else const Icon(Icons.inventory_2, size: 80),
        const SizedBox(height: 10), Text('Rate: ${money(p.price)} per ${p.unit}')
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
        TextButton(onPressed: () { Navigator.pop(context); _addProduct(p); }, child: const Text('Edit'))],
    )),
    trailing: IconButton(icon: const Icon(Icons.add_shopping_cart), onPressed: () => _addToCart(p)),
  ));

  Widget _inventory() => Column(children: [
    Padding(padding: const EdgeInsets.all(16), child: Row(children: [
      Expanded(child: Text('${products.length} items', style: Theme.of(context).textTheme.titleMedium)),
      FilledButton.icon(onPressed: () => _addProduct(), icon: const Icon(Icons.add), label: const Text('Add item'))
    ])),
    Expanded(child: products.isEmpty ? const Center(child: Text('No items yet. Tap Add item to start.'))
      : ListView.builder(padding: const EdgeInsets.symmetric(horizontal: 12), itemCount: products.length,
        itemBuilder: (_, i) => _productTile(products[i]))),
  ]);

  Widget _billing() => Column(children: [
    Padding(padding: const EdgeInsets.all(16), child: Row(children: [
      Expanded(child: Text('Select items', style: Theme.of(context).textTheme.titleMedium)),
      TextButton(onPressed: () => setState(cart.clear), child: const Text('Clear bill'))
    ])),
    Expanded(child: products.isEmpty ? const Center(child: Text('Add items in Items tab first.'))
      : ListView(children: products.map((p) => _productTile(p)).toList())),
    Container(padding: const EdgeInsets.all(16), color: Colors.white, child: Column(children: [
      ...cart.entries.map((e) {
        final p = products.firstWhere((p) => p.id == e.key);
        return Row(children: [
          Expanded(child: Text(p.name)),
          IconButton(onPressed: () => setState(() { if (e.value <= 1) { cart.remove(e.key); } else { cart[e.key] = e.value - 1; } }), icon: const Icon(Icons.remove_circle_outline)),
          Text('${e.value}'),
          IconButton(onPressed: () => setState(() => cart[e.key] = e.value + 1), icon: const Icon(Icons.add_circle_outline)),
          SizedBox(width: 70, child: Text(money(p.price * e.value), textAlign: TextAlign.end)),
        ]);
      }),
      const Divider(),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        const Text('Grand Total', style: TextStyle(fontWeight: FontWeight.bold)),
        Text(money(total), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold))
      ]),
      const SizedBox(height: 10),
      SizedBox(width: double.infinity, child: FilledButton.icon(
        onPressed: cart.isEmpty ? null : _shareBill, icon: const Icon(Icons.picture_as_pdf), label: const Text('Share PDF Bill')))
    ]))
  ]);

  Widget _tools() => ListView(padding: const EdgeInsets.all(16), children: [
    Card(child: ListTile(leading: const Icon(Icons.backup), title: const Text('Backup data + photos'),
      subtitle: const Text('Create a ZIP backup and share/save it'), onTap: _backup)),
    Card(child: ListTile(leading: const Icon(Icons.restore), title: const Text('Restore backup'),
      subtitle: const Text('Restore from a BillBook ZIP backup'), onTap: _restore)),
    const Card(child: Padding(padding: EdgeInsets.all(16), child: Text(
      'Data is stored on this phone. Keep ZIP backups in a safe place. Automatic WhatsApp reminders need WhatsApp Business Platform/API setup and are not enabled in this starter version.'))),
  ]);

  @override
  Widget build(BuildContext context) {
    if (loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final pages = [_billing(), _inventory(), _tools()];
    return Scaffold(
      appBar: AppBar(title: const Text('BillBook', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [IconButton(tooltip: 'Backup', onPressed: _backup, icon: const Icon(Icons.cloud_upload_outlined))]),
      body: pages[tab],
      bottomNavigationBar: NavigationBar(selectedIndex: tab, onDestinationSelected: (v) => setState(() => tab = v),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.receipt_long), label: 'Billing'),
          NavigationDestination(icon: Icon(Icons.inventory_2), label: 'Items'),
          NavigationDestination(icon: Icon(Icons.settings_backup_restore), label: 'Backup'),
        ]),
    );
  }
}
