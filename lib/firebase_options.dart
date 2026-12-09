import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }

    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        throw UnsupportedError(
          'Firebase is not configured for this platform.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyDmNcSDk-hvFl-W8dFQjm4AsspcMvGmrHQ',
    appId: '1:212375016876:web:ea8b22af8fbea90e195609',
    messagingSenderId: '212375016876',
    projectId: 'lifequest-alesis',
    authDomain: 'lifequest-alesis.firebaseapp.com',
    storageBucket: 'lifequest-alesis.firebasestorage.app',
    measurementId: 'G-PXGNMMXBF1',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyDff3x80Wzo4IrxOZLYB0zNJBUSmHBLFcc',
    appId: '1:212375016876:android:837d01f0a83c0927195609',
    messagingSenderId: '212375016876',
    projectId: 'lifequest-alesis',
    storageBucket: 'lifequest-alesis.firebasestorage.app',
  );
}
