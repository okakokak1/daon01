import 'dart:async';
import 'dart:convert';

import 'package:call_log/call_log.dart';
import 'package:flutter/material.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:permission_handler/permission_handler.dart';
import 'package:phone_state/phone_state.dart';
import 'package:sqflite/sqflite.dart';

const Color kDaonRed = Color(0xFFC62828);
const Color kDaonRedDark = Color(0xFFB71C1C);
const Color kDaonBg = Color(0xFFFFF8F7);
const Color kDaonNavBg = Color(0xFFFBE9E7);
const Color kDaonChipActive = Color(0xFFF9DEDC);
const Color kDaonGreenBg = Color(0xFFE8F5E9);

final NumberFormat kMoneyFmt = NumberFormat('#,###', 'ko_KR');

String formatKoreanPhone(String raw) {
  String digits = raw.replaceAll(RegExp(r'[^0-9+]'), '');
  if (digits.startsWith('+82')) {
    digits = '0${digits.substring(3)}';
  }
  digits = digits.replaceAll(RegExp(r'[^0-9]'), '');

  if (digits.length == 11) {
    return '${digits.substring(0, 3)}-${digits.substring(3, 7)}-${digits.substring(7)}';
  } else if (digits.length == 10) {
    if (digits.startsWith('02')) {
      return '${digits.substring(0, 2)}-${digits.substring(2, 6)}-${digits.substring(6)}';
    }
    return '${digits.substring(0, 3)}-${digits.substring(3, 6)}-${digits.substring(6)}';
  } else if (digits.length == 9 && digits.startsWith('02')) {
    return '${digits.substring(0, 2)}-${digits.substring(2, 5)}-${digits.substring(5)}';
  } else if (digits.length == 8) {
    return '${digits.substring(0, 4)}-${digits.substring(4)}';
  }
  return raw.trim();
}

String normalizeDigits(String raw) {
  String digits = raw.replaceAll(RegExp(r'[^0-9+]'), '');
  if (digits.startsWith('+82')) {
    digits = '0${digits.substring(3)}';
  }
  return digits.replaceAll(RegExp(r'[^0-9]'), '');
}

int calcNetProfit(int price, int material) {
  final int supply = (price / 1.1).round();
  final int profit = supply - material;
  return profit > 0 ? profit : 0;
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const DaonCrmApp());
}

@pragma('vm:entry-point')
void overlayMain() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: IncomingCallOverlayWidget(),
    ),
  );
}

class DaonCrmApp extends StatelessWidget {
  const DaonCrmApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '다온시스템 고객관리',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: kDaonRed,
          primary: kDaonRed,
          surface: kDaonBg,
        ),
        scaffoldBackgroundColor: kDaonBg,
        appBarTheme: const AppBarTheme(
          backgroundColor: kDaonRed,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
      ),
      home: const HomePage(),
    );
  }
}

class Customer {
  final int? id;
  final String type;
  final String name;
  final String phone;
  final String address;
  final String symptom;
  final int price;
  final int material;
  final int netProfit;
  final String payment;
  final String visitDate;
  final String memo;
  final int createdAt;

  const Customer({
    this.id,
    required this.type,
    required this.name,
    required this.phone,
    required this.address,
    required this.symptom,
    required this.price,
    required this.material,
    required this.netProfit,
    required this.payment,
    required this.visitDate,
    required this.memo,
    required this.createdAt,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'type': type,
        'name': name,
        'phone': phone,
        'address': address,
        'symptom': symptom,
        'price': price,
        'material': material,
        'netProfit': netProfit,
        'payment': payment,
        'visitDate': visitDate,
        'memo': memo,
        'createdAt': createdAt,
      };

  factory Customer.fromMap(Map<String, Object?> map) => Customer(
        id: map['id'] as int?,
        type: (map['type'] as String?) ?? '회사',
        name: (map['name'] as String?) ?? '',
        phone: (map['phone'] as String?) ?? '',
        address: (map['address'] as String?) ?? '',
        symptom: (map['symptom'] as String?) ?? '',
        price: (map['price'] as int?) ?? 0,
        material: (map['material'] as int?) ?? 0,
        netProfit: (map['netProfit'] as int?) ?? 0,
        payment: (map['payment'] as String?) ?? '카드결제',
        visitDate: (map['visitDate'] as String?) ?? '',
        memo: (map['memo'] as String?) ?? '',
        createdAt: (map['createdAt'] as int?) ?? 0,
      );
}

class CustomerDb {
  CustomerDb._();
  static final CustomerDb instance = CustomerDb._();
  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, 'daon_crm.db');
    _db = await openDatabase(
      fullPath,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE customers (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            type TEXT NOT NULL,
            name TEXT NOT NULL,
            phone TEXT NOT NULL,
            address TEXT NOT NULL,
            symptom TEXT NOT NULL,
            price INTEGER NOT NULL DEFAULT 0,
            material INTEGER NOT NULL DEFAULT 0,
            netProfit INTEGER NOT NULL DEFAULT 0,
            payment TEXT NOT NULL,
            visitDate TEXT NOT NULL,
            memo TEXT NOT NULL,
            createdAt INTEGER NOT NULL
          )
        ''');
      },
    );
    return _db!;
  }

  Future<List<Customer>> getAll() async {
    final db = await database;
    final rows = await db.query('customers', orderBy: 'visitDate DESC, id DESC');
    return rows.map(Customer.fromMap).toList();
  }

  Future<int> insert(Customer c) async {
    final db = await database;
    return db.insert('customers', c.toMap());
  }

  Future<int> update(Customer c) async {
    final db = await database;
    return db.update('customers', c.toMap(), where: 'id = ?', whereArgs: [c.id]);
  }

  Future<int> delete(int id) async {
    final db = await database;
    return db.delete('customers', where: 'id = ?', whereArgs: [id]);
  }

  Future<Customer?> findByPhone(String incomingNumber) async {
    final target = normalizeDigits(incomingNumber);
    if (target.isEmpty) return null;
    final all = await getAll();
    for (final c in all) {
      if (normalizeDigits(c.phone) == target) return c;
    }
    return null;
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _bottomIndex = 0;
  List<Customer> _customers = [];
  bool _isLoading = true;

  final TextEditingController _searchController = TextEditingController();
  bool _unpaidOnly = false;
  String _typeFilter = 'all';
  String _sortBy = 'newest';

  bool _overlayReady = false;
  StreamSubscription<PhoneState>? _phoneSub;

  @override
  void initState() {
    super.initState();
    _loadCustomers();
    _initIncomingCallWatcher();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _phoneSub?.cancel();
    super.dispose();
  }

  Future<void> _loadCustomers() async {
    setState(() => _isLoading = true);
    try {
      final list = await CustomerDb.instance.getAll();
      if (!mounted) return;
      setState(() {
        _customers = list;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showSnack('데이터 불러오기 오류: $e');
    }
  }

  Future<void> _initIncomingCallWatcher() async {
    try {
      final hasOverlay = await FlutterOverlayWindow.isPermissionGranted();
      final phoneStatus = await Permission.phone.status;
      if (mounted) {
        setState(() => _overlayReady = hasOverlay && phoneStatus.isGranted);
      }

      _phoneSub?.cancel();
      _phoneSub = PhoneState.stream.listen((PhoneState state) async {
        if (state.status == PhoneStateStatus.CALL_INCOMING) {
          final number = state.number ?? '';
          if (number.trim().isNotEmpty) {
            await _triggerIncomingOverlay(number);
          }
        }
      });
    } catch (_) {}
  }

  Future<void> _triggerIncomingOverlay(String rawPhone) async {
    try {
      final hasOverlay = await FlutterOverlayWindow.isPermissionGranted();
      if (!hasOverlay) return;

      final formatted = formatKoreanPhone(rawPhone);
      final found = await CustomerDb.instance.findByPhone(rawPhone);

      final payload = jsonEncode({
        'found': found != null,
        'type': found?.type ?? '미등록',
        'name': found?.name ?? '미등록 신규 번호',
        'phone': found?.phone ?? formatted,
        'address': found?.address ?? '',
        'symptom': found?.symptom ?? '',
        'visitDate': found?.visitDate ?? '',
        'payment': found?.payment ?? '',
        'price': found?.price ?? 0,
        'netProfit': found?.netProfit ?? 0,
      });

      final isActive = await FlutterOverlayWindow.isActive();
      if (!isActive) {
        await FlutterOverlayWindow.showOverlay(
          enableDrag: true,
          overlayTitle: '다온시스템 수신 알림',
          overlayContent: found != null ? '${found.name} ($formatted)' : formatted,
          flag: OverlayFlag.defaultFlag,
          alignment: OverlayAlignment.center,
          visibility: NotificationVisibility.visibilityPublic,
          positionGravity: PositionGravity.auto,
          height: 360,
          width: WindowSize.matchParent,
        );
      }
      await FlutterOverlayWindow.shareData(payload);
    } catch (e) {
      debugPrint('Overlay error: $e');
    }
  }

  List<Customer> get _filteredCustomers {
    final kw = _searchController.text.trim().toLowerCase();
    final list = _customers.where((c) {
      if (_unpaidOnly && c.payment != '미수금') return false;
      if (_typeFilter != 'all' && c.type != _typeFilter) return false;
      if (kw.isEmpty) return true;
      return c.name.toLowerCase().contains(kw) ||
          c.phone.toLowerCase().contains(kw) ||
          normalizeDigits(c.phone).contains(kw) ||
          c.address.toLowerCase().contains(kw) ||
          c.symptom.toLowerCase().contains(kw);
    }).toList();

    if (_sortBy == 'price') {
      list.sort((a, b) => b.price.compareTo(a.price));
    } else if (_sortBy == 'name') {
      list.sort((a, b) => a.name.compareTo(b.name));
    } else {
      list.sort((a, b) => b.visitDate.compareTo(a.visitDate));
    }
    return list;
  }

  Future<void> _openCustomerForm({Customer? existing, String? initialPhone}) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => CustomerFormPage(existing: existing, initialPhone: initialPhone),
      ),
    );
    if (changed == true) await _loadCustomers();
  }

  Future<void> _showPermissionGuideDialog() async {
    final phoneGranted = await Permission.phone.isGranted;
    final overlayGranted = await FlutterOverlayWindow.isPermissionGranted();
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('수신 팝업 필수설정 안내', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildPermRow('1. 전화 및 통화 기록 권한', phoneGranted),
            const SizedBox(height: 8),
            _buildPermRow('2. 다른 앱 위에 표시 (오버레이)', overlayGranted),
            const SizedBox(height: 12),
            Text(
              '두 권한이 모두 허용되어야 전화 수신 시 고객 이력 팝업과 통화목록 불러오기가 정상 동작합니다.',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('닫기')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: kDaonRed, foregroundColor: Colors.white),
            onPressed: () async {
              Navigator.pop(ctx);
              await Permission.phone.request();
              if (!await FlutterOverlayWindow.isPermissionGranted()) {
                await FlutterOverlayWindow.requestPermission();
              }
              await _initIncomingCallWatcher();
              _showSnack('권한 상태를 다시 확인했습니다.');
            },
            child: const Text('권한 허용하기'),
          ),
        ],
      ),
    );
  }

  Widget _buildPermRow(String label, bool granted) {
    return Row(
      children: [
        Icon(granted ? Icons.check_circle : Icons.error_outline, color: granted ? Colors.green : kDaonRed, size: 18),
        const SizedBox(width: 8),
        Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
        Text(
          granted ? '허용됨' : '필요',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: granted ? Colors.green : kDaonRed),
        ),
      ],
    );
  }

  Future<void> _showPopupTestDialog() async {
    final sampleCustomer = _customers.isNotEmpty ? _customers.first : null;
    const sampleUnknownPhone = '010-4821-9032';
    bool testRegistered = sampleCustomer != null;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                color: kDaonRed,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  children: [
                    const Icon(Icons.phone_in_talk, color: Colors.white, size: 18),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text('다온시스템 수신 알림 (테스트)',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13.5)),
                    ),
                    InkWell(onTap: () => Navigator.pop(ctx), child: const Icon(Icons.close, color: Colors.white, size: 18)),
                  ],
                ),
              ),
              Container(
                color: const Color(0xFFFFF1F1),
                padding: const EdgeInsets.all(8),
                child: Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: testRegistered ? kDaonRed : Colors.white,
                          foregroundColor: testRegistered ? Colors.white : Colors.black87,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 6),
                        ),
                        onPressed: sampleCustomer == null ? null : () => setDialogState(() => testRegistered = true),
                        child: const Text('기존 고객 수신', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: !testRegistered ? kDaonRed : Colors.white,
                          foregroundColor: !testRegistered ? Colors.white : Colors.black87,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 6),
                        ),
                        onPressed: () => setDialogState(() => testRegistered = false),
                        child: const Text('미등록 번호 수신', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: testRegistered && sampleCustomer != null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              _buildTypeBadge(sampleCustomer.type),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(sampleCustomer.name,
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                    overflow: TextOverflow.ellipsis),
                              ),
                              _buildPaymentBadge(sampleCustomer.payment),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(sampleCustomer.phone,
                              style: const TextStyle(color: kDaonRed, fontWeight: FontWeight.bold, fontSize: 13)),
                          const SizedBox(height: 10),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(10)),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('최근 방문: ${sampleCustomer.visitDate} · ${sampleCustomer.address}',
                                    style: const TextStyle(fontSize: 12)),
                                const SizedBox(height: 3),
                                Text('수리 내역: ${sampleCustomer.symptom}', style: const TextStyle(fontSize: 12)),
                                const SizedBox(height: 3),
                                Text(
                                  '청구 ${kMoneyFmt.format(sampleCustomer.price)}원 | 순수익 ${kMoneyFmt.format(sampleCustomer.netProfit)}원',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () {
                                    Navigator.pop(ctx);
                                    _triggerIncomingOverlay(sampleCustomer.phone);
                                  },
                                  child: const Text('실제 오버레이 띄우기', style: TextStyle(fontSize: 11.5)),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: ElevatedButton(
                                  style: ElevatedButton.styleFrom(backgroundColor: kDaonRed, foregroundColor: Colors.white),
                                  onPressed: () {
                                    Navigator.pop(ctx);
                                    _openCustomerForm(existing: sampleCustomer);
                                  },
                                  child: const Text('상세 보기', style: TextStyle(fontSize: 12)),
                                ),
                              ),
                            ],
                          ),
                        ],
                      )
                    : Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(color: Colors.amber.shade100, borderRadius: BorderRadius.circular(20)),
                            child: Text('미등록 신규 전화',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.amber.shade900)),
                          ),
                          const SizedBox(height: 8),
                          const Text(sampleUnknownPhone, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 6),
                          Text('아직 등록되지 않은 고객 번호입니다.\n바로 고객으로 등록할 수 있습니다.',
                              textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(ctx), child: const Text('닫기'))),
                              const SizedBox(width: 8),
                              Expanded(
                                child: ElevatedButton(
                                  style: ElevatedButton.styleFrom(backgroundColor: kDaonRed, foregroundColor: Colors.white),
                                  onPressed: () {
                                    Navigator.pop(ctx);
                                    _openCustomerForm(initialPhone: sampleUnknownPhone);
                                  },
                                  child: const Text('+ 바로 고객 등록'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDeleteCustomer(Customer c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('고객 삭제'),
        content: Text("'\${c.name}' 고객 내역을 삭제하시겠습니까?".replaceAll('\\', '')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: kDaonRed, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('삭제'),
          ),
        ],
      ),
    );
    if (ok == true && c.id != null) {
      await CustomerDb.instance.delete(c.id!);
      await _loadCustomers();
      _showSnack('${c.name} 고객이 삭제되었습니다.');
    }
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 2)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('다온시스템 고객관리', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        actions: [IconButton(tooltip: '새로고침', icon: const Icon(Icons.refresh), onPressed: _loadCustomers)],
      ),
      body: _bottomIndex == 0 ? _buildCustomerTab() : MonthlyStatsTab(customers: _customers),
      floatingActionButton: _bottomIndex == 0
          ? FloatingActionButton.extended(
              backgroundColor: kDaonRed,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: const Text('고객 등록', style: TextStyle(fontWeight: FontWeight.bold)),
              onPressed: () => _openCustomerForm(),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        backgroundColor: kDaonNavBg,
        indicatorColor: kDaonChipActive,
        selectedIndex: _bottomIndex,
        onDestinationSelected: (idx) => setState(() => _bottomIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people, color: kDaonRed),
            label: '고객 관리',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart, color: kDaonRed),
            label: '월별 매출 정산',
          ),
        ],
      ),
    );
  }

  Widget _buildCustomerTab() {
    final unpaidList = _customers.where((c) => c.payment == '미수금').toList();
    final unpaidSum = unpaidList.fold<int>(0, (sum, c) => sum + c.price);
    final filtered = _filteredCustomers;

    return Column(
      children: [
        Container(
          color: kDaonGreenBg,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              Icon(_overlayReady ? Icons.check_circle : Icons.info_outline,
                  color: _overlayReady ? Colors.green.shade700 : Colors.orange.shade800, size: 16),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _overlayReady ? '원 UI 9 수신 팝업 대기중' : '수신 팝업 권한 설정 필요',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _overlayReady ? Colors.green.shade900 : Colors.orange.shade900,
                  ),
                ),
              ),
              InkWell(
                onTap: _showPermissionGuideDialog,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Text('필수설정 안내', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: kDaonRed)),
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                onTap: _showPopupTestDialog,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Text('팝업 테스트', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey.shade800)),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: TextField(
            controller: _searchController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: '고객명, 전화번호, 지역, 수리내역 검색',
              hintStyle: const TextStyle(fontSize: 13),
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () {
                        _searchController.clear();
                        setState(() {});
                      },
                    )
                  : null,
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade400)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade400)),
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          child: Row(
            children: [
              InkWell(
                onTap: () => setState(() => _unpaidOnly = !_unpaidOnly),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: _unpaidOnly ? kDaonRed : const Color(0xFFFFF1F1),
                    border: Border.all(color: _unpaidOnly ? kDaonRed : Colors.red.shade200),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '⚠ 미수금만 (${unpaidList.length}건 / ${kMoneyFmt.format(unpaidSum)}원)',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: _unpaidOnly ? Colors.white : kDaonRed),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              _buildTypeFilterChip('all', '전체'),
              const SizedBox(width: 6),
              _buildTypeFilterChip('회사', '🏢 회사'),
              const SizedBox(width: 6),
              _buildTypeFilterChip('개인', '👤 개인'),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: Colors.grey.shade400),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _sortBy,
                    isDense: true,
                    style: const TextStyle(fontSize: 11.5, color: Colors.black87),
                    items: const [
                      DropdownMenuItem(value: 'newest', child: Text('정렬: 최신날짜순')),
                      DropdownMenuItem(value: 'price', child: Text('정렬: 청구금액순')),
                      DropdownMenuItem(value: 'name', child: Text('정렬: 이름순')),
                    ],
                    onChanged: (val) {
                      if (val != null) setState(() => _sortBy = val);
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : filtered.isEmpty
                  ? Center(
                      child: Text(
                        '등록된 고객이 없습니다.\n우측 하단 [+ 고객 등록] 버튼을 눌러 추가해 주세요.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.only(bottom: 88),
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => Divider(height: 1, color: Colors.red.shade100),
                      itemBuilder: (context, index) {
                        final c = filtered[index];
                        return InkWell(
                          onTap: () => _openCustomerForm(existing: c),
                          onLongPress: () => _confirmDeleteCustomer(c),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          _buildTypeBadge(c.type),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text('${c.name} (${c.phone})',
                                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                                                overflow: TextOverflow.ellipsis),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text('${c.visitDate} · ${c.address.isEmpty ? '지역 미입력' : c.address}',
                                          style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                                          overflow: TextOverflow.ellipsis),
                                      const SizedBox(height: 3),
                                      Text(
                                        '청구 ${kMoneyFmt.format(c.price)}원 | 세후순수익 ${kMoneyFmt.format(c.netProfit)}원',
                                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                _buildPaymentBadge(c.payment),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }

  Widget _buildTypeFilterChip(String value, String label) {
    final active = _typeFilter == value;
    return InkWell(
      onTap: () => setState(() => _typeFilter = value),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active ? kDaonChipActive : Colors.white,
          border: Border.all(color: active ? Colors.red.shade200 : Colors.grey.shade400),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          active && value == 'all' ? '✓ $label' : label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: active ? FontWeight.bold : FontWeight.w600,
            color: active ? const Color(0xFF410E0B) : Colors.black87,
          ),
        ),
      ),
    );
  }

  Widget _buildTypeBadge(String type) {
    final isCompany = type == '회사';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: isCompany ? Colors.blue.shade50 : Colors.green.shade50, borderRadius: BorderRadius.circular(4)),
      child: Text(type,
          style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: isCompany ? Colors.blue.shade800 : Colors.green.shade800)),
    );
  }

  Widget _buildPaymentBadge(String payment) {
    final isUnpaid = payment == '미수금';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isUnpaid ? Colors.red.shade100 : const Color(0xFFFDECEC),
        border: Border.all(color: isUnpaid ? Colors.red.shade300 : Colors.red.shade100),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(payment, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: isUnpaid ? kDaonRed : Colors.black87)),
    );
  }
}

class CustomerFormPage extends StatefulWidget {
  final Customer? existing;
  final String? initialPhone;

  const CustomerFormPage({super.key, this.existing, this.initialPhone});

  @override
  State<CustomerFormPage> createState() => _CustomerFormPageState();
}

class _CustomerFormPageState extends State<CustomerFormPage> {
  final _formKey = GlobalKey<FormState>();

  late String _type;
  late String _payment;
  late TextEditingController _nameCtrl;
  late TextEditingController _phoneCtrl;
  late TextEditingController _addressCtrl;
  late TextEditingController _symptomCtrl;
  late TextEditingController _priceCtrl;
  late TextEditingController _materialCtrl;
  late TextEditingController _visitDateCtrl;
  late TextEditingController _memoCtrl;

  int _previewProfit = 0;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _type = e?.type ?? '회사';
    _payment = e?.payment ?? '카드결제';
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _phoneCtrl = TextEditingController(text: e?.phone ?? widget.initialPhone ?? '');
    _addressCtrl = TextEditingController(text: e?.address ?? '');
    _symptomCtrl = TextEditingController(text: e?.symptom ?? '');
    _priceCtrl = TextEditingController(text: e != null && e.price > 0 ? '${e.price}' : '');
    _materialCtrl = TextEditingController(text: e != null && e.material > 0 ? '${e.material}' : '');
    _visitDateCtrl = TextEditingController(text: e?.visitDate ?? DateFormat('yyyy-MM-dd').format(DateTime.now()));
    _memoCtrl = TextEditingController(text: e?.memo ?? '');
    _recalcProfit();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _symptomCtrl.dispose();
    _priceCtrl.dispose();
    _materialCtrl.dispose();
    _visitDateCtrl.dispose();
    _memoCtrl.dispose();
    super.dispose();
  }

  void _recalcProfit() {
    final price = int.tryParse(_priceCtrl.text.replaceAll(',', '').trim()) ?? 0;
    final mat = int.tryParse(_materialCtrl.text.replaceAll(',', '').trim()) ?? 0;
    setState(() => _previewProfit = calcNetProfit(price, mat));
  }

  Future<void> _pickFromCallLog() async {
    final selected = await CallLogPickerSheet.show(context);
    if (selected != null && mounted) {
      setState(() {
        if (selected.name.isNotEmpty) _nameCtrl.text = selected.name;
        _phoneCtrl.text = selected.phone;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            selected.name.isNotEmpty
                ? '${selected.name} (${selected.phone}) 정보가 입력되었습니다.'
                : '번호(${selected.phone})가 입력되었습니다. 고객명을 입력해 주세요.',
          ),
        ),
      );
    }
  }

  Future<void> _pickVisitDate() async {
    final initial = DateTime.tryParse(_visitDateCtrl.text) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() => _visitDateCtrl.text = DateFormat('yyyy-MM-dd').format(picked));
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final price = int.tryParse(_priceCtrl.text.replaceAll(',', '').trim()) ?? 0;
    final material = int.tryParse(_materialCtrl.text.replaceAll(',', '').trim()) ?? 0;
    final customer = Customer(
      id: widget.existing?.id,
      type: _type,
      name: _nameCtrl.text.trim(),
      phone: formatKoreanPhone(_phoneCtrl.text.trim()),
      address: _addressCtrl.text.trim(),
      symptom: _symptomCtrl.text.trim(),
      price: price,
      material: material,
      netProfit: calcNetProfit(price, material),
      payment: _payment,
      visitDate: _visitDateCtrl.text.trim(),
      memo: _memoCtrl.text.trim(),
      createdAt: widget.existing?.createdAt ?? DateTime.now().millisecondsSinceEpoch,
    );

    try {
      if (widget.existing == null) {
        await CustomerDb.instance.insert(customer);
      } else {
        await CustomerDb.instance.update(customer);
      }
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('저장 중 오류가 발생했습니다: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(isEdit ? '고객 정보 수정' : '고객 등록'),
        actions: [
          if (isEdit)
            IconButton(
              tooltip: '삭제',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final id = widget.existing?.id;
                if (id != null) {
                  await CustomerDb.instance.delete(id);
                  if (mounted) Navigator.pop(context, true);
                }
              },
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF1F1),
                border: Border.all(color: Colors.red.shade200),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: kDaonRed, borderRadius: BorderRadius.circular(10)),
                    child: const Icon(Icons.history, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('통화목록에서 고객 추가', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                        SizedBox(height: 2),
                        Text('최근 통화 이름·번호 자동 입력', style: TextStyle(fontSize: 11.5, color: Colors.black54)),
                      ],
                    ),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kDaonRed,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    ),
                    onPressed: _pickFromCallLog,
                    child: const Text('불러오기', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(child: _buildTypeSelectBtn('회사', '🏢 회사')),
                const SizedBox(width: 10),
                Expanded(child: _buildTypeSelectBtn('개인', '👤 개인')),
              ],
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _nameCtrl,
              decoration: _inputDeco('고객명 / 상호 *', hint: '예: 압구정현대상가치과'),
              validator: (v) => (v == null || v.trim().isEmpty) ? '고객명을 입력해 주세요.' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: _inputDeco(
                '연락처 *',
                hint: '010-0000-0000',
                suffixIcon: IconButton(
                  tooltip: '통화목록에서 불러오기',
                  icon: const Icon(Icons.phone_callback, color: kDaonRed),
                  onPressed: _pickFromCallLog,
                ),
              ),
              validator: (v) => (v == null || v.trim().isEmpty) ? '연락처를 입력해 주세요.' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(controller: _addressCtrl, decoration: _inputDeco('지역 / 방문 주소', hint: '서초중앙로22길 113 6층')),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _visitDateCtrl,
                    readOnly: true,
                    onTap: _pickVisitDate,
                    decoration: _inputDeco('방문일', suffixIcon: const Icon(Icons.calendar_today, size: 18)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _payment,
                    decoration: _inputDeco('결제 상태'),
                    items: const [
                      DropdownMenuItem(value: '카드결제', child: Text('카드결제')),
                      DropdownMenuItem(value: '입금완료', child: Text('입금완료')),
                      DropdownMenuItem(value: '미수금', child: Text('미수금')),
                      DropdownMenuItem(value: '현금결제', child: Text('현금결제')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _payment = v);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(controller: _symptomCtrl, decoration: _inputDeco('기기 / 수리내역', hint: 'PC 점검, 윈도우 설치, 네트워크 공유기 교체 등')),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _priceCtrl,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => _recalcProfit(),
                    decoration: _inputDeco('청구 금액 (원)', hint: '88000'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _materialCtrl,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => _recalcProfit(),
                    decoration: _inputDeco('자재비 (원)', hint: '10000'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Colors.red.shade100), borderRadius: BorderRadius.circular(10)),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('예상 세후순수익 (부가세 제외 - 자재비)', style: TextStyle(fontSize: 12, color: Colors.black54)),
                  Text('${kMoneyFmt.format(_previewProfit)}원',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.green.shade700)),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(controller: _memoCtrl, maxLines: 3, decoration: _inputDeco('메모', hint: '특이사항을 입력하세요')),
            const SizedBox(height: 20),
            SizedBox(
              height: 48,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: kDaonRed,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _save,
                child: Text(isEdit ? '수정 내용 저장' : '고객 등록 저장', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTypeSelectBtn(String value, String label) {
    final active = _type == value;
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        backgroundColor: active ? kDaonChipActive : Colors.white,
        foregroundColor: active ? kDaonRed : Colors.black87,
        side: BorderSide(color: active ? Colors.red.shade300 : Colors.grey.shade400),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        padding: const EdgeInsets.symmetric(vertical: 10),
      ),
      onPressed: () => setState(() => _type = value),
      child: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
    );
  }

  InputDecoration _inputDeco(String label, {String? hint, Widget? suffixIcon}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: Colors.white,
      isDense: true,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
    );
  }
}

class MonthlyStatsTab extends StatefulWidget {
  final List<Customer> customers;

  const MonthlyStatsTab({super.key, required this.customers});

  @override
  State<MonthlyStatsTab> createState() => _MonthlyStatsTabState();
}

class _MonthlyStatsTabState extends State<MonthlyStatsTab> {
  String _selectedMonth = DateFormat('yyyy-MM').format(DateTime.now());

  List<String> get _availableMonths {
    final set = <String>{_selectedMonth};
    for (final c in widget.customers) {
      if (c.visitDate.length >= 7) set.add(c.visitDate.substring(0, 7));
    }
    return set.toList()..sort((a, b) => b.compareTo(a));
  }

  @override
  Widget build(BuildContext context) {
    final monthList = widget.customers.where((c) => c.visitDate.startsWith(_selectedMonth)).toList();
    final totalPrice = monthList.fold<int>(0, (s, c) => s + c.price);
    final totalMaterial = monthList.fold<int>(0, (s, c) => s + c.material);
    final totalProfit = monthList.fold<int>(0, (s, c) => s + c.netProfit);
    final unpaidSum = monthList.where((c) => c.payment == '미수금').fold<int>(0, (s, c) => s + c.price);

    final Map<String, int> paymentMap = {};
    for (final c in monthList) {
      paymentMap[c.payment] = (paymentMap[c.payment] ?? 0) + c.price;
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('정산 대상 월', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            DropdownButton<String>(
              value: _selectedMonth,
              items: _availableMonths.map((m) => DropdownMenuItem(value: m, child: Text('$m 정산'))).toList(),
              onChanged: (v) {
                if (v != null) setState(() => _selectedMonth = v);
              },
            ),
          ],
        ),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: 1.9,
          children: [
            _statCard('총 청구 매출 (${monthList.length}건)', '${kMoneyFmt.format(totalPrice)}원', kDaonRed),
            _statCard('총 세후 순수익', '${kMoneyFmt.format(totalProfit)}원', Colors.green.shade700),
            _statCard('총 자재비', '${kMoneyFmt.format(totalMaterial)}원', Colors.blueGrey.shade700),
            _statCard('미수금 합계', '${kMoneyFmt.format(unpaidSum)}원', Colors.orange.shade800),
          ],
        ),
        const SizedBox(height: 16),
        Card(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: Colors.red.shade100)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('결제 수단별 현황', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                if (paymentMap.isEmpty)
                  const Text('해당 월의 매출 내역이 없습니다.', style: TextStyle(color: Colors.grey))
                else
                  ...paymentMap.entries.map(
                    (e) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(e.key, style: const TextStyle(fontWeight: FontWeight.w600)),
                          Text('${kMoneyFmt.format(e.value)}원', style: const TextStyle(fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _statCard(String title, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Colors.red.shade100), borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(title, style: const TextStyle(fontSize: 11.5, color: Colors.black54)),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: color)),
          ),
        ],
      ),
    );
  }
}

class SelectedCallContact {
  final String name;
  final String phone;
  final CallType? callType;
  final DateTime? callDate;

  const SelectedCallContact({required this.name, required this.phone, this.callType, this.callDate});
}

class CallLogPickerSheet extends StatefulWidget {
  const CallLogPickerSheet({super.key});

  static Future<SelectedCallContact?> show(BuildContext context) async {
    final status = await Permission.phone.request();
    if (!context.mounted) return null;

    if (!status.isGranted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('통화목록을 불러오려면 [통화 기록] 권한 허용이 필요합니다.'),
          action: status.isPermanentlyDenied ? const SnackBarAction(label: '설정 열기', onPressed: openAppSettings) : null,
        ),
      );
      return null;
    }

    return showModalBottomSheet<SelectedCallContact>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => const CallLogPickerSheet(),
    );
  }

  @override
  State<CallLogPickerSheet> createState() => _CallLogPickerSheetState();
}

class _CallLogPickerSheetState extends State<CallLogPickerSheet> {
  final TextEditingController _searchCtrl = TextEditingController();
  List<CallLogEntry> _entries = [];
  bool _isLoading = true;
  String? _error;
  String _filter = 'all';

  @override
  void initState() {
    super.initState();
    _loadLogs();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadLogs() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final raw = await CallLog.get();
      final list = raw.where((e) => (e.number ?? '').trim().isNotEmpty).toList()
        ..sort((a, b) => (b.timestamp ?? 0).compareTo(a.timestamp ?? 0));
      if (!mounted) return;
      setState(() {
        _entries = list.take(100).toList();
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '통화목록을 불러오는 중 오류가 발생했습니다.\n$e';
        _isLoading = false;
      });
    }
  }

  List<CallLogEntry> get _filtered {
    final kw = _searchCtrl.text.trim().toLowerCase();
    return _entries.where((e) {
      if (_filter == 'incoming' && e.callType != CallType.incoming) return false;
      if (_filter == 'outgoing' && e.callType != CallType.outgoing) return false;
      if (_filter == 'missed' && e.callType != CallType.missed && e.callType != CallType.rejected) return false;
      if (kw.isEmpty) return true;
      final name = (e.name ?? '').toLowerCase();
      final digits = normalizeDigits(e.number ?? '');
      final fmt = formatKoreanPhone(e.number ?? '');
      return name.contains(kw) || digits.contains(kw) || fmt.contains(kw);
    }).toList();
  }

  Widget _typeIcon(CallType? type) {
    switch (type) {
      case CallType.incoming:
        return const Icon(Icons.call_received, color: Colors.blue, size: 20);
      case CallType.outgoing:
        return const Icon(Icons.call_made, color: Colors.green, size: 20);
      case CallType.missed:
      case CallType.rejected:
        return const Icon(Icons.call_missed, color: Colors.redAccent, size: 20);
      default:
        return const Icon(Icons.phone, color: Colors.grey, size: 20);
    }
  }

  String _formatTs(int? ts) {
    if (ts == null) return '';
    return DateFormat('MM/dd HH:mm').format(DateTime.fromMillisecondsSinceEpoch(ts));
  }

  @override
  Widget build(BuildContext context) {
    final list = _filtered;
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.82,
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2))),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                const Icon(Icons.history, color: kDaonRed),
                const SizedBox(width: 8),
                const Expanded(child: Text('통화목록에서 고객 추가', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
                IconButton(icon: const Icon(Icons.refresh), onPressed: _loadLogs),
                IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: '이름 또는 전화번호 검색...',
                prefixIcon: const Icon(Icons.search, size: 20),
                isDense: true,
                filled: true,
                fillColor: Colors.grey.shade100,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Row(
              children: [
                _chip('all', '전체'),
                const SizedBox(width: 6),
                _chip('incoming', '수신'),
                const SizedBox(width: 6),
                _chip('outgoing', '발신'),
                const SizedBox(width: 6),
                _chip('missed', '부재중'),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(child: Text(_error!, textAlign: TextAlign.center))
                    : list.isEmpty
                        ? const Center(child: Text('표시할 통화 기록이 없습니다.'))
                        : ListView.separated(
                            itemCount: list.length,
                            separatorBuilder: (_, __) => const Divider(height: 1),
                            itemBuilder: (ctx, idx) {
                              final e = list[idx];
                              final phone = formatKoreanPhone(e.number ?? '');
                              final name = (e.name ?? '').trim();
                              final dateStr = _formatTs(e.timestamp);
                              return ListTile(
                                leading: CircleAvatar(backgroundColor: Colors.grey.shade100, child: _typeIcon(e.callType)),
                                title: Text(name.isNotEmpty ? name : phone, style: const TextStyle(fontWeight: FontWeight.w600)),
                                subtitle: Text(name.isNotEmpty ? '$phone · $dateStr' : dateStr, style: const TextStyle(fontSize: 12)),
                                trailing: ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: kDaonRed,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                    minimumSize: Size.zero,
                                  ),
                                  onPressed: () => Navigator.pop(
                                    context,
                                    SelectedCallContact(
                                      name: name,
                                      phone: phone,
                                      callType: e.callType,
                                      callDate: e.timestamp != null ? DateTime.fromMillisecondsSinceEpoch(e.timestamp!) : null,
                                    ),
                                  ),
                                  child: const Text('선택', style: TextStyle(fontSize: 12)),
                                ),
                                onTap: () => Navigator.pop(
                                  context,
                                  SelectedCallContact(
                                    name: name,
                                    phone: phone,
                                    callType: e.callType,
                                    callDate: e.timestamp != null ? DateTime.fromMillisecondsSinceEpoch(e.timestamp!) : null,
                                  ),
                                ),
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String val, String label) {
    final active = _filter == val;
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      selected: active,
      selectedColor: kDaonChipActive,
      onSelected: (_) => setState(() => _filter = val),
      visualDensity: VisualDensity.compact,
    );
  }
}

class IncomingCallOverlayWidget extends StatefulWidget {
  const IncomingCallOverlayWidget({super.key});

  @override
  State<IncomingCallOverlayWidget> createState() => _IncomingCallOverlayWidgetState();
}

class _IncomingCallOverlayWidgetState extends State<IncomingCallOverlayWidget> {
  Map<String, dynamic> _data = {
    'found': false,
    'type': '수신',
    'name': '전화 수신 중...',
    'phone': '',
    'address': '',
    'symptom': '',
    'visitDate': '',
    'payment': '',
    'price': 0,
    'netProfit': 0,
  };

  @override
  void initState() {
    super.initState();
    FlutterOverlayWindow.overlayListener.listen((event) {
      if (event is String) {
        try {
          final parsed = jsonDecode(event) as Map<String, dynamic>;
          if (mounted) setState(() => _data = parsed);
        } catch (_) {}
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bool found = _data['found'] == true;
    final String name = (_data['name'] ?? '').toString();
    final String phone = (_data['phone'] ?? '').toString();
    final String address = (_data['address'] ?? '').toString();
    final String symptom = (_data['symptom'] ?? '').toString();
    final String visitDate = (_data['visitDate'] ?? '').toString();
    final String payment = (_data['payment'] ?? '').toString();
    final int price = (_data['price'] is int) ? _data['price'] as int : 0;
    final int netProfit = (_data['netProfit'] is int) ? _data['netProfit'] as int : 0;

    return Material(
      color: Colors.transparent,
      child: Center(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: kDaonRed, width: 2),
            boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 16)],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                color: kDaonRed,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  children: [
                    const Icon(Icons.phone_in_talk, color: Colors.white, size: 18),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text('다온시스템 수신 알림',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13.5)),
                    ),
                    InkWell(
                      onTap: () => FlutterOverlayWindow.closeOverlay(),
                      child: const Icon(Icons.close, color: Colors.white, size: 20),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(name,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                              overflow: TextOverflow.ellipsis),
                        ),
                        if (found && payment.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(color: const Color(0xFFFDECEC), borderRadius: BorderRadius.circular(6)),
                            child: Text(payment, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: kDaonRed)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(phone, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: kDaonRed)),
                    if (found) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(10)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('최근 방문: $visitDate · $address', style: const TextStyle(fontSize: 12)),
                            if (symptom.isNotEmpty) Text('수리 내역: $symptom', style: const TextStyle(fontSize: 12)),
                            Text('청구 ${kMoneyFmt.format(price)}원 | 순수익 ${kMoneyFmt.format(netProfit)}원',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                    ] else ...[
                      const SizedBox(height: 8),
                      Text('미등록 고객 번호입니다. 통화 후 앱의 [통화목록에서 추가]로 바로 등록하세요.',
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                    ],
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: kDaonRed, foregroundColor: Colors.white),
                        onPressed: () => FlutterOverlayWindow.closeOverlay(),
                        child: const Text('팝업 닫기'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
