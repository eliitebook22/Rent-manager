import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

void main() {
  runApp(const RentManagerApp());
}

class RentManagerApp extends StatelessWidget {
  const RentManagerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Rent Manager',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1E293B)),
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF5F7FA),
      ),
      home: const RentHomeScreen(),
    );
  }
}

class RentalUnit {
  final int id;
  String propertyName;
  String unitNumber;
  String tenantName;
  String phone;
  double rentAmount;
  double previousDue;
  double amountPaid;

  RentalUnit({
    required this.id,
    required this.propertyName,
    required this.unitNumber,
    required this.tenantName,
    required this.phone,
    required this.rentAmount,
    this.previousDue = 0.0,
    this.amountPaid = 0.0,
  });

  double get totalPayable => rentAmount + previousDue;
  double get dueAmount => (totalPayable - amountPaid).clamp(0.0, double.infinity);
  bool get isFullyPaid => totalPayable > 0 && amountPaid >= totalPayable;
  bool get isPartiallyPaid => amountPaid > 0 && amountPaid < totalPayable;

  Map<String, dynamic> toJson() => {
        'id': id,
        'propertyName': propertyName,
        'unitNumber': unitNumber,
        'tenantName': tenantName,
        'phone': phone,
        'rentAmount': rentAmount,
        'previousDue': previousDue,
        'amountPaid': amountPaid,
      };

  factory RentalUnit.fromJson(Map<String, dynamic> json) {
    final rent = (json['rentAmount'] as num?)?.toDouble() ?? 0.0;
    final prevDue = (json['previousDue'] as num?)?.toDouble() ?? 0.0;
    double paid = 0.0;
    if (json.containsKey('amountPaid')) {
      paid = (json['amountPaid'] as num?)?.toDouble() ?? 0.0;
    } else if (json['isPaid'] == true) {
      paid = rent + prevDue;
    }
    return RentalUnit(
      id: (json['id'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
      propertyName: json['propertyName']?.toString() ?? 'Main Property',
      unitNumber: json['unitNumber']?.toString() ?? 'Unit 1',
      tenantName: json['tenantName']?.toString() ?? 'Vacant',
      phone: json['phone']?.toString() ?? '',
      rentAmount: rent,
      previousDue: prevDue,
      amountPaid: paid,
    );
  }
}

enum StatusFilter { all, unpaid, paid }

class RentHomeScreen extends StatefulWidget {
  const RentHomeScreen({super.key});

  @override
  State<RentHomeScreen> createState() => _RentHomeScreenState();
}

class _RentHomeScreenState extends State<RentHomeScreen> {
  List<RentalUnit> _allUnits = [];
  String _selectedProperty = 'All Properties';
  String _searchQuery = '';
  StatusFilter _statusFilter = StatusFilter.all;
  bool _isBengali = false;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('units_json');
    final savedLang = prefs.getBool('is_bengali') ?? false;
    setState(() {
      _isBengali = savedLang;
      if (raw != null && raw.isNotEmpty) {
        final List<dynamic> decoded = jsonDecode(raw);
        _allUnits = decoded.map((e) => RentalUnit.fromJson(e)).toList();
      }
    });
  }

  Future<void> _saveData() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(_allUnits.map((u) => u.toJson()).toList());
    await prefs.setString('units_json', encoded);
  }

  Future<void> _toggleLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _isBengali = !_isBengali;
    });
    await prefs.setBool('is_bengali', _isBengali);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_isBengali ? 'মেসেজের ভাষা: বাংলা' : 'Message language: English'),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  String _toBengaliDigits(String input) {
    const bnDigits = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];
    return input.split('').map((ch) {
      final code = ch.codeUnitAt(0);
      if (code >= 48 && code <= 57) {
        return bnDigits[code - 48];
      }
      return ch;
    }).join();
  }

  String _getMonthYear({required bool bengali}) {
    final now = DateTime.now();
    const enMonths = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December'
    ];
    const bnMonths = [
      'জানুয়ারি', 'ফেব্রুয়ারি', 'মার্চ', 'এপ্রিল', 'মে', 'জুন',
      'জুলাই', 'আগস্ট', 'সেপ্টেম্বর', 'অক্টোবর', 'নভেম্বর', 'ডিসেম্বর'
    ];
    if (bengali) {
      return '${bnMonths[now.month - 1]} ${_toBengaliDigits(now.year.toString())}';
    }
    return '${enMonths[now.month - 1]} ${now.year}';
  }

  String _buildMessage(RentalUnit unit) {
    final rentStr = unit.rentAmount.toStringAsFixed(0);
    final prevStr = unit.previousDue.toStringAsFixed(0);
    final totalStr = unit.totalPayable.toStringAsFixed(0);
    final paidStr = unit.amountPaid.toStringAsFixed(0);
    final dueStr = unit.dueAmount.toStringAsFixed(0);

    if (_isBengali) {
      final bnMonth = _getMonthYear(bengali: true);
      final bnRent = _toBengaliDigits(rentStr);
      final bnPrev = _toBengaliDigits(prevStr);
      final bnTotal = _toBengaliDigits(totalStr);
      final bnPaid = _toBengaliDigits(paidStr);
      final bnDue = _toBengaliDigits(dueStr);
      final prevLine = unit.previousDue > 0
          ? 'পূর্বের বকেয়া: $bnPrev টাকা\nমোট প্রদেয়: $bnTotal টাকা\n'
          : '';

      if (unit.isFullyPaid) {
        return 'আসসালামু আলাইকুম ${unit.tenantName},\n'
            'বাড়ি ভাড়া পরিশোধের রসিদ\n'
            'ভবন/বাসা: ${unit.propertyName} (${unit.unitNumber})\n'
            'মাস: $bnMonth\n'
            'মাসিক ভাড়া: $bnRent টাকা\n'
            '$prevLine'
            'পরিশোধিত: $bnPaid টাকা\n'
            'অবস্থা: সম্পূর্ণ পরিশোধিত\n'
            'সময়মতো ভাড়া পরিশোধের জন্য ধন্যবাদ।';
      } else if (unit.isPartiallyPaid) {
        return 'আসসালামু আলাইকুম ${unit.tenantName},\n'
            'আংশিক ভাড়া পরিশোধ ও বকেয়া নোটিশ\n'
            'ভবন/বাসা: ${unit.propertyName} (${unit.unitNumber})\n'
            'মাস: $bnMonth\n'
            'মাসিক ভাড়া: $bnRent টাকা\n'
            '$prevLine'
            'জমা হয়েছে: $bnPaid টাকা\n'
            'অবশিষ্ট বকেয়া: $bnDue টাকা\n'
            'আংশিক ভাড়া পরিশোধের জন্য ধন্যবাদ। অনুগ্রহ করে বাকি টাকা দ্রুত পরিশোধ করবেন।';
      } else {
        return 'আসসালামু আলাইকুম ${unit.tenantName},\n'
            'মাসিক ভাড়া পরিশোধের অনুরোধ\n'
            'ভবন/বাসা: ${unit.propertyName} (${unit.unitNumber})\n'
            'মাস: $bnMonth\n'
            'মাসিক ভাড়া: $bnRent টাকা\n'
            '$prevLine'
            'মোট বকেয়া ভাড়া: $bnDue টাকা\n'
            'অনুগ্রহ করে সুবিধাজনক সময়ে চলতি মাসের ভাড়া পরিশোধ করবেন। ধন্যবাদ!';
      }
    } else {
      final enMonth = _getMonthYear(bengali: false);
      final prevLine = unit.previousDue > 0
          ? 'Previous Due: BDT $prevStr\nTotal Payable: BDT $totalStr\n'
          : '';

      if (unit.isFullyPaid) {
        return 'Assalamu Alaikum ${unit.tenantName},\n'
            'RENT PAYMENT RECEIPT\n'
            'Property: ${unit.propertyName} (${unit.unitNumber})\n'
            'Month: $enMonth\n'
            'Monthly Rent: BDT $rentStr\n'
            '$prevLine'
            'Amount Paid: BDT $paidStr\n'
            'Status: PAID IN FULL\n'
            'Thank you for your timely payment.';
      } else if (unit.isPartiallyPaid) {
        return 'Assalamu Alaikum ${unit.tenantName},\n'
            'PARTIAL PAYMENT RECEIPT & DUE NOTICE\n'
            'Property: ${unit.propertyName} (${unit.unitNumber})\n'
            'Month: $enMonth\n'
            'Monthly Rent: BDT $rentStr\n'
            '$prevLine'
            'Amount Paid: BDT $paidStr\n'
            'Remaining Due: BDT $dueStr\n'
            'Thank you for your partial payment. Please clear the remaining balance at your earliest convenience.';
      } else {
        return 'Assalamu Alaikum ${unit.tenantName},\n'
            'RENT DUE REMINDER\n'
            'Property: ${unit.propertyName} (${unit.unitNumber})\n'
            'Month: $enMonth\n'
            'Monthly Rent: BDT $rentStr\n'
            '$prevLine'
            'Total Due: BDT $dueStr\n'
            'Please arrange payment at your earliest convenience. Thank you!';
      }
    }
  }

  String _formatPhoneForWhatsApp(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.startsWith('+')) return digits.substring(1);
    if (digits.startsWith('01') && digits.length == 11) return '88$digits';
    return digits;
  }

  Future<void> _callTenant(RentalUnit unit) async {
    if (unit.phone.trim().isEmpty) {
      _showToast('No phone number saved for ${unit.tenantName}');
      return;
    }
    final uri = Uri(scheme: 'tel', path: unit.phone.trim());
    if (!await launchUrl(uri)) {
      _showToast('Could not open phone dialer');
    }
  }

  Future<void> _sendWhatsApp(RentalUnit unit) async {
    if (unit.phone.trim().isEmpty) {
      _showToast('No phone number saved for ${unit.tenantName}');
      return;
    }
    final cleanPhone = _formatPhoneForWhatsApp(unit.phone);
    final encodedText = Uri.encodeComponent(_buildMessage(unit));
    final uri = Uri.parse('https://whatsapp.com');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      _showToast('WhatsApp is not installed');
    }
  }

  Future<void> _sendSms(RentalUnit unit) async {
    if (unit.phone.trim().isEmpty) {
      _showToast('No phone number saved for ${unit.tenantName}');
      return;
    }
    final uri = Uri(
      scheme: 'sms',
      path: unit.phone.trim(),
      queryParameters: {'body': _buildMessage(unit)},
    );
    if (!await launchUrl(uri)) {
      _showToast('Could not open SMS app');
    }
  }

  Future<void> _exportBackup() async {
    if (_allUnits.isEmpty) {
      _showToast('No units to back up yet');
      return;
    }
    final jsonString = const JsonEncoder.withIndent('  ')
        .convert(_allUnits.map((u) => u.toJson()).toList());
    final bytes = Uint8List.fromList(utf8.encode(jsonString));
    final now = DateTime.now();
    final dateStr =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    final outputPath = await FilePicker.platform.saveFile(
      dialogTitle: 'Save Rent Backup',
      fileName: 'rent_backup_$dateStr.json',
      bytes: bytes,
    );
    if (outputPath != null) {
      _showToast('Backup saved successfully!');
    }
  }

  Future<void> _importBackup() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.any);
    if (result == null || result.files.single.path == null) return;

    try {
      final file = File(result.files.single.path!);
      final content = await file.readAsString();
      final List<dynamic> decoded = jsonDecode(content);
      final restored = decoded.map((e) => RentalUnit.fromJson(e)).toList();

      if (!mounted) return;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Restore Backup?'),
          content: Text('Found ${restored.length} units. This will replace your current list.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                setState(() {
                  _allUnits = restored;
                  _selectedProperty = 'All Properties';
                  _statusFilter = StatusFilter.all;
                  _searchQuery = '';
                  _searchController.clear();
                });
                _saveData();
                Navigator.pop(ctx);
                _showToast('Restored ${restored.length} units!');
              },
              child: const Text('Restore'),
            ),
          ],
        ),
      );
    } catch (e) {
      _showToast('Invalid backup file format');
    }
  }

  void _showPaymentDialog(RentalUnit unit) {
    final controller = TextEditingController(
      text: unit.dueAmount > 0 ? unit.dueAmount.toStringAsFixed(0) : '',
    );

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Payment — ${unit.unitNumber}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Monthly Rent: ${unit.rentAmount.toStringAsFixed(0)}'),
            if (unit.previousDue > 0)
              Text('Previous Due: ${unit.previousDue.toStringAsFixed(0)}'),
            Text('Already Paid: ${unit.amountPaid.toStringAsFixed(0)}'),
            Text(
              'Remaining Due: ${unit.dueAmount.toStringAsFixed(0)}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Amount to Add',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              setState(() => unit.amountPaid = 0.0);
              _saveData();
              Navigator.pop(ctx);
            },
            child: const Text('Reset 0'),
          ),
          TextButton(
            onPressed: () {
              setState(() => unit.amountPaid = unit.totalPayable);
              _saveData();
              Navigator.pop(ctx);
            },
            child: const Text('Full Paid'),
          ),
          FilledButton(
            onPressed: () {
              final added = double.tryParse(controller.text) ?? 0.0;
              setState(() {
                unit.amountPaid = (unit.amountPaid + added).clamp(0.0, double.infinity);
              });
              _saveData();
              Navigator.pop(ctx);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  void _showAddOrEditDialog([RentalUnit? existing]) {
    final propCtrl = TextEditingController(text: existing?.propertyName ?? '');
    final unitCtrl = TextEditingController(text: existing?.unitNumber ?? '');
    final tenantCtrl = TextEditingController(text: existing?.tenantName ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final rentCtrl = TextEditingController(
      text: existing != null ? existing.rentAmount.toStringAsFixed(0) : '',
    );
    final prevCtrl = TextEditingController(
      text: existing != null ? existing.previousDue.toStringAsFixed(0) : '0',
    );
    final paidCtrl = TextEditingController(
      text: existing != null ? existing.amountPaid.toStringAsFixed(0) : '0',
    );

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Add Property / Unit' : 'Edit Unit'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: propCtrl,
                decoration: const InputDecoration(labelText: 'Building / Property Name'),
              ),
              TextField(
                controller: unitCtrl,
                decoration: const InputDecoration(labelText: 'Flat / Unit No.'),
              ),
              TextField(
                controller: tenantCtrl,
                decoration: const InputDecoration(labelText: 'Tenant Name'),
              ),
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Phone Number (e.g. 017...)'),
              ),
              TextField(
                controller: rentCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Monthly Rent'),
              ),
              TextField(
                controller: prevCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Previous Month Due'),
              ),
              TextField(
                controller: paidCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Amount Paid'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              final prop = propCtrl.text.trim().isEmpty ? 'Main Property' : propCtrl.text.trim();
              final unitNo = unitCtrl.text.trim().isEmpty ? 'Unit 1' : unitCtrl.text.trim();
              final tenant = tenantCtrl.text.trim().isEmpty ? 'Vacant' : tenantCtrl.text.trim();
              final phone = phoneCtrl.text.trim();
              final rent = double.tryParse(rentCtrl.text) ?? 0.0;
              final prev = double.tryParse(prevCtrl.text) ?? 0.0;
              final paid = double.tryParse(paidCtrl.text) ?? 0.0;

              setState(() {
                if (existing == null) {
                  _allUnits.add(RentalUnit(
                    id: DateTime.now().millisecondsSinceEpoch,
                    propertyName: prop,
                    unitNumber: unitNo,
                    tenantName: tenant,
                    phone: phone,
                    rentAmount: rent,
                    previousDue: prev,
                    amountPaid: paid,
                  ));
                } else {
                  existing.propertyName = prop;
                  existing.unitNumber = unitNo;
                  existing.tenantName = tenant;
                  existing.phone = phone;
                  existing.rentAmount = rent;
                  existing.previousDue = prev;
                  existing.amountPaid = paid;
                }
              });
              _saveData();
              Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _confirmNewMonth() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Start New Month'),
        content: const Text('How do you want to handle unpaid balances from this month?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              setState(() {
                for (final u in _allUnits) {
                  u.previousDue = 0.0;
                  u.amountPaid = 0.0;
                }
              });
              _saveData();
              Navigator.pop(ctx);
              _showToast('All balances reset to 0');
            },
            child: const Text('Fresh Reset'),
          ),
          FilledButton(
            onPressed: () {
              setState(() {
                for (final u in _allUnits) {
                  u.previousDue = u.dueAmount;
                  u.amountPaid = 0.0;
                }
              });
              _saveData();
              Navigator.pop(ctx);
              _showToast('Unpaid balances carried over!');
            },
            child: const Text('Carry Over Due'),
          ),
        ],
      ),
    );
  }

  void _confirmDelete(RentalUnit unit) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Unit?'),
        content: Text('Remove ${unit.propertyName} — ${unit.unitNumber}?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () {
              setState(() => _allUnits.remove(unit));
              _saveData();
              Navigator.pop(ctx);
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  void _showToast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final properties = <String>{'All Properties', ..._allUnits.map((u) => u.propertyName)}.toList();
    if (!properties.contains(_selectedProperty)) {
      _selectedProperty = 'All Properties';
    }

    final byProperty = _selectedProperty == 'All Properties'
        ? _allUnits
        : _allUnits.where((u) => u.propertyName == _selectedProperty).toList();

    final bySearch = _searchQuery.isEmpty
        ? byProperty
        : byProperty.where((u) {
            final q = _searchQuery.toLowerCase();
            return u.tenantName.toLowerCase().contains(q) ||
                u.unitNumber.toLowerCase().contains(q) ||
                u.propertyName.toLowerCase().contains(q) ||
                u.phone.toLowerCase().contains(q);
          }).toList();

    final paidCount = bySearch.where((u) => u.isFullyPaid).length;
    final unpaidCount = bySearch.where((u) => !u.isFullyPaid).length;

    final displayed = switch (_statusFilter) {
      StatusFilter.all => bySearch,
      StatusFilter.unpaid => bySearch.where((u) => !u.isFullyPaid).toList(),
      StatusFilter.paid => bySearch.where((u) => u.isFullyPaid).toList(),
    };

    final totalCollected = byProperty.fold(0.0, (sum, u) => sum + u.amountPaid);
    final totalDue = byProperty.fold(0.0, (sum, u) => sum + u.dueAmount);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Rent Manager', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF1E293B),
        foregroundColor: Colors.white,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              onPressed: _toggleLanguage,
              style: FilledButton.styleFrom(
                backgroundColor: _isBengali ? const Color(0xFF16A34A) : const Color(0xFF3B82F6),
              ),
              child: Text(_isBengali ? 'বাংলা ✓' : 'English ✓'),
            ),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'MONTHLY RENT SUMMARY',
                    style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Collected: ${totalCollected.toStringAsFixed(0)}   |   Due: ${totalDue.toStringAsFixed(0)}',
                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _showAddOrEditDialog(),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Add Unit'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _confirmNewMonth,
                    icon: const Icon(Icons.calendar_month, size: 18),
                    label: const Text('New Month'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: _exportBackup,
                    icon: const Icon(Icons.upload_file, size: 16),
                    label: const Text('Export Backup', style: TextStyle(fontSize: 12)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _importBackup,
                    icon: const Icon(Icons.download, size: 16),
                    label: const Text('Restore File', style: TextStyle(fontSize: 12)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _searchController,
              onChanged: (val) => setState(() => _searchQuery = val.trim()),
              decoration: InputDecoration(
                hintText: 'Search tenant, flat, building, or phone...',
                prefixIcon: const Icon(Icons.search, size: 20),
                isDense: true,
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: _selectedProperty,
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
              items: properties.map((p) => DropdownMenuItem(value: p, child: Text(p))).toList(),
              onChanged: (val) {
                if (val != null) setState(() => _selectedProperty = val);
              },
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _buildTabButton(
                    label: 'All (${bySearch.length})',
                    active: _statusFilter == StatusFilter.all,
                    activeColor: const Color(0xFF1E293B),
                    onTap: () => setState(() => _statusFilter = StatusFilter.all),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _buildTabButton(
                    label: 'Due ($unpaidCount)',
                    active: _statusFilter == StatusFilter.unpaid,
                    activeColor: const Color(0xFFDC2626),
                    onTap: () => setState(() => _statusFilter = StatusFilter.unpaid),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _buildTabButton(
                    label: 'Paid ($paidCount)',
                    active: _statusFilter == StatusFilter.paid,
                    activeColor: const Color(0xFF16A34A),
                    onTap: () => setState(() => _statusFilter = StatusFilter.paid),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: displayed.isEmpty
                  ? const Center(child: Text('No apartments found. Tap "+ Add Unit" to start.'))
                  : ListView.builder(
                      itemCount: displayed.length,
                      itemBuilder: (ctx, index) => _buildUnitCard(displayed[index]),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabButton({
    required String label,
    required bool active,
    required Color activeColor,
    required VoidCallback onTap,
  }) {
    return FilledButton(
      onPressed: onTap,
      style: FilledButton.styleFrom(
        backgroundColor: active ? activeColor : const Color(0xFFCBD5E1),
        foregroundColor: active ? Colors.white : const Color(0xFF1E293B),
        padding: const EdgeInsets.symmetric(vertical: 8),
      ),
      child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
    );
  }

  Widget _buildUnitCard(RentalUnit unit) {
    final statusColor = unit.isFullyPaid
        ? const Color(0xFF16A34A)
        : unit.isPartiallyPaid
            ? const Color(0xFFD97706)
            : const Color(0xFFDC2626);
    final statusLabel = unit.isFullyPaid
        ? 'PAID'
        : unit.isPartiallyPaid
            ? 'PARTIAL'
            : 'UNPAID';
    final waLabel = unit.isFullyPaid
        ? 'WA Receipt'
        : unit.isPartiallyPaid
            ? 'WA Balance'
            : 'WA Notice';
    final smsLabel = unit.isFullyPaid
        ? 'SMS Receipt'
        : unit.isPartiallyPaid
            ? 'SMS Balance'
            : 'SMS Notice';

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: Colors.white,
      child: InkWell(
        onLongPress: () => _confirmDelete(unit),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${unit.propertyName} — ${unit.unitNumber}',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Tenant: ${unit.tenantName}${unit.phone.isNotEmpty ? ' (${unit.phone})' : ''}',
                          style: const TextStyle(fontSize: 13, color: Color(0xFF475569)),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          unit.previousDue > 0
                              ? 'Rent: ${unit.rentAmount.toStringAsFixed(0)} (+${unit.previousDue.toStringAsFixed(0)} Prev) | Paid: ${unit.amountPaid.toStringAsFixed(0)} | Due: ${unit.dueAmount.toStringAsFixed(0)}'
                              : 'Rent: ${unit.rentAmount.toStringAsFixed(0)} | Paid: ${unit.amountPaid.toStringAsFixed(0)} | Due: ${unit.dueAmount.toStringAsFixed(0)}',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                  FilledButton(
                    onPressed: () => _showPaymentDialog(unit),
                    style: FilledButton.styleFrom(backgroundColor: statusColor),
                    child: Text(statusLabel, style: const TextStyle(fontSize: 11)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  OutlinedButton(
                    onPressed: () => _showAddOrEditDialog(unit),
                    style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10)),
                    child: const Text('Edit', style: TextStyle(fontSize: 11)),
                  ),
                  const SizedBox(width: 6),
                  FilledButton(
                    onPressed: () => _callTenant(unit),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF2563EB),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    child: const Text('Call', style: TextStyle(fontSize: 11)),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => _sendWhatsApp(unit),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF128C7E),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                      ),
                      child: Text(waLabel, style: const TextStyle(fontSize: 11)),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _sendSms(unit),
                      style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6)),
                      child: Text(smsLabel, style: const TextStyle(fontSize: 11)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
