import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../core/data/database/firebase_options.dart';

/// App initialization: Firebase and other core services.
/// Called once before runApp.
Future<void> bootstrap() async {
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );

    // Enable Firestore offline persistence so the app continues working
    // without internet. Pending writes are automatically synced when
    // connectivity is restored, with Firestore's built-in conflict resolution.
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
    );
  } catch (e) {
    // Log initialization failure — app will proceed but data won't persist.
    // This usually means firebase_options.dart has placeholder credentials.
    debugPrint('[bootstrap] Firebase initialization error: $e');
    debugPrint('[bootstrap] IMPORTANT: Replace placeholder keys in firebase_options.dart with your real Firebase project credentials.');
  }
}
