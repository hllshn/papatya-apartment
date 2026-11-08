// Firebase yapılandırması — proje: papatya-apt
// (flutterfire configure çıktısıyla aynı biçim; iOS daha sonra eklenecek)
//
// Not: Bu değerler gizli anahtar değildir; Firebase istemci yapılandırmasıdır.
// Veri güvenliği firestore.rules ile sağlanır.

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        // iOS henüz kaydedilmedi → uygulama demo moduna düşer.
        throw UnsupportedError('Bu platform için Firebase henüz yapılandırılmadı.');
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyCWZEKVq7CuCulOKGpSIH3xUynYd2ldaFU',
    appId: '1:476536794721:web:23e17e25453b255ac64420',
    messagingSenderId: '476536794721',
    projectId: 'papatya-apt',
    authDomain: 'papatya-apt.firebaseapp.com',
    storageBucket: 'papatya-apt.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBSP4puH0agUaWiX_T_rNMZ0AVkk2XZZ7U',
    appId: '1:476536794721:android:264a1d0c51317c6dc64420',
    messagingSenderId: '476536794721',
    projectId: 'papatya-apt',
    storageBucket: 'papatya-apt.firebasestorage.app',
  );
}
