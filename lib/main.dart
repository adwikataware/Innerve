import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';

void main() {
  runApp(const CyberGuardVictimApp());
}

class CyberGuardVictimApp extends StatelessWidget {
  const CyberGuardVictimApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CyberGuard Protection',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1a237e),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      home: const HomePage(),
    );
  }
}

// ==================== MODELS ====================

class Incident {
  final int? id;
  final String sender;
  final String message;
  final String platform;
  final String severity;
  final int frequency;
  final String screenshotPath;
  final DateTime timestamp;

  Incident({
    this.id,
    required this.sender,
    required this.message,
    required this.platform,
    required this.severity,
    required this.frequency,
    required this.screenshotPath,
    required this.timestamp,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'sender': sender,
      'message': message,
      'platform': platform,
      'severity': severity,
      'frequency': frequency,
      'screenshotPath': screenshotPath,
      'timestamp': timestamp.toIso8601String(),
    };
  }

  factory Incident.fromMap(Map<String, dynamic> map) {
    return Incident(
      id: map['id'],
      sender: map['sender'],
      message: map['message'],
      platform: map['platform'],
      severity: map['severity'],
      frequency: map['frequency'],
      screenshotPath: map['screenshotPath'],
      timestamp: DateTime.parse(map['timestamp']),
    );
  }
}

// ==================== DATABASE SERVICE ====================

class DatabaseService {
  static Database? _database;

  static Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB();
    return _database!;
  }

  static Future<Database> _initDB() async {
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, 'cyberguard.db');

    return await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE incidents(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            sender TEXT,
            message TEXT,
            platform TEXT,
            severity TEXT,
            frequency INTEGER,
            screenshotPath TEXT,
            timestamp TEXT
          )
        ''');
      },
    );
  }

  static Future<int> insertIncident(Incident incident) async {
    final db = await database;
    return await db.insert('incidents', incident.toMap());
  }

  static Future<List<Incident>> getAllIncidents() async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'incidents',
      orderBy: 'timestamp DESC',
    );
    return List.generate(maps.length, (i) => Incident.fromMap(maps[i]));
  }

  static Future<int> getFrequencyBySender(String sender) async {
    final db = await database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM incidents WHERE sender = ?',
      [sender],
    );
    return (result.first['count'] as int) + 1;
  }

  static Future<List<Incident>> getIncidentsBySender(String sender) async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'incidents',
      where: 'sender = ?',
      whereArgs: [sender],
      orderBy: 'timestamp DESC',
    );
    return List.generate(maps.length, (i) => Incident.fromMap(maps[i]));
  }

  static Future<void> clearAllIncidents() async {
    final db = await database;
    await db.delete('incidents');
  }
}

// ==================== SEVERITY CLASSIFIER ====================

class SeverityClassifier {
  static const Map<String, List<String>> keywords = {
    'HIGH': [
      'die', 'kill', 'death', 'suicide', 'disappear', 'end your life',
      'nobody would care', 'better off without', 'burden', 'worthless',
      'useless', 'hate yourself', 'kys', 'neck yourself', 'jump off',
      'cut yourself', 'nobody loves', 'waste of space', 'should die',
    ],
    'MEDIUM': [
      'ugly', 'fat', 'stupid', 'dumb', 'idiot', 'hate you', 'loser',
      'pathetic', 'nobody likes you', 'no friends', 'disgusting',
      'freak', 'weirdo', 'retard', 'trash', 'garbage', 'pig',
      'cow', 'slut', 'whore', 'bitch', 'bastard',
    ],
    'LOW': [
      'weird', 'awkward', 'cringe', 'lol you', 'just kidding', 'jk',
      'lame', 'boring', 'annoying', 'shut up', 'go away', 'leave',
      'whatever', 'dont care', "don't care",
    ],
  };

  static String classify(String message) {
    final lowerMessage = message.toLowerCase();

    for (final keyword in keywords['HIGH']!) {
      if (lowerMessage.contains(keyword)) {
        return 'HIGH';
      }
    }

    for (final keyword in keywords['MEDIUM']!) {
      if (lowerMessage.contains(keyword)) {
        return 'MEDIUM';
      }
    }

    for (final keyword in keywords['LOW']!) {
      if (lowerMessage.contains(keyword)) {
        return 'LOW';
      }
    }

    return 'MEDIUM';
  }

  static Color getSeverityColor(String severity) {
    switch (severity) {
      case 'HIGH':
        return Colors.red;
      case 'MEDIUM':
        return Colors.orange;
      case 'LOW':
        return Colors.yellow.shade700;
      default:
        return Colors.grey;
    }
  }

  static String getRecommendedAction(String severity) {
    switch (severity) {
      case 'HIGH':
        return '📞 Contact your Guardian IMMEDIATELY';
      case 'MEDIUM':
        return '💬 Talk to Buddy for support';
      case 'LOW':
        return '📝 Logged for monitoring';
      default:
        return '📝 Incident recorded';
    }
  }
}

// ==================== REPORT GENERATOR ====================

class ReportGenerator {
  // Indian Cyber Crime Helpline
  static const String cyberCrimeEmail = 'cybercrime@nic.in';
  static const String cyberCrimeHelpline = '1930';
  static const String ncpcr = 'ncpcr@nic.in'; // National Commission for Protection of Child Rights

  static String generateSubject(Incident incident) {
    return 'Cyberbullying Complaint - ${incident.platform} - ${DateFormat('dd/MM/yyyy').format(incident.timestamp)}';
  }

  static String generateEmailBody(Incident incident, {List<Incident>? relatedIncidents}) {
    final dateFormat = DateFormat('dd MMMM yyyy, hh:mm a');
    final today = DateFormat('dd MMMM yyyy').format(DateTime.now());
    
    final buffer = StringBuffer();
    
    // Header
    buffer.writeln('To,');
    buffer.writeln('The Cyber Crime Cell,');
    buffer.writeln('Ministry of Home Affairs,');
    buffer.writeln('Government of India');
    buffer.writeln();
    buffer.writeln('Date: $today');
    buffer.writeln();
    
    // Subject
    buffer.writeln('Subject: Formal Complaint Regarding Cyberbullying/Online Harassment');
    buffer.writeln();
    
    // Salutation
    buffer.writeln('Respected Sir/Madam,');
    buffer.writeln();
    
    // Introduction
    buffer.writeln('I am writing to formally report an incident of cyberbullying/online harassment that I have been subjected to on social media. I request your immediate intervention and necessary action against the perpetrator under the applicable provisions of the Information Technology Act, 2000 and the Indian Penal Code.');
    buffer.writeln();
    
    // Incident Details Section
    buffer.writeln('═══════════════════════════════════════════');
    buffer.writeln('INCIDENT DETAILS');
    buffer.writeln('═══════════════════════════════════════════');
    buffer.writeln();
    buffer.writeln('Platform: ${incident.platform}');
    buffer.writeln('Perpetrator ID/Username: ${incident.sender}');
    buffer.writeln('Date & Time of Incident: ${dateFormat.format(incident.timestamp)}');
    buffer.writeln('Severity Level: ${incident.severity} (as classified by CyberGuard Protection System)');
    buffer.writeln();
    
    // Offensive Content
    buffer.writeln('═══════════════════════════════════════════');
    buffer.writeln('OFFENSIVE CONTENT RECEIVED');
    buffer.writeln('═══════════════════════════════════════════');
    buffer.writeln();
    buffer.writeln('Message: "${incident.message}"');
    buffer.writeln();
    
    // Pattern of Harassment (if multiple incidents)
    if (relatedIncidents != null && relatedIncidents.length > 1) {
      buffer.writeln('═══════════════════════════════════════════');
      buffer.writeln('PATTERN OF HARASSMENT');
      buffer.writeln('═══════════════════════════════════════════');
      buffer.writeln();
      buffer.writeln('This is not an isolated incident. The same perpetrator has sent ${relatedIncidents.length} harassing messages:');
      buffer.writeln();
      
      for (int i = 0; i < relatedIncidents.length && i < 5; i++) {
        final inc = relatedIncidents[i];
        buffer.writeln('${i + 1}. "${inc.message}"');
        buffer.writeln('   Date: ${dateFormat.format(inc.timestamp)}');
        buffer.writeln('   Severity: ${inc.severity}');
        buffer.writeln();
      }
      
      if (relatedIncidents.length > 5) {
        buffer.writeln('... and ${relatedIncidents.length - 5} more incidents documented.');
        buffer.writeln();
      }
    }
    
    // Evidence Section
    buffer.writeln('═══════════════════════════════════════════');
    buffer.writeln('EVIDENCE');
    buffer.writeln('═══════════════════════════════════════════');
    buffer.writeln();
    buffer.writeln('1. Screenshot evidence is attached with this email');
    buffer.writeln('2. All incidents have been logged with timestamps by CyberGuard Protection System');
    buffer.writeln('3. Digital evidence including metadata is preserved');
    buffer.writeln();
    
    // Legal Provisions
    buffer.writeln('═══════════════════════════════════════════');
    buffer.writeln('APPLICABLE LEGAL PROVISIONS');
    buffer.writeln('═══════════════════════════════════════════');
    buffer.writeln();
    buffer.writeln('The above actions may constitute offenses under:');
    buffer.writeln();
    buffer.writeln('• Section 66A of IT Act, 2000 - Sending offensive messages');
    buffer.writeln('• Section 67 of IT Act, 2000 - Publishing obscene material');
    buffer.writeln('• Section 507 of IPC - Criminal intimidation by anonymous communication');
    buffer.writeln('• Section 509 of IPC - Word, gesture or act intended to insult modesty');
    buffer.writeln('• Section 354D of IPC - Stalking');
    buffer.writeln('• POCSO Act, 2012 - If victim is a minor');
    buffer.writeln();
    
    // Impact Statement
    buffer.writeln('═══════════════════════════════════════════');
    buffer.writeln('IMPACT ON VICTIM');
    buffer.writeln('═══════════════════════════════════════════');
    buffer.writeln();
    buffer.writeln('The harassment has caused significant emotional distress, anxiety, and fear. Such behavior, if left unchecked, can have severe psychological consequences on the victim.');
    buffer.writeln();
    
    // Request
    buffer.writeln('═══════════════════════════════════════════');
    buffer.writeln('REQUEST');
    buffer.writeln('═══════════════════════════════════════════');
    buffer.writeln();
    buffer.writeln('I humbly request you to:');
    buffer.writeln();
    buffer.writeln('1. Register an FIR against the perpetrator');
    buffer.writeln('2. Identify the person behind the account "${incident.sender}"');
    buffer.writeln('3. Take appropriate legal action as per the law');
    buffer.writeln('4. Direct ${incident.platform} to preserve all evidence and provide user details');
    buffer.writeln('5. Issue necessary orders to prevent further harassment');
    buffer.writeln();
    
    // Declaration
    buffer.writeln('I hereby declare that the information provided above is true and correct to the best of my knowledge. I am willing to cooperate fully with the investigation.');
    buffer.writeln();
    
    // Closing
    buffer.writeln('Thanking you,');
    buffer.writeln('Yours faithfully,');
    buffer.writeln();
    buffer.writeln('[VICTIM NAME]');
    buffer.writeln('[PARENT/GUARDIAN NAME]');
    buffer.writeln('[CONTACT NUMBER]');
    buffer.writeln('[EMAIL ADDRESS]');
    buffer.writeln('[ADDRESS]');
    buffer.writeln();
    
    // Footer
    buffer.writeln('---');
    buffer.writeln('This report was generated by CyberGuard Protection System');
    buffer.writeln('Report ID: CG-${incident.timestamp.millisecondsSinceEpoch}');
    buffer.writeln('Helpline: 1930 (National Cyber Crime Helpline)');
    buffer.writeln('Website: https://cybercrime.gov.in');
    
    return buffer.toString();
  }

  static String generateParentNotification(Incident incident) {
    final dateFormat = DateFormat('dd MMMM yyyy, hh:mm a');
    
    final buffer = StringBuffer();
    
    buffer.writeln('⚠️ CYBERGUARD ALERT - MEDIUM SEVERITY');
    buffer.writeln();
    buffer.writeln('Dear Parent/Guardian,');
    buffer.writeln();
    buffer.writeln('CyberGuard has detected a potentially harmful message received by your child.');
    buffer.writeln();
    buffer.writeln('INCIDENT DETAILS:');
    buffer.writeln('• Platform: ${incident.platform}');
    buffer.writeln('• From: ${incident.sender}');
    buffer.writeln('• Time: ${dateFormat.format(incident.timestamp)}');
    buffer.writeln('• Message: "${incident.message}"');
    buffer.writeln('• Severity: ${incident.severity}');
    buffer.writeln('• Frequency: ${incident.frequency} messages from this sender');
    buffer.writeln();
    buffer.writeln('RECOMMENDED ACTIONS:');
    buffer.writeln('1. Have a calm conversation with your child');
    buffer.writeln('2. Document any additional incidents');
    buffer.writeln('3. Consider blocking the sender');
    buffer.writeln('4. Contact school counselor if needed');
    buffer.writeln();
    buffer.writeln('Screenshot evidence is attached.');
    buffer.writeln();
    buffer.writeln('---');
    buffer.writeln('CyberGuard Protection System');
    
    return buffer.toString();
  }

  static Future<void> openEmailForCyberCrime(Incident incident, {List<Incident>? relatedIncidents}) async {
    final subject = Uri.encodeComponent(generateSubject(incident));
    final body = Uri.encodeComponent(generateEmailBody(incident, relatedIncidents: relatedIncidents));
    
    final emailUri = Uri.parse('mailto:$cyberCrimeEmail?subject=$subject&body=$body');
    
    if (await canLaunchUrl(emailUri)) {
      await launchUrl(emailUri);
    } else {
      throw Exception('Could not launch email client');
    }
  }

  static Future<void> openEmailForParent(Incident incident, String parentEmail) async {
    final subject = Uri.encodeComponent('CyberGuard Alert - ${incident.severity} Severity Incident');
    final body = Uri.encodeComponent(generateParentNotification(incident));
    
    final emailUri = Uri.parse('mailto:$parentEmail?subject=$subject&body=$body');
    
    if (await canLaunchUrl(emailUri)) {
      await launchUrl(emailUri);
    } else {
      throw Exception('Could not launch email client');
    }
  }

  static Future<void> shareReport(Incident incident, {List<Incident>? relatedIncidents}) async {
    final report = generateEmailBody(incident, relatedIncidents: relatedIncidents);
    
    final files = <XFile>[];
    if (incident.screenshotPath.isNotEmpty && File(incident.screenshotPath).existsSync()) {
      files.add(XFile(incident.screenshotPath));
    }
    
    if (files.isNotEmpty) {
      await Share.shareXFiles(
        files,
        text: report,
        subject: generateSubject(incident),
      );
    } else {
      await Share.share(report, subject: generateSubject(incident));
    }
  }
}

// ==================== PLATFORM CHANNEL ====================

class AccessibilityChannel {
  static const platform = MethodChannel('com.cyberguard.victim/accessibility');
  
  static Future<bool> isAccessibilityEnabled() async {
    try {
      final result = await platform.invokeMethod('isAccessibilityEnabled');
      return result == true;
    } catch (e) {
      return false;
    }
  }
  
  static Future<void> openAccessibilitySettings() async {
    try {
      await platform.invokeMethod('openAccessibilitySettings');
    } catch (e) {
      debugPrint('Error opening settings: $e');
    }
  }
  
  static Future<bool> isOverlayPermissionGranted() async {
    try {
      final result = await platform.invokeMethod('isOverlayPermissionGranted');
      return result == true;
    } catch (e) {
      return false;
    }
  }
  
  static Future<void> requestOverlayPermission() async {
    try {
      await platform.invokeMethod('requestOverlayPermission');
    } catch (e) {
      debugPrint('Error requesting permission: $e');
    }
  }
  
  static void setMethodCallHandler(Function(MethodCall) handler) {
    platform.setMethodCallHandler((call) async {
      handler(call);
    });
  }
}

// ==================== HOME PAGE ====================

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  bool _accessibilityEnabled = false;
  bool _overlayEnabled = false;
  Timer? _statusTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkStatus();
    _startStatusCheck();
    _setupMethodChannel();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _statusTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkStatus();
    }
  }

  void _setupMethodChannel() {
    AccessibilityChannel.setMethodCallHandler((call) async {
      if (call.method == 'onIncidentDetected') {
        final data = Map<String, dynamic>.from(call.arguments);
        await _handleIncidentDetected(data);
      }
    });
  }

  Future<void> _handleIncidentDetected(Map<String, dynamic> data) async {
    final sender = data['sender'] as String? ?? 'Unknown';
    final message = data['message'] as String? ?? '';
    final platform = data['platform'] as String? ?? 'Unknown';
    final screenshotPath = data['screenshotPath'] as String? ?? '';
    final severity = SeverityClassifier.classify(message);
    final frequency = await DatabaseService.getFrequencyBySender(sender);

    final incident = Incident(
      sender: sender,
      message: message,
      platform: platform,
      severity: severity,
      frequency: frequency,
      screenshotPath: screenshotPath,
      timestamp: DateTime.now(),
    );

    await DatabaseService.insertIncident(incident);
    
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Incident detected from $sender'),
          backgroundColor: SeverityClassifier.getSeverityColor(severity),
          action: SnackBarAction(
            label: 'View',
            textColor: Colors.white,
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const DashboardScreen()),
              );
            },
          ),
        ),
      );
    }
  }

  void _startStatusCheck() {
    _statusTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      _checkStatus();
    });
  }

  Future<void> _checkStatus() async {
    final accessibility = await AccessibilityChannel.isAccessibilityEnabled();
    final overlay = await AccessibilityChannel.isOverlayPermissionGranted();
    
    if (mounted) {
      setState(() {
        _accessibilityEnabled = accessibility;
        _overlayEnabled = overlay;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isProtectionActive = _accessibilityEnabled && _overlayEnabled;

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1a237e), Color(0xFF0d47a1)],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  const SizedBox(height: 30),
                  
                  const Icon(Icons.shield, size: 80, color: Colors.white),
                  const SizedBox(height: 15),
                  const Text(
                    'CyberGuard',
                    style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                  const Text(
                    'Real-Time Protection',
                    style: TextStyle(fontSize: 16, color: Colors.white70),
                  ),
                  const SizedBox(height: 40),

                  Container(
                    padding: const EdgeInsets.all(25),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isProtectionActive ? Colors.greenAccent : Colors.redAccent,
                        width: 2,
                      ),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          isProtectionActive ? Icons.verified_user : Icons.shield_outlined,
                          size: 60,
                          color: isProtectionActive ? Colors.greenAccent : Colors.redAccent,
                        ),
                        const SizedBox(height: 15),
                        Text(
                          isProtectionActive ? 'PROTECTION ACTIVE' : 'PROTECTION DISABLED',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: isProtectionActive ? Colors.greenAccent : Colors.redAccent,
                          ),
                        ),
                        if (isProtectionActive) ...[
                          const SizedBox(height: 10),
                          const Text(
                            'Monitoring WhatsApp & Instagram\nfor harmful messages',
                            style: TextStyle(fontSize: 14, color: Colors.white70),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 30),

                  _buildPermissionCard(
                    title: 'Accessibility Service',
                    subtitle: 'Required to monitor messages',
                    isEnabled: _accessibilityEnabled,
                    onTap: () => AccessibilityChannel.openAccessibilitySettings(),
                  ),
                  const SizedBox(height: 15),
                  _buildPermissionCard(
                    title: 'Overlay Permission',
                    subtitle: 'Required to show alerts',
                    isEnabled: _overlayEnabled,
                    onTap: () => AccessibilityChannel.requestOverlayPermission(),
                  ),
                  const SizedBox(height: 40),

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => const DashboardScreen()),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xFF1a237e),
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.dashboard, size: 24),
                          SizedBox(width: 10),
                          Text('View Dashboard', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 30),

                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.05),
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'How it works:',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                        const SizedBox(height: 15),
                        _buildStep('1', 'Enable both permissions above'),
                        _buildStep('2', 'Open WhatsApp or Instagram'),
                        _buildStep('3', 'CyberGuard monitors in real-time'),
                        _buildStep('4', 'Harmful messages trigger instant alerts'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPermissionCard({
    required String title,
    required String subtitle,
    required bool isEnabled,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: isEnabled ? null : onTap,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.1),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: isEnabled ? Colors.greenAccent.withOpacity(0.5) : Colors.white24),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isEnabled ? Colors.greenAccent.withOpacity(0.2) : Colors.white.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                isEnabled ? Icons.check_circle : Icons.error_outline,
                color: isEnabled ? Colors.greenAccent : Colors.white70,
                size: 28,
              ),
            ),
            const SizedBox(width: 15),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                  Text(subtitle, style: const TextStyle(fontSize: 12, color: Colors.white60)),
                ],
              ),
            ),
            if (!isEnabled)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: Colors.orange, borderRadius: BorderRadius.circular(20)),
                child: const Text('ENABLE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white)),
              )
            else
              const Icon(Icons.check, color: Colors.greenAccent),
          ],
        ),
      ),
    );
  }

  Widget _buildStep(String number, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            width: 25,
            height: 25,
            decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(12)),
            child: Center(
              child: Text(number, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: const TextStyle(color: Colors.white70, fontSize: 14))),
        ],
      ),
    );
  }
}

// ==================== DASHBOARD SCREEN ====================

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  List<Incident> _incidents = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadIncidents();
  }

  Future<void> _loadIncidents() async {
    setState(() => _isLoading = true);
    final incidents = await DatabaseService.getAllIncidents();
    setState(() {
      _incidents = incidents;
      _isLoading = false;
    });
  }

  int get _highCount => _incidents.where((i) => i.severity == 'HIGH').length;
  int get _mediumCount => _incidents.where((i) => i.severity == 'MEDIUM').length;
  int get _lowCount => _incidents.where((i) => i.severity == 'LOW').length;
  int get _uniqueSenders => _incidents.map((i) => i.sender).toSet().length;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1a237e), Color(0xFF283593)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                    ),
                    const SizedBox(width: 10),
                    const Icon(Icons.dashboard, color: Colors.white, size: 28),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text('Incident Dashboard', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
                    ),
                    IconButton(onPressed: _loadIncidents, icon: const Icon(Icons.refresh, color: Colors.white)),
                  ],
                ),
              ),

              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  children: [
                    _buildStatCard('TOTAL', _incidents.length.toString(), Colors.white),
                    _buildStatCard('HIGH', _highCount.toString(), Colors.red),
                    _buildStatCard('MED', _mediumCount.toString(), Colors.orange),
                    _buildStatCard('LOW', _lowCount.toString(), Colors.yellow.shade700),
                    _buildStatCard('SEND', _uniqueSenders.toString(), Colors.blue),
                  ],
                ),
              ),
              const SizedBox(height: 15),

              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 15),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    _buildActionButton('Sample', Icons.download, Colors.green, _loadSampleData),
                    const SizedBox(width: 8),
                    _buildActionButton('Clear', Icons.delete, Colors.red, _clearAllData),
                  ],
                ),
              ),
              const SizedBox(height: 15),

              Expanded(
                child: Container(
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.only(topLeft: Radius.circular(30), topRight: Radius.circular(30)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.all(20),
                        child: Text('Detected Incidents', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                      ),
                      Expanded(
                        child: _isLoading
                            ? const Center(child: CircularProgressIndicator())
                            : _incidents.isEmpty
                                ? _buildEmptyState()
                                : RefreshIndicator(
                                    onRefresh: _loadIncidents,
                                    child: ListView.builder(
                                      padding: const EdgeInsets.symmetric(horizontal: 15),
                                      itemCount: _incidents.length,
                                      itemBuilder: (context, index) => _buildIncidentCard(_incidents[index]),
                                    ),
                                  ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatCard(String label, String value, Color color) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 3),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.15),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white24),
        ),
        child: Column(
          children: [
            Text(label, style: const TextStyle(fontSize: 9, color: Colors.white70)),
            const SizedBox(height: 4),
            Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color)),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButton(String label, IconData icon, Color color, VoidCallback onPressed) {
    return ElevatedButton.icon(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(backgroundColor: color, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
      icon: Icon(icon, size: 14, color: Colors.white),
      label: Text(label, style: const TextStyle(color: Colors.white, fontSize: 11)),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inbox, size: 80, color: Colors.grey.shade300),
          const SizedBox(height: 20),
          const Text('No incidents detected yet', style: TextStyle(fontSize: 16, color: Colors.grey)),
          const SizedBox(height: 10),
          TextButton(onPressed: _loadSampleData, child: const Text('Load sample data for demo')),
        ],
      ),
    );
  }

  Widget _buildIncidentCard(Incident incident) {
    final timeAgo = _getTimeAgo(incident.timestamp);

    return GestureDetector(
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => IncidentDetailScreen(incident: incident)),
        );
        _loadIncidents();
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade200),
          boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.1), blurRadius: 5, offset: const Offset(0, 2))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _buildPlatformBadge(incident.platform),
                const SizedBox(width: 10),
                Expanded(child: Text(incident.sender, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15))),
                _buildSeverityBadge(incident.severity),
              ],
            ),
            const SizedBox(height: 10),
            Text(incident.message, style: TextStyle(fontSize: 14, color: Colors.grey.shade700), maxLines: 2, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.access_time, size: 14, color: Colors.grey.shade500),
                const SizedBox(width: 5),
                Text(timeAgo, style: TextStyle(fontSize: 12, color: Colors.grey.shade500)),
                const Spacer(),
                if (incident.screenshotPath.isNotEmpty) Icon(Icons.photo, size: 16, color: Colors.blue.shade300),
                const SizedBox(width: 10),
                _buildFrequencyIndicator(incident.frequency),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlatformBadge(String platform) {
    Color color;
    IconData icon;
    switch (platform) {
      case 'WhatsApp':
        color = Colors.green;
        icon = Icons.chat;
        break;
      case 'Instagram':
        color = Colors.purple;
        icon = Icons.camera_alt;
        break;
      case 'Facebook':
        color = Colors.blue;
        icon = Icons.facebook;
        break;
      default:
        color = Colors.grey;
        icon = Icons.apps;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(6)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(platform, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  Widget _buildSeverityBadge(String severity) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: SeverityClassifier.getSeverityColor(severity), borderRadius: BorderRadius.circular(12)),
      child: Text(severity, style: const TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.bold)),
    );
  }

  Widget _buildFrequencyIndicator(int frequency) {
    return Row(
      children: [
        ...List.generate(
          frequency.clamp(0, 5),
          (i) => Container(
            width: 8,
            height: 8,
            margin: const EdgeInsets.only(right: 3),
            decoration: const BoxDecoration(color: Colors.red, shape: BoxShape.circle),
          ),
        ),
        Text(' ${frequency}x', style: TextStyle(fontSize: 12, color: Colors.grey.shade600, fontWeight: FontWeight.bold)),
      ],
    );
  }

  String _getTimeAgo(DateTime timestamp) {
    final now = DateTime.now();
    final diff = now.difference(timestamp);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours} hours ago';
    if (diff.inDays < 7) return '${diff.inDays} days ago';
    return DateFormat('MMM d').format(timestamp);
  }

  Future<void> _loadSampleData() async {
    final sampleIncidents = [
      Incident(sender: '@bully_user_1', message: 'Just disappear already, nobody would care', platform: 'Instagram', severity: 'HIGH', frequency: 4, screenshotPath: '', timestamp: DateTime.now().subtract(const Duration(hours: 2))),
      Incident(sender: '@teaser_123', message: 'Why are you always so awkward? Just kidding lol', platform: 'Facebook', severity: 'LOW', frequency: 1, screenshotPath: '', timestamp: DateTime.now().subtract(const Duration(hours: 5))),
      Incident(sender: '@casual_bully', message: 'Haha you can\'t even do that right, pathetic', platform: 'WhatsApp', severity: 'MEDIUM', frequency: 1, screenshotPath: '', timestamp: DateTime.now().subtract(const Duration(days: 1))),
      Incident(sender: '@bully_user_1', message: 'You\'re such a burden, everyone thinks so', platform: 'Instagram', severity: 'HIGH', frequency: 3, screenshotPath: '', timestamp: DateTime.now().subtract(const Duration(days: 2))),
      Incident(sender: '@bully_user_1', message: 'Nobody wants to talk to you, just stay away', platform: 'Instagram', severity: 'MEDIUM', frequency: 2, screenshotPath: '', timestamp: DateTime.now().subtract(const Duration(days: 3))),
    ];

    for (final incident in sampleIncidents) {
      await DatabaseService.insertIncident(incident);
    }
    await _loadIncidents();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sample data loaded!')));
    }
  }

  Future<void> _clearAllData() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear All Data?'),
        content: const Text('This will delete all incidents. Are you sure?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Clear', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (confirm == true) {
      await DatabaseService.clearAllIncidents();
      await _loadIncidents();
    }
  }
}

// ==================== INCIDENT DETAIL SCREEN ====================

class IncidentDetailScreen extends StatefulWidget {
  final Incident incident;

  const IncidentDetailScreen({super.key, required this.incident});

  @override
  State<IncidentDetailScreen> createState() => _IncidentDetailScreenState();
}

class _IncidentDetailScreenState extends State<IncidentDetailScreen> {
  List<Incident> _relatedIncidents = [];

  @override
  void initState() {
    super.initState();
    _loadRelatedIncidents();
  }

  Future<void> _loadRelatedIncidents() async {
    final related = await DatabaseService.getIncidentsBySender(widget.incident.sender);
    setState(() {
      _relatedIncidents = related;
    });
  }

  @override
  Widget build(BuildContext context) {
    final incident = widget.incident;
    final dateFormat = DateFormat('MMMM d, yyyy \'at\' h:mm a');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Incident Details'),
        backgroundColor: const Color(0xFF1a237e),
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Screenshot Evidence
            const Text('📸 Screenshot Evidence', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              height: 200,
              decoration: BoxDecoration(
                color: Colors.grey.shade200,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: incident.screenshotPath.isNotEmpty && File(incident.screenshotPath).existsSync()
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(11),
                      child: Image.file(File(incident.screenshotPath), fit: BoxFit.cover),
                    )
                  : const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.image_not_supported, size: 50, color: Colors.grey),
                          SizedBox(height: 10),
                          Text('No screenshot available', style: TextStyle(color: Colors.grey)),
                        ],
                      ),
                    ),
            ),
            const SizedBox(height: 25),

            // Details Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(15),
                boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.2), blurRadius: 10, offset: const Offset(0, 5))],
              ),
              child: Column(
                children: [
                  _buildDetailRow('Platform', incident.platform, Icons.apps),
                  const Divider(),
                  _buildDetailRow('Sender', incident.sender, Icons.person),
                  const Divider(),
                  _buildDetailRow('Message', incident.message, Icons.message),
                  const Divider(),
                  _buildSeverityRow(incident.severity),
                  const Divider(),
                  _buildDetailRow('Frequency', '${incident.frequency}${_getOrdinalSuffix(incident.frequency)} incident from this sender', Icons.repeat),
                  const Divider(),
                  _buildDetailRow('Time', dateFormat.format(incident.timestamp), Icons.access_time),
                ],
              ),
            ),
            const SizedBox(height: 25),

            // Action Buttons based on Severity
            _buildActionButtons(incident),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButtons(Incident incident) {
    switch (incident.severity) {
      case 'HIGH':
        return _buildHighSeverityActions(incident);
      case 'MEDIUM':
        return _buildMediumSeverityActions(incident);
      default:
        return _buildLowSeverityActions(incident);
    }
  }

  Widget _buildHighSeverityActions(Incident incident) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: Colors.red.shade50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.red.shade200),
          ),
          child: Row(
            children: [
              Icon(Icons.warning, color: Colors.red.shade700, size: 30),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('HIGH SEVERITY', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red.shade700, fontSize: 16)),
                    const SizedBox(height: 5),
                    Text('This incident requires immediate reporting to authorities.', style: TextStyle(color: Colors.red.shade600, fontSize: 13)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        
        // Report to Cyber Crime Button
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () => _reportToCyberCrime(incident),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              padding: const EdgeInsets.symmetric(vertical: 18),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            icon: const Icon(Icons.security, color: Colors.white, size: 24),
            label: const Text('Report to Cyber Crime Cell', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
          ),
        ),
        const SizedBox(height: 12),
        
        // Share Report Button
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => _shareReport(incident),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 18),
              side: const BorderSide(color: Colors.red, width: 2),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            icon: const Icon(Icons.share, color: Colors.red, size: 24),
            label: const Text('Share Report', style: TextStyle(color: Colors.red, fontSize: 16)),
          ),
        ),
        const SizedBox(height: 12),
        
        // Call Helpline
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _callHelpline,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 18),
              side: BorderSide(color: Colors.red.shade300, width: 2),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            icon: Icon(Icons.phone, color: Colors.red.shade600, size: 24),
            label: Text('Call Helpline (1930)', style: TextStyle(color: Colors.red.shade600, fontSize: 16)),
          ),
        ),
      ],
    );
  }

  Widget _buildMediumSeverityActions(Incident incident) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: Colors.orange.shade50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.orange.shade200),
          ),
          child: Row(
            children: [
              Icon(Icons.info, color: Colors.orange.shade700, size: 30),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('MEDIUM SEVERITY', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.orange.shade700, fontSize: 16)),
                    const SizedBox(height: 5),
                    Text('It\'s okay to reach out. Your parent is here to help, not judge.', style: TextStyle(color: Colors.orange.shade600, fontSize: 13)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        
        // Send to Parent Button
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () => _sendToParent(incident),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange,
              padding: const EdgeInsets.symmetric(vertical: 18),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            icon: const Icon(Icons.favorite, color: Colors.white, size: 24),
            label: const Text('Send to Mom/Dad', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
          ),
        ),
        const SizedBox(height: 12),
        
        // Talk to Buddy
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _talkToBuddy,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 18),
              side: const BorderSide(color: Colors.blue, width: 2),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            icon: const Icon(Icons.chat, color: Colors.blue, size: 24),
            label: const Text('Talk to Buddy', style: TextStyle(color: Colors.blue, fontSize: 16)),
          ),
        ),
      ],
    );
  }

  Widget _buildLowSeverityActions(Incident incident) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: Colors.yellow.shade50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.yellow.shade400),
          ),
          child: Row(
            children: [
              Icon(Icons.check_circle, color: Colors.yellow.shade800, size: 30),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('LOW SEVERITY', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.yellow.shade800, fontSize: 16)),
                    const SizedBox(height: 5),
                    Text('This incident has been logged for monitoring.', style: TextStyle(color: Colors.yellow.shade700, fontSize: 13)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        
        // Block Sender Suggestion
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Consider blocking this sender on the platform')),
              );
            },
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 18),
              side: BorderSide(color: Colors.grey.shade400, width: 2),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            icon: Icon(Icons.block, color: Colors.grey.shade600, size: 24),
            label: Text('Consider Blocking Sender', style: TextStyle(color: Colors.grey.shade600, fontSize: 16)),
          ),
        ),
      ],
    );
  }

  Future<void> _reportToCyberCrime(Incident incident) async {
    // Show preview dialog first
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.security, color: Colors.red, size: 22),
            const SizedBox(width: 8),
            Expanded(child: Text('Report to Cyber Crime', style: TextStyle(fontSize: 18))),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('A professional complaint will be drafted with:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              const SizedBox(height: 15),
              _buildPreviewItem(Icons.description, 'Complete incident details'),
              _buildPreviewItem(Icons.gavel, 'Applicable legal provisions'),
              _buildPreviewItem(Icons.photo, 'Screenshot evidence attached'),
              _buildPreviewItem(Icons.history, 'History from this sender'),
              const SizedBox(height: 15),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info, color: Colors.blue, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'You just need to add your details and send!',
                        style: TextStyle(fontSize: 12, color: Colors.blue.shade700),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Generate Report', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await ReportGenerator.openEmailForCyberCrime(incident, relatedIncidents: _relatedIncidents);
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not open email: $e')),
          );
        }
      }
    }
  }

  Future<void> _shareReport(Incident incident) async {
    try {
      await ReportGenerator.shareReport(incident, relatedIncidents: _relatedIncidents);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not share: $e')),
        );
      }
    }
  }

  Future<void> _callHelpline() async {
    final uri = Uri.parse('tel:1930');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open dialer')),
        );
      }
    }
  }

  Future<void> _sendToParent(Incident incident) async {
    final dateFormat = DateFormat('dd MMM, h:mm a');
    
    // Create a sensitive, caring message
    final message = '''Mom/Dad, I need to talk to you about something. 💙

Someone sent me a hurtful message and I wanted you to know. I'm not sure how to handle it.

Here's what happened:
• From: ${incident.sender}
• On: ${incident.platform}
• Time: ${dateFormat.format(incident.timestamp)}
• They said: "${incident.message}"

I'm sharing this because I trust you and I know you'll help me figure out what to do. Can we talk when you have time?

Love you 💙

(Sent via CyberGuard Protection)''';

    try {
      // Share via any app (WhatsApp, SMS, etc.)
      await Share.share(
        message,
        subject: 'I need to talk to you',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not share: $e')),
        );
      }
    }
  }

  void _talkToBuddy() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Voice chatbot feature coming soon!')),
    );
  }

  Widget _buildPreviewItem(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: Colors.green),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, IconData icon) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Colors.grey, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                const SizedBox(height: 4),
                Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSeverityRow(String severity) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          const Icon(Icons.warning, color: Colors.grey, size: 22),
          const SizedBox(width: 12),
          const Text('Severity: ', style: TextStyle(fontSize: 15)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 5),
            decoration: BoxDecoration(
              color: SeverityClassifier.getSeverityColor(severity),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(severity, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  String _getOrdinalSuffix(int number) {
    if (number >= 11 && number <= 13) return 'th';
    switch (number % 10) {
      case 1: return 'st';
      case 2: return 'nd';
      case 3: return 'rd';
      default: return 'th';
    }
  }
}