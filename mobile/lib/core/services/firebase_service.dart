import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import '../config/firebase_options.dart';
import '../models/app_models.dart';

class CloudVoiceAudio {
  final String base64Audio;
  final String mimeType;
  const CloudVoiceAudio(this.base64Audio, this.mimeType);
}

class CloudAssistantReply {
  final String reply;
  final AppLang lang;
  final List<String> actionsExecuted;
  const CloudAssistantReply(this.reply, this.lang, this.actionsExecuted);
}

class FirebaseService {
  bool _initialized = false;
  bool get isCloudEnabled => _initialized;

  String? get uid => _initialized ? FirebaseAuth.instance.currentUser?.uid : null;
  bool get isAnonymous => _initialized ? (FirebaseAuth.instance.currentUser?.isAnonymous ?? true) : true;
  String? get userEmail => _initialized ? FirebaseAuth.instance.currentUser?.email : null;

  Future<bool> initialize() async {
    if (!DefaultFirebaseOptions.isConfigured) {
      _initialized = false;
      return false;
    }
    try {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
      FirebaseFirestore.instance.settings = const Settings(persistenceEnabled: true);

      final auth = FirebaseAuth.instance;
      if (auth.currentUser == null) {
        await auth.signInAnonymously();
      }
      _initialized = true;
      await registerFcmToken();
      return true;
    } catch (_) {
      _initialized = false;
      return false;
    }
  }

  Future<void> registerFcmToken() async {
    if (!_initialized || uid == null) return;
    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);
      final token = await messaging.getToken();
      if (token != null && token.isNotEmpty) {
        await FirebaseFirestore.instance.collection('users').doc(uid).set({
          'fcmTokens': FieldValue.arrayUnion([token]),
          'updatedAtMs': DateTime.now().toUtc().millisecondsSinceEpoch,
        }, SetOptions(merge: true));
      }
    } catch (_) {}
  }

  Future<String?> linkEmailPassword(String email, String password) async {
    if (!_initialized) return 'Cloud Firebase not configured yet.';
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null && user.isAnonymous) {
        final cred = EmailAuthProvider.credential(email: email.trim(), password: password);
        await user.linkWithCredential(cred);
      } else {
        await FirebaseAuth.instance.signInWithEmailAndPassword(email: email.trim(), password: password);
      }
      return null;
    } on FirebaseAuthException catch (e) {
      return e.message ?? e.code;
    } catch (e) {
      return e.toString();
    }
  }

  Future<CloudAssistantReply?> chatWithAssistant({
    required String text,
    required String timezone,
    required String sessionId,
  }) async {
    if (!_initialized) return null;
    try {
      final callable = FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('chatWithAssistant');
      final res = await callable.call({
        'text': text,
        'timezone': timezone,
        'sessionId': sessionId,
      });
      final map = Map<String, dynamic>.from(res.data as Map);
      final lang = AppLang.values.firstWhere(
        (l) => l.name == map['lang'],
        orElse: () => AppLang.uz,
      );
      final actions = List<String>.from((map['actionsExecuted'] as List?) ?? []);
      return CloudAssistantReply((map['reply'] ?? '').toString(), lang, actions);
    } catch (_) {
      return null;
    }
  }

  Future<CloudVoiceAudio?> synthesizeSpeech({
    required String text,
    required AppLang lang,
    required String voiceStyle,
  }) async {
    if (!_initialized) return null;
    try {
      final callable = FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('synthesizeSpeech');
      final res = await callable.call({
        'text': text,
        'lang': lang.name,
        'voiceName': voiceStyle == 'male' ? 'Charon' : 'Aoede',
      });
      final map = Map<String, dynamic>.from(res.data as Map);
      if (map['fallbackToDeviceTts'] == true || map['audioBase64'] == null) {
        return null;
      }
      return CloudVoiceAudio(
        map['audioBase64'].toString(),
        (map['mimeType'] ?? 'audio/wav').toString(),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> syncReminder(ReminderModel rem) async {
    if (!_initialized || uid == null) return;
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('reminders')
          .doc(rem.id)
          .set(rem.toJson(), SetOptions(merge: true));
    } catch (_) {}
  }

  Future<void> deleteReminder(String id) async {
    if (!_initialized || uid == null) return;
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('reminders')
          .doc(id)
          .delete();
    } catch (_) {}
  }

  Future<void> syncFinance(FinanceModel fin) async {
    if (!_initialized || uid == null) return;
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('finance')
          .doc(fin.id)
          .set(fin.toJson(), SetOptions(merge: true));
    } catch (_) {}
  }

  Future<void> deleteFinance(String id) async {
    if (!_initialized || uid == null) return;
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('finance')
          .doc(id)
          .delete();
    } catch (_) {}
  }

  Future<void> syncMemory(MemoryModel mem) async {
    if (!_initialized || uid == null) return;
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('memories')
          .doc(mem.id)
          .set(mem.toJson(), SetOptions(merge: true));
    } catch (_) {}
  }

  Future<void> deleteMemory(String id) async {
    if (!_initialized || uid == null) return;
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('memories')
          .doc(id)
          .delete();
    } catch (_) {}
  }

  Future<List<ReminderModel>> fetchReminders() async {
    if (!_initialized || uid == null) return [];
    final snap = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('reminders')
        .orderBy('dueAtUtcMs')
        .get();
    return snap.docs.map((d) => ReminderModel.fromJson(jsonDecode(jsonEncode(d.data())) as Map<String, dynamic>)).toList();
  }
}
