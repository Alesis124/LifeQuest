// Public Android client identifiers for es.alesis.lifequest. No admin credentials.
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

const androidFirebase = FirebaseOptions(
  apiKey: 'AIzaSyDff3x80Wzo4IrxOZLYB0zNJBUSmHBLFcc',
  appId: '1:212375016876:android:837d01f0a83c0927195609',
  messagingSenderId: '212375016876',
  projectId: 'lifequest-alesis',
  storageBucket: 'lifequest-alesis.firebasestorage.app',
);
const googleWebId =
    '212375016876-3hdi7q773p6bk9v52v274c6ojhg7otge.apps.googleusercontent.com';
GoogleSignIn googleClient() => GoogleSignIn(
  serverClientId: !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? const String.fromEnvironment(
          'GOOGLE_WEB_CLIENT_ID',
          defaultValue: googleWebId,
        )
      : null,
);
