import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb && (Platform.isWindows || Platform.isLinux)) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
  runApp(const SmartSaveApp());
}

class SmartSaveApp extends StatelessWidget {
  const SmartSaveApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'SmartSave Life',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      home: const SplashScreen(),
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  Timer? _navigationTimer;

  @override
  void initState() {
    super.initState();
    _navigationTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const HomeScreen()),
        );
      }
    });
  }

  @override
  void dispose() {
    _navigationTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.teal,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.savings, size: 80, color: Colors.white),
            SizedBox(height: 20),
            Text(
              'SmartSave Life',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Data Model & Categories
// ---------------------------------------------------------------------------

class AppCategories {
  static const List<String> expense = [
    'Groceries',
    'Utilities',
    'Dining',
    'Rent',
    'Transport',
    'Shopping',
    'Healthcare',
    'Other',
  ];

  static const List<String> income = [
    'Salary',
    'Freelance',
    'Investment',
    'Gift',
    'Other',
  ];
}

class TransactionItem {
  const TransactionItem({
    required this.id,
    required this.title,
    required this.amount,
    required this.isIncome,
    required this.category,
    required this.isBill,
    required this.createdAt,
  });

  final String id;
  final String title;
  final double amount;
  final bool isIncome;
  final String category;
  final bool isBill;
  final DateTime createdAt;

  TransactionItem copyWith({
    String? id,
    String? title,
    double? amount,
    bool? isIncome,
    String? category,
    bool? isBill,
    DateTime? createdAt,
  }) {
    return TransactionItem(
      id: id ?? this.id,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      isIncome: isIncome ?? this.isIncome,
      category: category ?? this.category,
      isBill: isBill ?? this.isBill,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'title': title,
      'amount': amount,
      'isIncome': isIncome ? 1 : 0,
      'category': category,
      'isBill': isBill ? 1 : 0,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory TransactionItem.fromMap(Map<String, Object?> map) {
    return TransactionItem(
      id: map['id'] as String,
      title: map['title'] as String,
      amount: (map['amount'] as num).toDouble(),
      isIncome: (map['isIncome'] as int) == 1,
      category: map['category'] as String,
      isBill: (map['isBill'] as int) == 1,
      createdAt: DateTime.parse(map['createdAt'] as String),
    );
  }
}

// ---------------------------------------------------------------------------
// SQLite Persistence Helper (Mobile + Windows FFI)
// ---------------------------------------------------------------------------

class DatabaseHelper {
  DatabaseHelper._();
  static final DatabaseHelper instance = DatabaseHelper._();

  static const _dbName = 'smartsave_life.db';
  static const _dbVersion = 1;
  static const _txTable = 'transactions';
  static const _settingsTable = 'settings';

  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;

    final String dbDir;
    if (!kIsWeb && (Platform.isWindows || Platform.isLinux)) {
      final supportDir = await getApplicationSupportDirectory();
      await supportDir.create(recursive: true);
      dbDir = supportDir.path;
    } else {
      dbDir = await getDatabasesPath();
    }

    final dbPath = p.join(dbDir, _dbName);
    _database = await openDatabase(
      dbPath,
      version: _dbVersion,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $_txTable (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            amount REAL NOT NULL,
            isIncome INTEGER NOT NULL,
            category TEXT NOT NULL,
            isBill INTEGER NOT NULL,
            createdAt TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE $_settingsTable (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
          )
        ''');
      },
    );
    return _database!;
  }

  Future<void> seedInitialDataIfNeeded() async {
    final db = await database;
    final seededRows = await db.query(
      _settingsTable,
      where: 'key = ?',
      whereArgs: ['seeded'],
    );
    if (seededRows.isNotEmpty) return;

    final now = DateTime.now();
    final initialItems = [
      TransactionItem(
        id: 'seed_1',
        title: 'Salary',
        amount: 8000.0,
        isIncome: true,
        category: 'Salary',
        isBill: false,
        createdAt: now.subtract(const Duration(days: 2)),
      ),
      TransactionItem(
        id: 'seed_2',
        title: 'Rent',
        amount: 1500.0,
        isIncome: false,
        category: 'Rent',
        isBill: false,
        createdAt: now.subtract(const Duration(days: 1)),
      ),
      TransactionItem(
        id: 'seed_3',
        title: 'Groceries',
        amount: 500.0,
        isIncome: false,
        category: 'Groceries',
        isBill: false,
        createdAt: now,
      ),
    ];

    await db.transaction((txn) async {
      for (final item in initialItems) {
        await txn.insert(
          _txTable,
          item.toMap(),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      await txn.insert(
        _settingsTable,
        {'key': 'seeded', 'value': '1'},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await txn.insert(
        _settingsTable,
        {'key': 'balance_offset', 'value': '0.0'},
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    });
  }

  Future<List<TransactionItem>> getTransactions() async {
    final db = await database;
    final rows = await db.query(_txTable, orderBy: 'createdAt DESC');
    return rows.map(TransactionItem.fromMap).toList();
  }

  Future<void> insertTransaction(TransactionItem item) async {
    final db = await database;
    // ConflictAlgorithm.abort guarantees daily scans never overwrite old entries.
    await db.insert(
      _txTable,
      item.toMap(),
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
  }

  Future<void> updateTransaction(TransactionItem item) async {
    final db = await database;
    await db.update(
      _txTable,
      item.toMap(),
      where: 'id = ?',
      whereArgs: [item.id],
    );
  }

  Future<void> deleteTransaction(String id) async {
    final db = await database;
    await db.delete(
      _txTable,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<double> getBalanceOffset() async {
    final db = await database;
    final rows = await db.query(
      _settingsTable,
      where: 'key = ?',
      whereArgs: ['balance_offset'],
    );
    if (rows.isEmpty) return 0.0;
    return double.tryParse(rows.first['value'] as String) ?? 0.0;
  }

  Future<void> setBalanceOffset(double offset) async {
    final db = await database;
    await db.insert(
      _settingsTable,
      {'key': 'balance_offset', 'value': offset.toString()},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}

// ---------------------------------------------------------------------------
// Receipt OCR Service (Windows Built-in OCR + Mobile ML Kit)
// ---------------------------------------------------------------------------

class ReceiptScanResult {
  const ReceiptScanResult({
    required this.rawText,
    this.totalAmount,
    this.merchantTitle,
  });

  final String rawText;
  final double? totalAmount;
  final String? merchantTitle;
}

class ReceiptScannerService {
  static Future<ReceiptScanResult> scanReceipt(String filePath) async {
    if (!kIsWeb && Platform.isWindows) {
      return _scanWithWindowsOcr(filePath);
    }
    return _scanWithMlKit(filePath);
  }

  static Future<ReceiptScanResult> _scanWithWindowsOcr(String filePath) async {
    final tempDir = await getTemporaryDirectory();
    final scriptFile = File(
      p.join(
        tempDir.path,
        'smartsave_ocr_${DateTime.now().microsecondsSinceEpoch}.ps1',
      ),
    );

    const psScript = r'''
param([string]$ImagePath)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

Add-Type -AssemblyName System.Runtime.WindowsRuntime
$null = [Windows.Storage.StorageFile, Windows.Storage, ContentType=WindowsRuntime]
$null = [Windows.Storage.FileAccessMode, Windows.Storage, ContentType=WindowsRuntime]
$null = [Windows.Storage.Streams.IRandomAccessStream, Windows.Storage.Streams, ContentType=WindowsRuntime]
$null = [Windows.Graphics.Imaging.BitmapDecoder, Windows.Graphics.Imaging, ContentType=WindowsRuntime]
$null = [Windows.Graphics.Imaging.SoftwareBitmap, Windows.Graphics.Imaging, ContentType=WindowsRuntime]
$null = [Windows.Media.Ocr.OcrEngine, Windows.Media.Ocr, ContentType=WindowsRuntime]
$null = [Windows.Media.Ocr.OcrResult, Windows.Media.Ocr, ContentType=WindowsRuntime]

$getAwaiter = [WindowsRuntimeSystemExtensions].GetMember('GetAwaiter').Where({
  $PSItem.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
}, 'First')[0]

function Await($AsyncTask, $ResultType) {
  $getAwaiter.MakeGenericMethod($ResultType).Invoke($null, @($AsyncTask)).GetResult()
}

$fullPath = [System.IO.Path]::GetFullPath($ImagePath)
$storageFile = Await ([Windows.Storage.StorageFile]::GetFileFromPathAsync($fullPath)) ([Windows.Storage.StorageFile])
$stream = Await ($storageFile.OpenAsync([Windows.Storage.FileAccessMode]::Read)) ([Windows.Storage.Streams.IRandomAccessStream])
try {
  $decoder = Await ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($stream)) ([Windows.Graphics.Imaging.BitmapDecoder])
  $bitmap = Await ($decoder.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])
  try {
    $ocrEngine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()
    if ($null -eq $ocrEngine) {
      $langs = [Windows.Media.Ocr.OcrEngine]::AvailableRecognizerLanguages
      if ($langs.Count -gt 0) {
        $ocrEngine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromLanguage($langs[0])
      }
    }
    if ($null -eq $ocrEngine) {
      throw 'No Windows OCR language pack found. Enable an OCR language in Windows Settings > Time & Language.'
    }
    $ocrResult = Await ($ocrEngine.RecognizeAsync($bitmap)) ([Windows.Media.Ocr.OcrResult])
    foreach ($line in $ocrResult.Lines) {
      Write-Output $line.Text
    }
  } finally {
    if ($null -ne $bitmap) { $bitmap.Dispose() }
  }
} finally {
  if ($null -ne $stream) { $stream.Dispose() }
}
''';

    await scriptFile.writeAsString(psScript, encoding: utf8);
    try {
      final result = await Process.run(
        'powershell.exe',
        [
          '-NoProfile',
          '-NonInteractive',
          '-ExecutionPolicy',
          'Bypass',
          '-File',
          scriptFile.path,
          '-ImagePath',
          filePath,
        ],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );

      if (result.exitCode != 0) {
        final err = result.stderr.toString().trim();
        throw Exception(
          err.isNotEmpty ? err : 'Windows OCR exited with code ${result.exitCode}',
        );
      }

      final rawText = result.stdout.toString();
      final rows = const LineSplitter()
          .convert(rawText)
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList();

      return ReceiptScanResult(
        rawText: rawText,
        totalAmount: _extractTotalAmountFromRows(rows),
        merchantTitle: _extractMerchantFromRows(rows),
      );
    } finally {
      if (await scriptFile.exists()) {
        await scriptFile.delete();
      }
    }
  }

  static Future<ReceiptScanResult> _scanWithMlKit(String filePath) async {
    final inputImage = InputImage.fromFilePath(filePath);
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);

    try {
      final recognizedText = await recognizer.processImage(inputImage);
      final rows = _buildVisualRows(recognizedText);
      return ReceiptScanResult(
        rawText: recognizedText.text,
        totalAmount: _extractTotalAmountFromRows(rows),
        merchantTitle: _extractMerchantFromRows(rows),
      );
    } finally {
      await recognizer.close();
    }
  }

  static List<String> _buildVisualRows(RecognizedText recognizedText) {
    final allLines = <TextLine>[];
    for (final block in recognizedText.blocks) {
      allLines.addAll(block.lines);
    }
    if (allLines.isEmpty) {
      return recognizedText.text.split('\n');
    }

    allLines.sort(
      (a, b) => a.boundingBox.center.dy.compareTo(b.boundingBox.center.dy),
    );

    final rows = <List<TextLine>>[];
    for (final line in allLines) {
      final lineHeight =
          line.boundingBox.height > 0 ? line.boundingBox.height : 20.0;
      if (rows.isEmpty) {
        rows.add([line]);
      } else {
        final lastRow = rows.last;
        final refY = lastRow.first.boundingBox.center.dy;
        if ((line.boundingBox.center.dy - refY).abs() <= lineHeight * 0.65) {
          lastRow.add(line);
        } else {
          rows.add([line]);
        }
      }
    }

    return rows.map((row) {
      row.sort(
        (a, b) => a.boundingBox.left.compareTo(b.boundingBox.left),
      );
      return row.map((l) => l.text).join(' ');
    }).toList();
  }

  static double? _extractTotalAmountFromRows(List<String> rows) {
    final totalKeywordRegex = RegExp(
      r'\b(grand\s*total|total\s*due|amount\s*due|balance\s*due|net\s*total|totale|total|tot\.?)\b',
      caseSensitive: false,
    );
    final subtotalRegex = RegExp(
      r'\b(sub[\s-]*total|subtotale)\b',
      caseSensitive: false,
    );

    final keywordAmounts = <double>[];
    for (int i = 0; i < rows.length; i++) {
      final row = rows[i];
      if (subtotalRegex.hasMatch(row)) continue;

      if (totalKeywordRegex.hasMatch(row)) {
        final amountsInRow = _extractAmountsFromText(row);
        if (amountsInRow.isNotEmpty) {
          keywordAmounts.add(amountsInRow.last);
        } else if (i + 1 < rows.length) {
          final nextRowAmounts = _extractAmountsFromText(rows[i + 1]);
          if (nextRowAmounts.isNotEmpty) {
            keywordAmounts.add(nextRowAmounts.last);
          }
        }
      }
    }

    if (keywordAmounts.isNotEmpty) {
      return keywordAmounts.last;
    }

    final allAmounts = <double>[];
    for (final row in rows) {
      allAmounts.addAll(_extractAmountsFromText(row));
    }
    if (allAmounts.isEmpty) return null;

    allAmounts.sort();
    return allAmounts.last;
  }

  static List<double> _extractAmountsFromText(String text) {
    final amountRegex = RegExp(
      r'(?:[\$€£]\s*)?(\d{1,3}(?:[.,]\d{3})*[.,]\d{2}|\d+[.,]\d{2})',
    );
    final results = <double>[];
    for (final match in amountRegex.allMatches(text)) {
      final raw = match.group(1);
      if (raw == null) continue;
      final parsed = _parseFlexibleDecimal(raw);
      if (parsed != null && parsed > 0 && parsed < 1000000) {
        results.add(parsed);
      }
    }
    return results;
  }

  static double? _parseFlexibleDecimal(String raw) {
    final lastDot = raw.lastIndexOf('.');
    final lastComma = raw.lastIndexOf(',');

    String normalized = raw;
    if (lastComma > lastDot) {
      normalized = raw.replaceAll('.', '').replaceAll(',', '.');
    } else if (lastDot > lastComma) {
      normalized = raw.replaceAll(',', '');
    }
    return double.tryParse(normalized);
  }

  static String? _extractMerchantFromRows(List<String> rows) {
    for (final row in rows) {
      final text = row.trim();
      final hasLetters = RegExp(r'[a-zA-Z]{3,}').hasMatch(text);
      if (hasLetters && text.length >= 3 && text.length <= 28) {
        return text;
      }
    }
    return null;
  }
}

// ---------------------------------------------------------------------------
// Home Screen
// ---------------------------------------------------------------------------

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final DatabaseHelper _db = DatabaseHelper.instance;
  final TextEditingController _balanceController = TextEditingController();
  final ImagePicker _imagePicker = ImagePicker();

  List<TransactionItem> _transactions = [];
  double _balance = 0.0;
  double _balanceOffset = 0.0;
  bool _isLoading = true;
  bool _isScanning = false;
  int _idSequence = 0;

  @override
  void initState() {
    super.initState();
    _loadPersistedData();
  }

  @override
  void dispose() {
    _balanceController.dispose();
    super.dispose();
  }

  double _computeIncome(List<TransactionItem> items) => items
      .where((t) => t.isIncome)
      .fold(0.0, (sum, t) => sum + t.amount);

  double _computeExpenses(List<TransactionItem> items) => items
      .where((t) => !t.isIncome)
      .fold(0.0, (sum, t) => sum + t.amount);

  double get income => _computeIncome(_transactions);
  double get expenses => _computeExpenses(_transactions);

  List<TransactionItem> get _todaysScannedBills {
    final now = DateTime.now();
    return _transactions.where((t) {
      return t.isBill &&
          t.createdAt.year == now.year &&
          t.createdAt.month == now.month &&
          t.createdAt.day == now.day;
    }).toList();
  }

  String _generateUniqueId() {
    return '${DateTime.now().microsecondsSinceEpoch}_${_idSequence++}';
  }

  Future<void> _loadPersistedData() async {
    await _db.seedInitialDataIfNeeded();
    final items = await _db.getTransactions();
    final offset = await _db.getBalanceOffset();

    if (!mounted) return;
    setState(() {
      _transactions = items;
      _balanceOffset = offset;
      _balance = offset + _computeIncome(items) - _computeExpenses(items);
      _isLoading = false;
    });
  }

  Future<void> _updateBalance() async {
    final newBalance = double.tryParse(_balanceController.text.trim());
    if (newBalance == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid number.')),
      );
      return;
    }

    final newOffset = newBalance - (income - expenses);
    await _db.setBalanceOffset(newOffset);

    if (!mounted) return;
    setState(() {
      _balanceOffset = newOffset;
      _balance = newBalance;
    });

    _balanceController.clear();
    FocusScope.of(context).unfocus();
  }

  Future<void> _addTransaction(TransactionItem item) async {
    await _db.insertTransaction(item);
    if (!mounted) return;

    setState(() {
      _transactions = [item, ..._transactions];
      _balance = _balanceOffset + income - expenses;
    });
  }

  Future<void> _editTransaction(TransactionItem updatedItem) async {
    await _db.updateTransaction(updatedItem);
    if (!mounted) return;

    setState(() {
      final index = _transactions.indexWhere((t) => t.id == updatedItem.id);
      if (index != -1) {
        final updatedList = List<TransactionItem>.from(_transactions);
        updatedList[index] = updatedItem;
        _transactions = updatedList;
        _balance = _balanceOffset + income - expenses;
      }
    });
  }

  Future<void> _deleteTransaction(TransactionItem item) async {
    await _db.deleteTransaction(item.id);
    if (!mounted) return;

    setState(() {
      _transactions = _transactions.where((t) => t.id != item.id).toList();
      _balance = _balanceOffset + income - expenses;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Deleted "${item.title}"'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => _addTransaction(item),
        ),
      ),
    );
  }

  Future<void> _confirmDelete(TransactionItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(item.isBill ? 'Delete Scanned Bill' : 'Delete Transaction'),
        content: Text(
          'Remove "${item.title}" (\$${item.amount.toStringAsFixed(2)})?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _deleteTransaction(item);
    }
  }

  Future<void> _showTransactionDialog({TransactionItem? existing}) async {
    if (!mounted) return;
    final result = await showDialog<TransactionItem>(
      context: context,
      builder: (context) => _TransactionFormDialog(
        existing: existing,
        generateId: _generateUniqueId,
      ),
    );

    if (result == null) return;
    if (existing == null) {
      await _addTransaction(result);
    } else {
      await _editTransaction(result);
    }
  }

  Future<void> _startScanFlow() async {
    final selection =
        await showModalBottomSheet<({String category, ImageSource source})>(
      context: context,
      isScrollControlled: true,
      builder: (context) => const _ScanCategorySheet(),
    );

    if (selection == null) return;
    await _scanAndSaveBill(selection.category, selection.source);
  }

  Future<void> _scanAndSaveBill(String category, ImageSource source) async {
    try {
      final XFile? pickedFile = await _imagePicker.pickImage(
        source: source,
        imageQuality: 85,
      );
      if (pickedFile == null) return;

      if (!mounted) return;
      setState(() => _isScanning = true);

      final result = await ReceiptScannerService.scanReceipt(pickedFile.path);

      if (!mounted) return;
      setState(() => _isScanning = false);

      if (result.totalAmount != null && result.totalAmount! > 0) {
        final newBill = TransactionItem(
          id: _generateUniqueId(),
          title: result.merchantTitle ?? '$category Bill',
          amount: result.totalAmount!,
          isIncome: false,
          category: category,
          isBill: true,
          createdAt: DateTime.now(),
        );

        await _addTransaction(newBill);

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Scanned \$${newBill.amount.toStringAsFixed(2)} added to $category',
            ),
            action: SnackBarAction(
              label: 'Edit',
              onPressed: () => _showTransactionDialog(existing: newBill),
            ),
          ),
        );
      } else {
        final manualBill = await showDialog<TransactionItem>(
          context: context,
          builder: (context) => _TransactionFormDialog(
            initialCategory: category,
            initialIsBill: true,
            initialTitle: result.merchantTitle ?? '$category Bill',
            ocrFallbackNote: result.rawText.trim().isEmpty
                ? 'No text detected on the image. Please enter the total manually.'
                : 'Could not auto-detect total. Please enter it manually.',
            generateId: _generateUniqueId,
          ),
        );
        if (manualBill != null) {
          await _addTransaction(manualBill);
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isScanning = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Receipt scan failed: $e')),
      );
    }
  }

  String _formatDate(DateTime dt) {
    final now = DateTime.now();
    final isToday =
        dt.year == now.year && dt.month == now.month && dt.day == now.day;
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    if (isToday) return 'Today $hh:$mm';
    return '${dt.month}/${dt.day}/${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    final formattedBalance = _balance < 0
        ? '-\$${_balance.abs().toStringAsFixed(2)}'
        : '\$${_balance.toStringAsFixed(2)}';

    final todayBills = _todaysScannedBills;
    final todayBillsTotal =
        todayBills.fold<double>(0.0, (sum, item) => sum + item.amount);

    return Scaffold(
      appBar: AppBar(
        title: const Text('SmartSave Life'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Scan Bill / Receipt',
            onPressed: _isScanning ? null : _startScanFlow,
            icon: const Icon(Icons.document_scanner_outlined),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Stack(
              children: [
                Column(
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      color: Colors.teal.shade50,
                      child: Column(
                        children: [
                          const Text(
                            'Total Balance',
                            style: TextStyle(fontSize: 15, color: Colors.black54),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            formattedBalance,
                            style: TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.bold,
                              color: _balance < 0
                                  ? Colors.red.shade700
                                  : Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _balanceController,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                    decimal: true,
                                    signed: true,
                                  ),
                                  textInputAction: TextInputAction.done,
                                  onSubmitted: (_) => _updateBalance(),
                                  decoration: InputDecoration(
                                    hintText: 'Set running balance',
                                    prefixText: '\$ ',
                                    isDense: true,
                                    filled: true,
                                    fillColor: Colors.white,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              ElevatedButton(
                                onPressed: _updateBalance,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.teal,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 13,
                                  ),
                                ),
                                child: const Text('Update'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              Column(
                                children: [
                                  const Text(
                                    'Income',
                                    style: TextStyle(color: Colors.green),
                                  ),
                                  Text(
                                    '+\$${income.toStringAsFixed(2)}',
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.green,
                                    ),
                                  ),
                                ],
                              ),
                              Column(
                                children: [
                                  const Text(
                                    'Expense',
                                    style: TextStyle(color: Colors.red),
                                  ),
                                  Text(
                                    '-\$${expenses.toStringAsFixed(2)}',
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.red,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          if (todayBills.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.teal.shade100,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                "Today's Scanned Bills: \$${todayBillsTotal.toStringAsFixed(2)} (${todayBills.length} ${todayBills.length == 1 ? 'bill' : 'bills'})",
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.teal.shade900,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    Expanded(
                      child: _transactions.isEmpty
                          ? const Center(
                              child: Text(
                                'No transactions yet. Tap + or Scan Bill.',
                                style: TextStyle(color: Colors.black54),
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.only(bottom: 88),
                              itemCount: _transactions.length,
                              separatorBuilder: (context, index) =>
                                  const Divider(height: 1),
                              itemBuilder: (context, index) {
                                final item = _transactions[index];
                                return Dismissible(
                                  key: ValueKey(item.id),
                                  direction: DismissDirection.endToStart,
                                  background: Container(
                                    color: Colors.red.shade600,
                                    alignment: Alignment.centerRight,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                    ),
                                    child: const Icon(
                                      Icons.delete,
                                      color: Colors.white,
                                    ),
                                  ),
                                  onDismissed: (_) => _deleteTransaction(item),
                                  child: ListTile(
                                    onTap: () =>
                                        _showTransactionDialog(existing: item),
                                    leading: CircleAvatar(
                                      backgroundColor: item.isIncome
                                          ? Colors.green.shade50
                                          : (item.isBill
                                              ? Colors.teal.shade50
                                              : Colors.red.shade50),
                                      child: Icon(
                                        item.isBill
                                            ? Icons.receipt_long
                                            : (item.isIncome
                                                ? Icons.arrow_downward
                                                : Icons.arrow_upward),
                                        color: item.isIncome
                                            ? Colors.green
                                            : (item.isBill
                                                ? Colors.teal
                                                : Colors.red),
                                      ),
                                    ),
                                    title: Text(
                                      item.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    subtitle: Text(
                                      '${item.category} • ${_formatDate(item.createdAt)}'
                                      '${item.isBill ? ' • Bill' : ''}',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          '${item.isIncome ? '+' : '-'}\$${item.amount.toStringAsFixed(2)}',
                                          style: TextStyle(
                                            color: item.isIncome
                                                ? Colors.green
                                                : Colors.red,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 15,
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: 'Edit',
                                          icon: const Icon(
                                            Icons.edit_outlined,
                                            size: 20,
                                          ),
                                          onPressed: () =>
                                              _showTransactionDialog(
                                            existing: item,
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: 'Delete',
                                          icon: Icon(
                                            Icons.delete_outline,
                                            size: 20,
                                            color: Colors.red.shade700,
                                          ),
                                          onPressed: () => _confirmDelete(item),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
                if (_isScanning)
                  Container(
                    color: Colors.black45,
                    child: const Center(
                      child: Card(
                        child: Padding(
                          padding: EdgeInsets.all(20),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircularProgressIndicator(),
                              SizedBox(height: 12),
                              Text('Scanning receipt with OCR...'),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
      floatingActionButton: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FloatingActionButton.extended(
            heroTag: 'scan_bill_fab',
            onPressed: _isScanning ? null : _startScanFlow,
            backgroundColor: Colors.teal.shade700,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.document_scanner),
            label: const Text('Scan Bill'),
          ),
          const SizedBox(width: 12),
          FloatingActionButton(
            heroTag: 'add_tx_fab',
            onPressed: () => _showTransactionDialog(),
            backgroundColor: const Color(0xFF00796B),
            foregroundColor: Colors.white,
            child: const Icon(Icons.add),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Category & Image Source Bottom Sheet for Scanning
// ---------------------------------------------------------------------------

class _ScanCategorySheet extends StatefulWidget {
  const _ScanCategorySheet();

  @override
  State<_ScanCategorySheet> createState() => _ScanCategorySheetState();
}

class _ScanCategorySheetState extends State<_ScanCategorySheet> {
  String _selectedCategory = AppCategories.expense.first;

  bool get _supportsCamera =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Scan Receipt / Bill',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              _supportsCamera
                  ? 'Select a category, then choose camera or gallery:'
                  : 'Select a category, then choose a receipt image file:',
              style: const TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: AppCategories.expense.map((cat) {
                return ChoiceChip(
                  label: Text(cat),
                  selected: _selectedCategory == cat,
                  onSelected: (_) => setState(() => _selectedCategory = cat),
                );
              }).toList(),
            ),
            const SizedBox(height: 20),
            if (_supportsCamera)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.pop(
                        context,
                        (
                          category: _selectedCategory,
                          source: ImageSource.gallery,
                        ),
                      ),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Gallery'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => Navigator.pop(
                        context,
                        (
                          category: _selectedCategory,
                          source: ImageSource.camera,
                        ),
                      ),
                      icon: const Icon(Icons.camera_alt_outlined),
                      label: const Text('Camera'),
                    ),
                  ),
                ],
              )
            else
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => Navigator.pop(
                    context,
                    (
                      category: _selectedCategory,
                      source: ImageSource.gallery,
                    ),
                  ),
                  icon: const Icon(Icons.upload_file_outlined),
                  label: const Text('Select Receipt Image'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Add / Edit Transaction & Bill Dialog
// ---------------------------------------------------------------------------

class _TransactionFormDialog extends StatefulWidget {
  const _TransactionFormDialog({
    this.existing,
    this.initialCategory,
    this.initialIsBill = false,
    this.initialTitle,
    this.ocrFallbackNote,
    required this.generateId,
  });

  final TransactionItem? existing;
  final String? initialCategory;
  final bool initialIsBill;
  final String? initialTitle;
  final String? ocrFallbackNote;
  final String Function() generateId;

  @override
  State<_TransactionFormDialog> createState() => _TransactionFormDialogState();
}

class _TransactionFormDialogState extends State<_TransactionFormDialog> {
  late final TextEditingController _titleController;
  late final TextEditingController _amountController;
  late bool _isIncome;
  late bool _isBill;
  late String _selectedCategory;
  String? _errorText;

  List<String> get _availableCategories =>
      _isIncome ? AppCategories.income : AppCategories.expense;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _isIncome = existing?.isIncome ?? false;
    _isBill = existing?.isBill ?? widget.initialIsBill;

    _titleController = TextEditingController(
      text: existing?.title ?? widget.initialTitle ?? '',
    );
    _amountController = TextEditingController(
      text: existing != null ? existing.amount.toStringAsFixed(2) : '',
    );

    final desiredCategory = existing?.category ??
        widget.initialCategory ??
        _availableCategories.first;
    _selectedCategory = _availableCategories.contains(desiredCategory)
        ? desiredCategory
        : _availableCategories.first;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  void _toggleIncome(bool val) {
    setState(() {
      _isIncome = val;
      if (val) _isBill = false;
      if (!_availableCategories.contains(_selectedCategory)) {
        _selectedCategory = _availableCategories.first;
      }
    });
  }

  void _submit() {
    final title = _titleController.text.trim();
    final normalizedAmount =
        _amountController.text.trim().replaceAll(',', '.');
    final amount = double.tryParse(normalizedAmount);

    if (title.isEmpty) {
      setState(() => _errorText = 'Please enter a title.');
      return;
    }
    if (amount == null || amount <= 0) {
      setState(() => _errorText = 'Please enter an amount greater than 0.');
      return;
    }

    final existing = widget.existing;
    final item = existing != null
        ? existing.copyWith(
            title: title,
            amount: amount,
            isIncome: _isIncome,
            category: _selectedCategory,
            isBill: _isBill,
          )
        : TransactionItem(
            id: widget.generateId(),
            title: title,
            amount: amount,
            isIncome: _isIncome,
            category: _selectedCategory,
            isBill: _isBill,
            createdAt: DateTime.now(),
          );

    Navigator.pop(context, item);
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existing != null;
    final dialogTitle = isEditing
        ? (_isBill ? 'Edit Scanned Bill' : 'Edit Transaction')
        : (_isBill ? 'Add Bill' : 'Add Transaction');

    return AlertDialog(
      title: Text(dialogTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.ocrFallbackNote != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.amber.shade300),
                ),
                child: Text(
                  widget.ocrFallbackNote!,
                  style: TextStyle(fontSize: 12, color: Colors.amber.shade900),
                ),
              ),
            ],
            TextField(
              controller: _titleController,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Title'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _amountController,
              decoration: const InputDecoration(
                labelText: 'Amount',
                prefixText: '\$ ',
              ),
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 12),
            InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Category',
                border: OutlineInputBorder(),
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  isExpanded: true,
                  value: _selectedCategory,
                  items: _availableCategories
                      .map(
                        (cat) => DropdownMenuItem(
                          value: cat,
                          child: Text(cat),
                        ),
                      )
                      .toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedCategory = val);
                    }
                  },
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Expense'),
                Switch(
                  value: _isIncome,
                  onChanged: _toggleIncome,
                ),
                const Text('Income'),
              ],
            ),
            if (!_isIncome)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Mark as Bill / Receipt'),
                value: _isBill,
                onChanged: (val) => setState(() => _isBill = val ?? false),
              ),
            if (_errorText != null) ...[
              const SizedBox(height: 8),
              Text(
                _errorText!,
                style: TextStyle(color: Colors.red.shade700, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: Text(isEditing ? 'Save' : 'Add'),
        ),
      ],
    );
  }
}