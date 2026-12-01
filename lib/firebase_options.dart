// File generated manually.
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        return android;
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyCzx88TG7MfsdzDW2p-hcaSTuBbH5IGL2A',
    appId: '1:770565330981:android:390b9492df15dab64d47cc',
    messagingSenderId: '770565330981',
    projectId: 'unihub-b737b',
    authDomain: 'unihub-b737b.firebaseapp.com',
    storageBucket: 'unihub-b737b.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyCzx88TG7MfsdzDW2p-hcaSTuBbH5IGL2A',
    appId: '1:770565330981:android:390b9492df15dab64d47cc',
    messagingSenderId: '770565330981',
    projectId: 'unihub-b737b',
    storageBucket: 'unihub-b737b.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyCzx88TG7MfsdzDW2p-hcaSTuBbH5IGL2A',
    appId: '1:770565330981:android:390b9492df15dab64d47cc',
    messagingSenderId: '770565330981',
    projectId: 'unihub-b737b',
    storageBucket: 'unihub-b737b.firebasestorage.app',
    iosBundleId: 'com.example.unihubNew',
  );
}
