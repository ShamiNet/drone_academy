const express = require('express');
const router = express.Router();
const axios = require('axios');
const { db, admin, GEMINI_API_KEY, FIREBASE_API_KEY } = require('./firebase_config');

// ==========================================
// 🛠️ الدوال المساعدة (Utilities)
// ==========================================
const snapshotToArray = (snapshot) => {
    return snapshot.docs.map(doc => {
        const data = doc.data();
        for (const key in data) {
            if (data[key] && typeof data[key].toDate === 'function') {
                data[key] = data[key].toDate().toISOString();
            }
        }
        return { id: doc.id, ...data };
    });
};

const asInt = (value, fallback = 0) => {
    if (typeof value === 'number') return Math.trunc(value);
    const parsed = parseInt(value, 10);
    return Number.isNaN(parsed) ? fallback : parsed;
};

const sortTrainings = (trainings) => {
    return [...trainings].sort((a, b) => {
        const levelComparison = asInt(a.level) - asInt(b.level);
        if (levelComparison !== 0) return levelComparison;
        const orderComparison = asInt(a.order, 999999) - asInt(b.order, 999999);
        if (orderComparison !== 0) return orderComparison;
        return String(a.title || '').localeCompare(String(b.title || ''), 'ar');
    });
};

// ==========================================
// 🔐 نظام الحماية والمصادقة (Auth & Device Ban)
// ==========================================
router.post('/signup', async (req, res) => {
    const { email, password, displayName, role, fcmToken, deviceId } = req.body;
    try {
        if (deviceId) {
            const banDoc = await db.collection('blocked_devices').doc(deviceId).get();
            if (banDoc.exists) return res.status(403).json({ success: false, error: "DEVICE_BANNED", reason: banDoc.data().reason });
        }
        const userRecord = await admin.auth().createUser({ email, password, displayName });
        const userData = {
            uid: userRecord.uid, email, displayName, role: role || 'trainee', photoUrl: '',
            fcmToken: fcmToken || '', createdAt: admin.firestore.Timestamp.now(),
            isBlocked: false, lastDeviceId: deviceId, canViewProgress: true, canViewCompetitions: true
        };
        await db.collection('users').doc(userRecord.uid).set(userData);
        res.json({ success: true, uid: userRecord.uid });
    } catch (error) { res.status(400).json({ success: false, error: error.message }); }
});

router.post('/login', async (req, res) => {
    const { email, password, deviceId } = req.body;
    try {
        if (deviceId) {
            const banDoc = await db.collection('blocked_devices').doc(deviceId).get();
            if (banDoc.exists) return res.status(403).json({ success: false, error: "DEVICE_BANNED", reason: banDoc.data().reason });
        }
        const authResponse = await axios.post(`https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=${FIREBASE_API_KEY}`, { email, password, returnSecureToken: true });
        const uid = authResponse.data.localId;
        const userRef = db.collection('users').doc(uid);
        const userDoc = await userRef.get();
        if (userDoc.exists && userDoc.data().isBlocked) return res.status(403).json({ success: false, error: "USER_BANNED" });
        
        const userData = userDoc.exists ? userDoc.data() : { uid, email, role: 'trainee' };
        if (deviceId) await userRef.update({ lastDeviceId: deviceId });
        
        res.json({ success: true, ...userData, uid, email });
    } catch (error) { res.status(400).json({ success: false, error: "فشل تسجيل الدخول" }); }
});

// ==========================================
// 🚁 نظام التدريبات (Trainings) - حل مشكلة 404
// ==========================================
router.get('/trainings', async (req, res) => {
    try {
        const s = await db.collection('trainings').orderBy('level').get();
        res.json(sortTrainings(snapshotToArray(s)));
    } catch (e) { res.status(500).send(e.message); }
});

router.get('/trainings/:id/steps', async (req, res) => {
    try {
        const s = await db.collection('trainings').doc(req.params.id).collection('steps').orderBy('order').get();
        res.json(snapshotToArray(s));
    } catch (e) { res.status(500).send(e.message); }
});

// ==========================================
// 📊 النتائج والملاحظات (مع منع التكرار)
// ==========================================
router.get('/results', async (req, res) => { 
    try { 
        let q = db.collection('results').orderBy('date', 'desc'); 
        if (req.query.traineeUid) q = q.where('traineeUid', '==', req.query.traineeUid); 
        res.json(snapshotToArray(await q.get())); 
    } catch (e) { res.status(500).send(e.message); } 
});

router.post('/results', async (req, res) => { 
    try { 
        if (req.body.clientMutationId) { 
            const existing = await db.collection('results').where('clientMutationId', '==', req.body.clientMutationId).limit(1).get(); 
            if (!existing.empty) return res.json({ success: true, duplicated: true, id: existing.docs[0].id }); 
        } 
        req.body.date = req.body.date ? admin.firestore.Timestamp.fromDate(new Date(req.body.date)) : admin.firestore.Timestamp.now(); 
        const doc = await db.collection('results').add(req.body); 
        res.json({ success: true, id: doc.id }); 
    } catch (e) { res.status(500).send(e.message); } 
});

router.get('/daily_notes', async (req, res) => { 
    try { 
        let q = db.collection('daily_notes').orderBy('date', 'desc'); 
        if (req.query.traineeUid) q = q.where('traineeUid', '==', req.query.traineeUid); 
        res.json(snapshotToArray(await q.get())); 
    } catch (e) { res.status(500).send(e.message); } 
});

router.post('/daily_notes', async (req, res) => { 
    try { 
        if (req.body.clientMutationId) { 
            const existing = await db.collection('daily_notes').where('clientMutationId', '==', req.body.clientMutationId).limit(1).get(); 
            if (!existing.empty) return res.json({ success: true, duplicated: true, id: existing.docs[0].id }); 
        } 
        req.body.date = req.body.date ? admin.firestore.Timestamp.fromDate(new Date(req.body.date)) : admin.firestore.Timestamp.now(); 
        const doc = await db.collection('daily_notes').add(req.body); 
        res.json({ success: true, id: doc.id }); 
    } catch (e) { res.status(500).send(e.message); } 
});

// ==========================================
// 📚 نظام الاختبارات (Quizzes) - حل مشكلة 404
// ==========================================
router.get('/quizzes', async (req, res) => {
    try {
        let q = db.collection('quizzes');
        if (req.query.level) q = q.where('level', '==', asInt(req.query.level));
        res.json(snapshotToArray(await q.get()));
    } catch (e) { res.status(500).send(e.message); }
});

router.post('/quizzes/submit', async (req, res) => {
    try {
        const { quizId, traineeUid, answers } = req.body;
        const quizDoc = await db.collection('quizzes').doc(quizId).get();
        const questions = quizDoc.data().questions;
        let score = 0;
        questions.forEach((q, i) => { if (q.correctOptionIndex === answers[i]) score += (q.points || 10); });
        const result = { quizId, traineeUid, earnedScore: score, date: new Date().toISOString() };
        await db.collection('quiz_results').add(result);
        res.json({ success: true, score });
    } catch (e) { res.status(500).send(e.message); }
});

// ==========================================
// 🏆 المسابقات (Competitions)
// ==========================================
router.get('/competitions', async (req, res) => { 
    try { res.json(snapshotToArray(await db.collection('competitions').get())); } 
    catch (e) { res.status(500).send(e.message); } 
});

router.get('/competition_entries', async (req, res) => {
  try {
    let q = db.collection('competition_entries');
    if (req.query.competitionId) q = q.where('competitionId', '==', req.query.competitionId);
    if (req.query.traineeUid) q = q.where('traineeUid', '==', req.query.traineeUid);
    const entries = snapshotToArray(await q.get()).sort((a, b) => Number(a.score || 0) - Number(b.score || 0));
    res.json(entries);
  } catch (e) { res.status(500).send(e.message); }
});

// ==========================================
// 👥 إدارة المستخدمين والصلاحيات
// ==========================================

// --- أضف هذا المسار الجديد للتحكم بالاختبارات النظرية ---
// --- أضف هذا المسار لكي يعمل زر الاختبارات النظرية في لوحة الإدارة ---
router.post('/users/toggle-quizzes-permission', async (req, res) => {
    try {
        const { uid, canView } = req.body;
        // تحديث حقل canViewQuizzes في قاعدة البيانات
        await db.collection('users').doc(uid).update({ 
            canViewQuizzes: canView 
        });
        res.json({ success: true, message: 'تم تحديث تصريح الاختبارات' });
    } catch (e) { 
        res.status(500).send(e.message); 
    }
});

// وفي دالة signup، يفضل إضافة الحقل بقيمة افتراضية (false) للأمان:
// canViewQuizzes: false
// ==========================================
// 👥 إدارة المستخدمين والصلاحيات
// ==========================================

// 1. جلب الكل (المسار الذي كان ينقصك ويسبب 404)
router.get('/users', async (req, res) => {
  try {
    let q = db.collection('users');
    if (req.query.role) q = q.where('role', '==', req.query.role);
    const s = await q.get();
    res.json(snapshotToArray(s));
  } catch (e) { res.status(500).send(e.message); }
});

// 2. جلب مستخدم واحد
router.get('/users/:id', async (req, res) => {
    try {
        const d = await db.collection('users').doc(req.params.id).get();
        res.json(d.exists ? { id: d.id, ...d.data() } : { error: 'NF' });
    } catch (e) { res.status(500).send(e.message); }
});

// 3. تحديث صلاحيات التدريبات
router.post('/users/toggle-progress-access', async (req, res) => {
    try { await db.collection('users').doc(req.body.uid).update({ canViewProgress: req.body.canView }); res.json({ success: true }); }
    catch (e) { res.status(500).send(e.message); }
});

// 4. تحديث صلاحيات المسابقات
router.post('/users/toggle-competitions-access', async (req, res) => {
    try { await db.collection('users').doc(req.body.uid).update({ canViewCompetitions: req.body.canView }); res.json({ success: true }); }
    catch (e) { res.status(500).send(e.message); }
});

// ==========================================
// 📈 التقدم والإعدادات
// ==========================================
router.get('/step_progress', async (req, res) => { 
    try { 
        let q = db.collection('step_progress'); 
        if (req.query.userId) q = q.where('userId', '==', req.query.userId); 
        if (req.query.trainingId) q = q.where('trainingId', '==', req.query.trainingId); 
        res.json(snapshotToArray(await q.get())); 
    } catch (e) { res.status(500).send(e.message); } 
});

router.get('/app_config', async (req, res) => {
  try {
    const d = await db.collection('app_status').doc('config').get();
    res.json(d.exists ? d.data() : { isEnabled: true, minVersion: '1.0.0', latestVersion: '1.0.3' });
  } catch (e) { res.status(500).send(e.message); }
});

router.get('/ping', (req, res) => res.send('pong'));

module.exports = router;