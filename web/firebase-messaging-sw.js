// Web push: tarayıcı kapalıyken gelen borç hatırlatmalarını gösterir.
importScripts('https://www.gstatic.com/firebasejs/11.10.0/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/11.10.0/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: 'AIzaSyCWZEKVq7CuCulOKGpSIH3xUynYd2ldaFU',
  authDomain: 'papatya-apt.firebaseapp.com',
  projectId: 'papatya-apt',
  storageBucket: 'papatya-apt.firebasestorage.app',
  messagingSenderId: '476536794721',
  appId: '1:476536794721:web:23e17e25453b255ac64420',
});

firebase.messaging();
