///Application Code: A Flutter Based app developed by Jan Luis Pérez de Jesús to
///establish communication between an android phone and an ESP32 WROOM 32E

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Doc ID for the device created in Firebase
const DEVICE_ID = 'DEVICE123'; // <-- your device doc id

/// Optional FCM callback that runs when a message arrives while app is backgrounded.
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {

}
/// Main Function: Boots Flutter, Initializes FireBase, Registers the background
/// FCM Handler and launches the app widget, the way it looks on the phoen
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
  runApp(const MediLockApp());
}
/// Global key to show SnackBars from places without BuildContext.
final _rootScaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

class MediLockApp extends StatelessWidget {
  const MediLockApp({super.key});
  @override
  ///Creates MaterialApp which is an opp object
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MediLock',
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.teal),
      home: const RootGate(),
      scaffoldMessengerKey: _rootScaffoldMessengerKey,
      debugShowCheckedModeBanner: false,
    );
  }
}

/// Decides between Login and Dashboard based on authentication
class RootGate extends StatelessWidget {
  const RootGate({super.key});
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snap) {
        final user = snap.data;
        if (snap.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (user == null) return const LoginScreen();
        return const Dashboard();
      },
    );
  }
}

/// Initial Logging Screen , validates form and calls Firebase to corroborate credentials.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _busy = false;
  bool _showPass = false; // eye toggle
  String? _error;

  Future<void> _doLogin() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: _emailCtrl.text.trim(),
        password: _passCtrl.text,
      );
      // RootGate will auto-navigate on success
    } on FirebaseAuthException catch (e) {
      setState(() {
        _error = e.message ?? 'Login failed';
      });
    } catch (_) {
      setState(() {
        _error = 'Login failed';
      });
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Card(
            margin: const EdgeInsets.all(24),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Form(
                key: _form,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'MediLock Login',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _emailCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter email' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _passCtrl,
                      decoration: InputDecoration(
                        labelText: 'Password',
                        border: const OutlineInputBorder(),
                        isDense: true,
                        suffixIcon: IconButton(
                          tooltip: _showPass ? 'Hide password' : 'Show password',
                          icon: Icon(_showPass ? Icons.visibility_off : Icons.visibility),
                          onPressed: () => setState(() => _showPass = !_showPass),
                        ),
                      ),
                      obscureText: !_showPass,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _doLogin(),
                      validator: (v) => (v == null || v.isEmpty) ? 'Enter password' : null,
                    ),
                    const SizedBox(height: 12),
                    if (_error != null)
                      Text(_error!, style: TextStyle(color: Colors.red.shade700)),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _busy ? null : _doLogin,
                        child: _busy
                            ? const SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                            : const Text('Sign in'),
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Use the single account you created in Firebase.',
                      style: TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The Main Area of the App, a dashboard that registers inputs and shows live events when
/// commands are executed.
class Dashboard extends StatefulWidget {
  const Dashboard({super.key});
  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  final _db = FirebaseFirestore.instance;
  int _tab = 0; // 0=pills, 1=logs

  @override
  void initState() {
    super.initState();
    FcmService.initAndRegisterToken();
  }

  Stream<DocumentSnapshot<Map<String, dynamic>>> _stateStream() =>
      _db.doc('devices/$DEVICE_ID/state/current').snapshots();

  Stream<QuerySnapshot<Map<String, dynamic>>> _logsStream() =>
      _db.collection('devices/$DEVICE_ID/logs').orderBy('at', descending: true).limit(100).snapshots();

  Stream<DocumentSnapshot<Map<String, dynamic>>> _labelsStream() =>
      _db.doc('devices/$DEVICE_ID/labels/current').snapshots();

  Future<void> _send({required int pill, required String field, required int value}) async {
    await _db.doc('devices/$DEVICE_ID/commands/next').set({
      'pill': pill,
      'field': field,
      'value': value,
      'at': FieldValue.serverTimestamp(),
    });
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Sent: pill $pill, $field = $value')));
  }

  Future<void> _setLabel(int pill, String? label) async {
    final doc = _db.doc('devices/$DEVICE_ID/labels/current');
    final key = 'pill$pill';
    if (label == null || label.trim().isEmpty) {
      await doc.set({key: FieldValue.delete()}, SetOptions(merge: true));
    } else {
      await doc.set({key: label.trim()}, SetOptions(merge: true));
    }
  }

  Future<void> _promptRename(int pill, String current) async {
    final ctrl = TextEditingController(text: current);
    final res = await showDialog<String?>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Rename Pill $pill'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Optional label (e.g., Tylenol)',
            hintText: 'Leave empty to clear',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, null), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, ''), child: const Text('Clear')),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('Save')),
        ],
      ),
    );
    if (res == null) return; // cancelled
    await _setLabel(pill, res.isEmpty ? null : res);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(res.isEmpty ? 'Label cleared' : 'Label saved: $res')));
  }

  @override
  Widget build(BuildContext context) {
    final title = _tab == 0 ? 'MediLock • Pills' : 'MediLock • Logs';
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'logout') {
                await FirebaseAuth.instance.signOut();
              }
            },
            itemBuilder: (c) => const [
              PopupMenuItem(value: 'logout', child: Text('Log out')),
            ],
          )
        ],
      ),
      body: _tab == 0
          ? Column(
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('Scroll to see all 5 pills', style: TextStyle(fontSize: 12)),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: StreamBuilder(
              stream: _stateStream(),
              builder: (context, stateSnap) {
                final stateRaw = stateSnap.data?.data() ?? {};
                final stateMap = Map<String, dynamic>.from(stateRaw);
                return StreamBuilder(
                  stream: _labelsStream(),
                  builder: (context, labelsSnap) {
                    final labelsRaw = labelsSnap.data?.data() ?? {};
                    final labelsMap = Map<String, dynamic>.from(labelsRaw);
                    return ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      itemCount: 5,
                      itemBuilder: (context, idx) {
                        final pill = idx + 1;
                        final key = 'pill$pill';
                        final mm = stateMap[key];
                        final m = (mm is Map)
                            ? Map<String, dynamic>.from(mm as Map)
                            : <String, dynamic>{};

                        final freq0 = (m['freq'] is int) ? m['freq'] as int : 1;
                        final freq = freq0.clamp(1, 4).toInt();
                        final threshold = (m['threshold'] is int) ? m['threshold'] as int : 5;
                        final stock = (m['stock'] is int) ? m['stock'] as int : 0;

                        final labelRaw = labelsMap[key];
                        final label = (labelRaw is String) ? labelRaw : '';

                        return PillCard(
                          pill: pill,
                          label: label,
                          freq: freq,
                          threshold: threshold,
                          stock: stock,
                          onRename: () => _promptRename(pill, label),
                          onSetFreq: (v) => _send(pill: pill, field: 'freq', value: v),
                          onSetThreshold: (v) => _send(pill: pill, field: 'threshold', value: v),
                          onSetStock: (v) => _send(pill: pill, field: 'stock', value: v),
                          onDispense: () => _send(pill: pill, field: 'dispense', value: 1),
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      )
          : _LogsView(stream: _logsStream()),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.medication), label: 'Pills'),
          NavigationDestination(icon: Icon(Icons.list_alt), label: 'Logs'),
        ],
      ),
    );
  }
}
///Log view tab in app that subscribes to a provided Query stream and renders each log entry.
class _LogsView extends StatelessWidget {
  final Stream<QuerySnapshot<Map<String, dynamic>>> stream;
  const _LogsView({required this.stream});
  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('MMM d, h:mm a');
    return StreamBuilder(
      stream: stream,
      builder: (context, snap) {
        final docs = snap.data?.docs ?? [];
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: docs.length,
          itemBuilder: (context, i) {
            final raw = docs[i].data();
            final d = Map<String, dynamic>.from(raw);

            final type = (d['type'] ?? '') as String;
            final pill = (d['pill'] is int) ? d['pill'] as int : 0;
            final msg = (d['msg'] ?? '') as String;

            final stock = (d['stock'] is int) ? d['stock'] as int : null;
            final freq = (d['freq'] is int) ? d['freq'] as int : null;
            final threshold = (d['threshold'] is int) ? d['threshold'] as int : null;

            DateTime? at;
            final atRaw = d['at'];
            if (atRaw is Timestamp) at = atRaw.toDate();
            final when = (at != null) ? fmt.format(at) : '';

            return Card(
              child: ListTile(
                dense: true,
                leading: Icon(
                  type == 'alert' ? Icons.notification_important : Icons.timeline,
                  color: type == 'alert' ? Colors.redAccent : Colors.blueGrey,
                ),
                title: Text(type == 'alert' ? 'Alert • Pill $pill' : 'Telemetry • Pill $pill'),
                subtitle: Text([
                  if (msg.isNotEmpty) msg,
                  if (stock != null) 'stock=$stock',
                  if (freq != null) 'freq=$freq',
                  if (threshold != null) 'threshold=$threshold',
                  if (when.isNotEmpty) when,
                ].join(' · ')),
              ),
            );
          },
        );
      },
    );
  }
}
///Defines the parameters of a pill, the thresholds, frequency, dispense status and Rename.
class PillCard extends StatefulWidget {
  final int pill, freq, threshold, stock;
  final String label; // optional
  final VoidCallback onRename;
  final ValueChanged<int> onSetFreq, onSetThreshold, onSetStock;
  final VoidCallback onDispense;
  const PillCard({
    super.key,
    required this.pill,
    required this.freq,
    required this.threshold,
    required this.stock,
    required this.label,
    required this.onRename,
    required this.onSetFreq,
    required this.onSetThreshold,
    required this.onSetStock,
    required this.onDispense,
  });
  @override
  State<PillCard> createState() => _PillCardState();
}

class _PillCardState extends State<PillCard> {
  late int _freq = widget.freq.clamp(1, 4).toInt();
  late int _threshold = widget.threshold;
  late int _stockInput = widget.stock;

  @override
  void didUpdateWidget(covariant PillCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _freq = widget.freq.clamp(1, 4).toInt();
    _threshold = widget.threshold;
    _stockInput = widget.stock;
  }

  @override
  Widget build(BuildContext context) {
    final low = widget.stock <= widget.threshold;
    final width = MediaQuery.of(context).size.width;
    final narrow = width < 420;

    final title = widget.label.trim().isEmpty
        ? 'Pill ${widget.pill}'
        : 'Pill ${widget.pill} • ${widget.label}';

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            CircleAvatar(child: Text('${widget.pill}')),
            const SizedBox(width: 12),
            Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
            IconButton(
              tooltip: 'Rename',
              onPressed: widget.onRename,
              icon: const Icon(Icons.edit),
            ),
            const SizedBox(width: 6),
            Chip(
              label: Text('Stock: ${widget.stock}'),
              backgroundColor: low ? Colors.red.shade100 : Colors.green.shade100,
              labelStyle:
              TextStyle(color: low ? Colors.red.shade700 : Colors.green.shade700),
            ),
          ]),
          const SizedBox(height: 10),

          if (narrow)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _FreqRow(
                    freq: _freq,
                    onChanged: (v) {
                      setState(() => _freq = v);
                      widget.onSetFreq(v);
                    }),
                const SizedBox(height: 8),
                _NumField(
                  label: 'Amount of pills before refill is required',
                  value: _threshold,
                  onSubmitted: (v) {
                    setState(() => _threshold = v);
                    widget.onSetThreshold(v);
                  },
                ),
                const SizedBox(height: 8),
                _NumField(
                  label: 'Set Stock',
                  value: _stockInput,
                  onSubmitted: (v) {
                    setState(() => _stockInput = v);
                    widget.onSetStock(v);
                  },
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: widget.onDispense,
                  icon: const Icon(Icons.local_pharmacy),
                  label: const Text('Dispense 1'),
                ),
              ],
            )
          else
            Wrap(
              spacing: 12,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _FreqRow(
                    freq: _freq,
                    onChanged: (v) {
                      setState(() => _freq = v);
                      widget.onSetFreq(v);
                    }),
                ConstrainedBox(
                  constraints: const BoxConstraints.tightFor(width: 150),
                  child: _NumField(
                    label: 'Threshold',
                    value: _threshold,
                    onSubmitted: (v) {
                      setState(() => _threshold = v);
                      widget.onSetThreshold(v);
                    },
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints.tightFor(width: 150),
                  child: _NumField(
                    label: 'Set Stock',
                    value: _stockInput,
                    onSubmitted: (v) {
                      setState(() => _stockInput = v);
                      widget.onSetStock(v);
                    },
                  ),
                ),
                FilledButton.icon(
                  onPressed: widget.onDispense,
                  icon: const Icon(Icons.local_pharmacy),
                  label: const Text('Dispense 1'),
                ),
              ],
            ),
        ]),
      ),
    );
  }
}
///Small Dropdown menu that shows the frequency to pick for each pill
class _FreqRow extends StatelessWidget {
  final int freq;
  final ValueChanged<int> onChanged;
  const _FreqRow({required this.freq, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      const Text('Frequency:'),
      const SizedBox(width: 8),
      DropdownButton<int>(
        value: freq,
        items: const [
          DropdownMenuItem(value: 1, child: Text('Once/day')),
          DropdownMenuItem(value: 2, child: Text('Twice/day')),
          DropdownMenuItem(value: 3, child: Text('3×/day')),
          DropdownMenuItem(value: 4, child: Text('4×/day')),
        ],
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
      ),
    ]);
  }
}
///Widget that lets you add a numeric value inside, used for stock and threshold.
class _NumField extends StatelessWidget {
  final String label;
  final int value;
  final ValueChanged<int> onSubmitted;
  const _NumField({required this.label, required this.value, required this.onSubmitted});

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      initialValue: '$value',
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
      onFieldSubmitted: (txt) {
        final v = int.tryParse(txt.trim());
        if (v != null) onSubmitted(v);
      },
    );
  }
}

/// Notification Service: Requests notification permission, validates token and shows message on SnackBar foreground.
class FcmService {
  static final _messaging = FirebaseMessaging.instance;
  static bool _inited = false;

  static Future<void> initAndRegisterToken() async {
    if (_inited) return;
    _inited = true;

    await _messaging.requestPermission(alert: true, badge: true, sound: true);

    final db  = FirebaseFirestore.instance;
    final uid = FirebaseAuth.instance.currentUser?.uid;

    Future<void> _saveToken(String token) async {
      final now = FieldValue.serverTimestamp();

      // (existing) per-user copy — optional but fine to keep
      if (uid != null) {
        await db.doc('users/$uid/fcmTokens/$token').set({
          'token': token,
          'platform': 'android',
          'updatedAt': now,
        }, SetOptions(merge: true));
      }


      await db.doc('devices/$DEVICE_ID/fcmTokens/$token').set({
        'token': token,
        'platform': 'android',
        'updatedAt': now,
      }, SetOptions(merge: true));
    }

    final token = await _messaging.getToken();
    if (token != null) await _saveToken(token);

    _messaging.onTokenRefresh.listen((newToken) async {
      await _saveToken(newToken);
    });

    FirebaseMessaging.onMessage.listen((msg) {
      final ctx = _rootScaffoldMessengerKey.currentContext;
      final body = msg.notification?.body ?? msg.data['body'] ?? 'New message';
      if (ctx != null) {
        ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(body)));
      }
    });
  }
}

//Original Code without comments
// import 'package:cloud_firestore/cloud_firestore.dart';
// import 'package:firebase_auth/firebase_auth.dart';
// import 'package:firebase_core/firebase_core.dart';
// import 'package:firebase_messaging/firebase_messaging.dart';
// import 'package:flutter/material.dart';
// import 'package:intl/intl.dart';
//
// /// ---------- EDIT THIS ----------
// const DEVICE_ID = 'DEVICE123'; // <-- your device doc id
// /// -------------------------------
//
// @pragma('vm:entry-point')
// Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
//   // Optional: handle background data
// }
//
// Future<void> main() async {
//   WidgetsFlutterBinding.ensureInitialized();
//   await Firebase.initializeApp();
//   FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
//   runApp(const MediLockApp());
// }
//
// final _rootScaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();
//
// class MediLockApp extends StatelessWidget {
//   const MediLockApp({super.key});
//   @override
//   Widget build(BuildContext context) {
//     return MaterialApp(
//       title: 'MediLock',
//       theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.teal),
//       home: const RootGate(),
//       scaffoldMessengerKey: _rootScaffoldMessengerKey,
//       debugShowCheckedModeBanner: false,
//     );
//   }
// }
//
// /// Decides between Login and Dashboard based on auth
// class RootGate extends StatelessWidget {
//   const RootGate({super.key});
//   @override
//   Widget build(BuildContext context) {
//     return StreamBuilder<User?>(
//       stream: FirebaseAuth.instance.authStateChanges(),
//       builder: (context, snap) {
//         final user = snap.data;
//         if (snap.connectionState == ConnectionState.waiting) {
//           return const Scaffold(body: Center(child: CircularProgressIndicator()));
//         }
//         if (user == null) return const LoginScreen();
//         return const Dashboard();
//       },
//     );
//   }
// }
//
// /// ===== Login screen (single account) =====
// class LoginScreen extends StatefulWidget {
//   const LoginScreen({super.key});
//   @override
//   State<LoginScreen> createState() => _LoginScreenState();
// }
//
// class _LoginScreenState extends State<LoginScreen> {
//   final _form = GlobalKey<FormState>();
//   final _emailCtrl = TextEditingController();
//   final _passCtrl = TextEditingController();
//   bool _busy = false;
//   bool _showPass = false; // eye toggle
//   String? _error;
//
//   Future<void> _doLogin() async {
//     if (!_form.currentState!.validate()) return;
//     setState(() {
//       _busy = true;
//       _error = null;
//     });
//     try {
//       await FirebaseAuth.instance.signInWithEmailAndPassword(
//         email: _emailCtrl.text.trim(),
//         password: _passCtrl.text,
//       );
//       // RootGate will auto-navigate on success
//     } on FirebaseAuthException catch (e) {
//       setState(() {
//         _error = e.message ?? 'Login failed';
//       });
//     } catch (_) {
//       setState(() {
//         _error = 'Login failed';
//       });
//     } finally {
//       if (mounted) {
//         setState(() {
//           _busy = false;
//         });
//       }
//     }
//   }
//
//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       body: Center(
//         child: ConstrainedBox(
//           constraints: const BoxConstraints(maxWidth: 360),
//           child: Card(
//             margin: const EdgeInsets.all(24),
//             child: Padding(
//               padding: const EdgeInsets.all(20),
//               child: Form(
//                 key: _form,
//                 child: Column(
//                   mainAxisSize: MainAxisSize.min,
//                   children: [
//                     const Text(
//                       'MediLock Login',
//                       style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
//                     ),
//                     const SizedBox(height: 16),
//                     TextFormField(
//                       controller: _emailCtrl,
//                       decoration: const InputDecoration(
//                         labelText: 'Email',
//                         border: OutlineInputBorder(),
//                         isDense: true,
//                       ),
//                       keyboardType: TextInputType.emailAddress,
//                       textInputAction: TextInputAction.next,
//                       validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter email' : null,
//                     ),
//                     const SizedBox(height: 12),
//                     TextFormField(
//                       controller: _passCtrl,
//                       decoration: InputDecoration(
//                         labelText: 'Password',
//                         border: const OutlineInputBorder(),
//                         isDense: true,
//                         suffixIcon: IconButton(
//                           tooltip: _showPass ? 'Hide password' : 'Show password',
//                           icon: Icon(_showPass ? Icons.visibility_off : Icons.visibility),
//                           onPressed: () => setState(() => _showPass = !_showPass),
//                         ),
//                       ),
//                       obscureText: !_showPass,
//                       textInputAction: TextInputAction.done,
//                       onFieldSubmitted: (_) => _doLogin(),
//                       validator: (v) => (v == null || v.isEmpty) ? 'Enter password' : null,
//                     ),
//                     const SizedBox(height: 12),
//                     if (_error != null)
//                       Text(_error!, style: TextStyle(color: Colors.red.shade700)),
//                     const SizedBox(height: 8),
//                     SizedBox(
//                       width: double.infinity,
//                       child: FilledButton(
//                         onPressed: _busy ? null : _doLogin,
//                         child: _busy
//                             ? const SizedBox(
//                           height: 16,
//                           width: 16,
//                           child: CircularProgressIndicator(strokeWidth: 2),
//                         )
//                             : const Text('Sign in'),
//                       ),
//                     ),
//                     const SizedBox(height: 6),
//                     const Text(
//                       'Use the single account you created in Firebase.',
//                       style: TextStyle(fontSize: 12, color: Colors.black54),
//                     ),
//                   ],
//                 ),
//               ),
//             ),
//           ),
//         ),
//       ),
//     );
//   }
// }
//
// /// ===== Dashboard =====
// class Dashboard extends StatefulWidget {
//   const Dashboard({super.key});
//   @override
//   State<Dashboard> createState() => _DashboardState();
// }
//
// class _DashboardState extends State<Dashboard> {
//   final _db = FirebaseFirestore.instance;
//   int _tab = 0; // 0=pills, 1=logs
//
//   @override
//   void initState() {
//     super.initState();
//     FcmService.initAndRegisterToken();
//   }
//
//   Stream<DocumentSnapshot<Map<String, dynamic>>> _stateStream() =>
//       _db.doc('devices/$DEVICE_ID/state/current').snapshots();
//
//   Stream<QuerySnapshot<Map<String, dynamic>>> _logsStream() =>
//       _db.collection('devices/$DEVICE_ID/logs').orderBy('at', descending: true).limit(100).snapshots();
//
//   Stream<DocumentSnapshot<Map<String, dynamic>>> _labelsStream() =>
//       _db.doc('devices/$DEVICE_ID/labels/current').snapshots();
//
//   Future<void> _send({required int pill, required String field, required int value}) async {
//     await _db.doc('devices/$DEVICE_ID/commands/next').set({
//       'pill': pill,
//       'field': field,
//       'value': value,
//       'at': FieldValue.serverTimestamp(),
//     });
//     if (!mounted) return;
//     ScaffoldMessenger.of(context)
//         .showSnackBar(SnackBar(content: Text('Sent: pill $pill, $field = $value')));
//   }
//
//   Future<void> _setLabel(int pill, String? label) async {
//     final doc = _db.doc('devices/$DEVICE_ID/labels/current');
//     final key = 'pill$pill';
//     if (label == null || label.trim().isEmpty) {
//       await doc.set({key: FieldValue.delete()}, SetOptions(merge: true));
//     } else {
//       await doc.set({key: label.trim()}, SetOptions(merge: true));
//     }
//   }
//
//   Future<void> _promptRename(int pill, String current) async {
//     final ctrl = TextEditingController(text: current);
//     final res = await showDialog<String?>(
//       context: context,
//       builder: (c) => AlertDialog(
//         title: Text('Rename Pill $pill'),
//         content: TextField(
//           controller: ctrl,
//           autofocus: true,
//           decoration: const InputDecoration(
//             labelText: 'Optional label (e.g., Tylenol)',
//             hintText: 'Leave empty to clear',
//           ),
//         ),
//         actions: [
//           TextButton(onPressed: () => Navigator.pop(c, null), child: const Text('Cancel')),
//           TextButton(onPressed: () => Navigator.pop(c, ''), child: const Text('Clear')),
//           FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('Save')),
//         ],
//       ),
//     );
//     if (res == null) return; // cancelled
//     await _setLabel(pill, res.isEmpty ? null : res);
//     if (!mounted) return;
//     ScaffoldMessenger.of(context)
//         .showSnackBar(SnackBar(content: Text(res.isEmpty ? 'Label cleared' : 'Label saved: $res')));
//   }
//
//   @override
//   Widget build(BuildContext context) {
//     final title = _tab == 0 ? 'MediLock • Pills' : 'MediLock • Logs';
//     return Scaffold(
//       appBar: AppBar(
//         title: Text(title),
//         actions: [
//           PopupMenuButton<String>(
//             onSelected: (v) async {
//               if (v == 'logout') {
//                 await FirebaseAuth.instance.signOut();
//               }
//             },
//             itemBuilder: (c) => const [
//               PopupMenuItem(value: 'logout', child: Text('Log out')),
//             ],
//           )
//         ],
//       ),
//       body: _tab == 0
//           ? Column(
//         children: [
//           const Padding(
//             padding: EdgeInsets.only(top: 6),
//             child: Text('Scroll to see all 5 pills', style: TextStyle(fontSize: 12)),
//           ),
//           const SizedBox(height: 6),
//           Expanded(
//             child: StreamBuilder(
//               stream: _stateStream(),
//               builder: (context, stateSnap) {
//                 final stateRaw = stateSnap.data?.data() ?? {};
//                 final stateMap = Map<String, dynamic>.from(stateRaw);
//                 return StreamBuilder(
//                   stream: _labelsStream(),
//                   builder: (context, labelsSnap) {
//                     final labelsRaw = labelsSnap.data?.data() ?? {};
//                     final labelsMap = Map<String, dynamic>.from(labelsRaw);
//                     return ListView.builder(
//                       padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
//                       itemCount: 5,
//                       itemBuilder: (context, idx) {
//                         final pill = idx + 1;
//                         final key = 'pill$pill';
//                         final mm = stateMap[key];
//                         final m = (mm is Map)
//                             ? Map<String, dynamic>.from(mm as Map)
//                             : <String, dynamic>{};
//
//                         final freq0 = (m['freq'] is int) ? m['freq'] as int : 1;
//                         final freq = freq0.clamp(1, 4).toInt();
//                         final threshold = (m['threshold'] is int) ? m['threshold'] as int : 5;
//                         final stock = (m['stock'] is int) ? m['stock'] as int : 0;
//
//                         final labelRaw = labelsMap[key];
//                         final label = (labelRaw is String) ? labelRaw : '';
//
//                         return PillCard(
//                           pill: pill,
//                           label: label,
//                           freq: freq,
//                           threshold: threshold,
//                           stock: stock,
//                           onRename: () => _promptRename(pill, label),
//                           onSetFreq: (v) => _send(pill: pill, field: 'freq', value: v),
//                           onSetThreshold: (v) => _send(pill: pill, field: 'threshold', value: v),
//                           onSetStock: (v) => _send(pill: pill, field: 'stock', value: v),
//                           onDispense: () => _send(pill: pill, field: 'dispense', value: 1),
//                         );
//                       },
//                     );
//                   },
//                 );
//               },
//             ),
//           ),
//         ],
//       )
//           : _LogsView(stream: _logsStream()),
//       bottomNavigationBar: NavigationBar(
//         selectedIndex: _tab,
//         onDestinationSelected: (i) => setState(() => _tab = i),
//         destinations: const [
//           NavigationDestination(icon: Icon(Icons.medication), label: 'Pills'),
//           NavigationDestination(icon: Icon(Icons.list_alt), label: 'Logs'),
//         ],
//       ),
//     );
//   }
// }
//
// class _LogsView extends StatelessWidget {
//   final Stream<QuerySnapshot<Map<String, dynamic>>> stream;
//   const _LogsView({required this.stream});
//   @override
//   Widget build(BuildContext context) {
//     final fmt = DateFormat('MMM d, h:mm a');
//     return StreamBuilder(
//       stream: stream,
//       builder: (context, snap) {
//         final docs = snap.data?.docs ?? [];
//         return ListView.builder(
//           padding: const EdgeInsets.all(12),
//           itemCount: docs.length,
//           itemBuilder: (context, i) {
//             final raw = docs[i].data();
//             final d = Map<String, dynamic>.from(raw);
//
//             final type = (d['type'] ?? '') as String;
//             final pill = (d['pill'] is int) ? d['pill'] as int : 0;
//             final msg = (d['msg'] ?? '') as String;
//
//             final stock = (d['stock'] is int) ? d['stock'] as int : null;
//             final freq = (d['freq'] is int) ? d['freq'] as int : null;
//             final threshold = (d['threshold'] is int) ? d['threshold'] as int : null;
//
//             DateTime? at;
//             final atRaw = d['at'];
//             if (atRaw is Timestamp) at = atRaw.toDate();
//             final when = (at != null) ? fmt.format(at) : '';
//
//             return Card(
//               child: ListTile(
//                 dense: true,
//                 leading: Icon(
//                   type == 'alert' ? Icons.notification_important : Icons.timeline,
//                   color: type == 'alert' ? Colors.redAccent : Colors.blueGrey,
//                 ),
//                 title: Text(type == 'alert' ? 'Alert • Pill $pill' : 'Telemetry • Pill $pill'),
//                 subtitle: Text([
//                   if (msg.isNotEmpty) msg,
//                   if (stock != null) 'stock=$stock',
//                   if (freq != null) 'freq=$freq',
//                   if (threshold != null) 'threshold=$threshold',
//                   if (when.isNotEmpty) when,
//                 ].join(' · ')),
//               ),
//             );
//           },
//         );
//       },
//     );
//   }
// }
//
// class PillCard extends StatefulWidget {
//   final int pill, freq, threshold, stock;
//   final String label; // optional
//   final VoidCallback onRename;
//   final ValueChanged<int> onSetFreq, onSetThreshold, onSetStock;
//   final VoidCallback onDispense;
//   const PillCard({
//     super.key,
//     required this.pill,
//     required this.freq,
//     required this.threshold,
//     required this.stock,
//     required this.label,
//     required this.onRename,
//     required this.onSetFreq,
//     required this.onSetThreshold,
//     required this.onSetStock,
//     required this.onDispense,
//   });
//   @override
//   State<PillCard> createState() => _PillCardState();
// }
//
// class _PillCardState extends State<PillCard> {
//   late int _freq = widget.freq.clamp(1, 4).toInt();
//   late int _threshold = widget.threshold;
//   late int _stockInput = widget.stock;
//
//   @override
//   void didUpdateWidget(covariant PillCard oldWidget) {
//     super.didUpdateWidget(oldWidget);
//     _freq = widget.freq.clamp(1, 4).toInt();
//     _threshold = widget.threshold;
//     _stockInput = widget.stock;
//   }
//
//   @override
//   Widget build(BuildContext context) {
//     final low = widget.stock <= widget.threshold;
//     final width = MediaQuery.of(context).size.width;
//     final narrow = width < 420;
//
//     final title = widget.label.trim().isEmpty
//         ? 'Pill ${widget.pill}'
//         : 'Pill ${widget.pill} • ${widget.label}';
//
//     return Card(
//       margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
//       child: Padding(
//         padding: const EdgeInsets.all(12),
//         child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
//           Row(children: [
//             CircleAvatar(child: Text('${widget.pill}')),
//             const SizedBox(width: 12),
//             Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
//             IconButton(
//               tooltip: 'Rename',
//               onPressed: widget.onRename,
//               icon: const Icon(Icons.edit),
//             ),
//             const SizedBox(width: 6),
//             Chip(
//               label: Text('Stock: ${widget.stock}'),
//               backgroundColor: low ? Colors.red.shade100 : Colors.green.shade100,
//               labelStyle:
//               TextStyle(color: low ? Colors.red.shade700 : Colors.green.shade700),
//             ),
//           ]),
//           const SizedBox(height: 10),
//
//           if (narrow)
//             Column(
//               crossAxisAlignment: CrossAxisAlignment.stretch,
//               children: [
//                 _FreqRow(
//                     freq: _freq,
//                     onChanged: (v) {
//                       setState(() => _freq = v);
//                       widget.onSetFreq(v);
//                     }),
//                 const SizedBox(height: 8),
//                 _NumField(
//                   label: 'Amount of pills before refill is required',
//                   value: _threshold,
//                   onSubmitted: (v) {
//                     setState(() => _threshold = v);
//                     widget.onSetThreshold(v);
//                   },
//                 ),
//                 const SizedBox(height: 8),
//                 _NumField(
//                   label: 'Set Stock',
//                   value: _stockInput,
//                   onSubmitted: (v) {
//                     setState(() => _stockInput = v);
//                     widget.onSetStock(v);
//                   },
//                 ),
//                 const SizedBox(height: 8),
//                 FilledButton.icon(
//                   onPressed: widget.onDispense,
//                   icon: const Icon(Icons.local_pharmacy),
//                   label: const Text('Dispense 1'),
//                 ),
//               ],
//             )
//           else
//             Wrap(
//               spacing: 12,
//               runSpacing: 10,
//               crossAxisAlignment: WrapCrossAlignment.center,
//               children: [
//                 _FreqRow(
//                     freq: _freq,
//                     onChanged: (v) {
//                       setState(() => _freq = v);
//                       widget.onSetFreq(v);
//                     }),
//                 ConstrainedBox(
//                   constraints: const BoxConstraints.tightFor(width: 150),
//                   child: _NumField(
//                     label: 'Threshold',
//                     value: _threshold,
//                     onSubmitted: (v) {
//                       setState(() => _threshold = v);
//                       widget.onSetThreshold(v);
//                     },
//                   ),
//                 ),
//                 ConstrainedBox(
//                   constraints: const BoxConstraints.tightFor(width: 150),
//                   child: _NumField(
//                     label: 'Set Stock',
//                     value: _stockInput,
//                     onSubmitted: (v) {
//                       setState(() => _stockInput = v);
//                       widget.onSetStock(v);
//                     },
//                   ),
//                 ),
//                 FilledButton.icon(
//                   onPressed: widget.onDispense,
//                   icon: const Icon(Icons.local_pharmacy),
//                   label: const Text('Dispense 1'),
//                 ),
//               ],
//             ),
//         ]),
//       ),
//     );
//   }
// }
//
// class _FreqRow extends StatelessWidget {
//   final int freq;
//   final ValueChanged<int> onChanged;
//   const _FreqRow({required this.freq, required this.onChanged});
//
//   @override
//   Widget build(BuildContext context) {
//     return Row(mainAxisSize: MainAxisSize.min, children: [
//       const Text('Frequency:'),
//       const SizedBox(width: 8),
//       DropdownButton<int>(
//         value: freq,
//         items: const [
//           DropdownMenuItem(value: 1, child: Text('Once/day')),
//           DropdownMenuItem(value: 2, child: Text('Twice/day')),
//           DropdownMenuItem(value: 3, child: Text('3×/day')),
//           DropdownMenuItem(value: 4, child: Text('4×/day')),
//         ],
//         onChanged: (v) {
//           if (v != null) onChanged(v);
//         },
//       ),
//     ]);
//   }
// }
//
// class _NumField extends StatelessWidget {
//   final String label;
//   final int value;
//   final ValueChanged<int> onSubmitted;
//   const _NumField({required this.label, required this.value, required this.onSubmitted});
//
//   @override
//   Widget build(BuildContext context) {
//     return TextFormField(
//       initialValue: '$value',
//       keyboardType: TextInputType.number,
//       decoration: InputDecoration(
//         labelText: label,
//         border: const OutlineInputBorder(),
//         isDense: true,
//       ),
//       onFieldSubmitted: (txt) {
//         final v = int.tryParse(txt.trim());
//         if (v != null) onSubmitted(v);
//       },
//     );
//   }
// }
//
// /// ===== FCM service =====
// class FcmService {
//   static final _messaging = FirebaseMessaging.instance;
//   static bool _inited = false;
//
//   static Future<void> initAndRegisterToken() async {
//     if (_inited) return;
//     _inited = true;
//
//     await _messaging.requestPermission(alert: true, badge: true, sound: true);
//
//     final db  = FirebaseFirestore.instance;
//     final uid = FirebaseAuth.instance.currentUser?.uid;
//
//     Future<void> _saveToken(String token) async {
//       final now = FieldValue.serverTimestamp();
//
//       // (existing) per-user copy — optional but fine to keep
//       if (uid != null) {
//         await db.doc('users/$uid/fcmTokens/$token').set({
//           'token': token,
//           'platform': 'android',
//           'updatedAt': now,
//         }, SetOptions(merge: true));
//       }
//
//       // ✅ NEW: device-scoped copy used by Cloud Function
//       await db.doc('devices/$DEVICE_ID/fcmTokens/$token').set({
//         'token': token,
//         'platform': 'android',
//         'updatedAt': now,
//       }, SetOptions(merge: true));
//     }
//
//     final token = await _messaging.getToken();
//     if (token != null) await _saveToken(token);
//
//     _messaging.onTokenRefresh.listen((newToken) async {
//       await _saveToken(newToken);
//     });
//
//     FirebaseMessaging.onMessage.listen((msg) {
//       final ctx = _rootScaffoldMessengerKey.currentContext;
//       final body = msg.notification?.body ?? msg.data['body'] ?? 'New message';
//       if (ctx != null) {
//         ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(body)));
//       }
//     });
//   }
// }
//
//
//
