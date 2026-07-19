const admin = require('firebase-admin');
const serviceAccount = require('./serviceAccountKey.json');

// 🔴 المفاتيح المعتمدة
const GEMINI_API_KEY = "AIzaSyCxOT0gwlljwQo-aupch1rE1IpLmL8lFbI";
const FIREBASE_API_KEY = "AIzaSyAkyFdkxYV8iaBYHD2rYF5VoLk4CI9ONEI";

admin.initializeApp({
  credential: admin.credential.cert(serviceAccount)
});

const db = admin.firestore();

module.exports = { db, admin, GEMINI_API_KEY, FIREBASE_API_KEY };
