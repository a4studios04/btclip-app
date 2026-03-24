import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:flutter_background/flutter_background.dart';

void main() => runApp(const BTClipApp());

class BTClipApp extends StatelessWidget {
  const BTClipApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'BTClip',
      // UI UPDATE: Added a modern Material 3 theme
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.deepPurple,
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      home: const ConnectionScreen(),
    );
  }
}

class ConnectionScreen extends StatefulWidget {
  const ConnectionScreen({super.key});
  @override
  State<ConnectionScreen> createState() => _ConnectionScreenState();
}

class _ConnectionScreenState extends State<ConnectionScreen> {
  // ===========================================================================
  // ⚙️ LOGIC SECTION: 100% UNTOUCHED FROM YOUR ORIGINAL CODE
  // ===========================================================================
  BluetoothConnection? connection;
  String status = "Disconnected";
  String lastPhoneClipboard = "";
  String lastSentText = "";
  Timer? clipboardTimer;
  StreamSubscription? _intentSub;

  final String pcMacAddress = "54:13:79:5D:5B:D0";

  // ---> NEW: Background Service Function <---
  Future<void> enableBackgroundMode() async {
    const androidConfig = FlutterBackgroundAndroidConfig(
      notificationTitle: "BTClip is Syncing",
      notificationText: "Running in the background to catch shared text.",
      notificationImportance: AndroidNotificationImportance.normal,
      notificationIcon: AndroidResource(
        name: 'ic_launcher',
        defType: 'mipmap',
      ), // Uses your app's default icon
    );

    bool hasPermissions = await FlutterBackground.initialize(
      androidConfig: androidConfig,
    );
    if (hasPermissions) {
      await FlutterBackground.enableBackgroundExecution();
    }
  }

  void connectToPC() async {
    setState(() => status = "Connecting...");
    try {
      connection = await BluetoothConnection.toAddress(pcMacAddress);
      if (!mounted) return;
      setState(() => status = "Connected & Syncing!");

      // ---> NEW: Trigger the sticky background notification! <---
      await enableBackgroundMode();

      startClipboardListener();
      startShareListener();

      connection!.input!.listen((Uint8List data) {
        String received = utf8.decode(data);
        Clipboard.setData(ClipboardData(text: received));
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text("PC -> Phone: $received")));
        }
      });
    } catch (e) {
      if (mounted) setState(() => status = "Failed: $e");
    }
  }

  void startClipboardListener() {
    clipboardTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      ClipboardData? data = await Clipboard.getData(Clipboard.kTextPlain);
      if (data != null &&
          data.text != null &&
          data.text!.isNotEmpty &&
          data.text != lastPhoneClipboard) {
        lastPhoneClipboard = data.text!;
        sendToPC(data.text!, source: "Clipboard");
      }
    });
  }

  void startShareListener() {
    _intentSub = ReceiveSharingIntent.instance.getMediaStream().listen((
      List<SharedMediaFile> files,
    ) {
      for (final file in files) {
        final text = file.path;
        if (text.isNotEmpty && text != lastSentText) {
          sendToPC(text, source: "Share");
        }
      }
    });

    ReceiveSharingIntent.instance.getInitialMedia().then((
      List<SharedMediaFile> files,
    ) {
      for (final file in files) {
        final text = file.path;
        if (text.isNotEmpty && text != lastSentText) {
          sendToPC(text, source: "Share");
        }
      }
    });
  }

  void sendToPC(String text, {String source = ""}) async {
    if (connection != null && connection!.isConnected) {
      lastSentText = text;
      connection!.output.add(utf8.encode("$text\n"));
      await connection!.output.allSent;
      if (mounted) setState(() => status = "Sent (via $source): $text");
    }
  }

  @override
  void dispose() {
    clipboardTimer?.cancel();
    _intentSub?.cancel();
    connection?.dispose();
    super.dispose();
  }

  // ===========================================================================
  // 🎨 UI SECTION: NEW BEAUTIFUL DESIGN (Logic remains the same)
  // ===========================================================================

  // Helper method to change icon color based on your status variable
  Color getStatusColor() {
    if (status == "Connecting...") return Colors.orange;
    if (status.contains("Connected") || status.contains("Sent"))
      return Colors.green;
    if (status.contains("Failed")) return Colors.red;
    return Colors.grey.shade400;
  }

  // Helper method to change icon based on your status variable
  IconData getStatusIcon() {
    if (status == "Connecting...") return Icons.bluetooth_searching;
    if (status.contains("Connected") || status.contains("Sent"))
      return Icons.bluetooth_connected;
    return Icons.bluetooth_disabled;
  }

  @override
  Widget build(BuildContext context) {
    bool isConnected = connection != null && connection!.isConnected;

    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        title: const Text(
          'BTClip Auto-Sync',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 24.0,
              vertical: 12.0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // --- Clean Status Card ---
                Card(
                  elevation: 0,
                  color: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(color: Colors.grey.shade200),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      children: [
                        Icon(
                          getStatusIcon(),
                          size: 64,
                          color: getStatusColor(),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          status,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey.shade800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const Spacer(),

                // --- Instructions Section ---
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.deepPurple.shade50,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.content_copy,
                            color: Colors.deepPurple.shade400,
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Text(
                              "App Open: Copy text to auto-sync",
                              style: TextStyle(fontWeight: FontWeight.w500),
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 24),
                      Row(
                        children: [
                          Icon(
                            Icons.share,
                            color: Colors.deepPurple.shade400,
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Text(
                              "App Closed: Share text to BTClip",
                              style: TextStyle(fontWeight: FontWeight.w500),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 32),

                // --- Modern Action Button ---
                FilledButton.icon(
                  // Disable button if already connected
                  onPressed: isConnected ? null : connectToPC,
                  icon: status == "Connecting..."
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(Icons.link),
                  label: Text(
                    isConnected ? "Connected" : "Connect & Start Sync",
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
