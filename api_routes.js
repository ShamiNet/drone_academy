// api_routes.js

const express = require('express');
const router = express.Router();
const axios = require('axios');
const { db, admin, GEMINI_API_KEY, FIREBASE_API_KEY } = require('./firebase_config');

// ==========================================
// 🛠️ الدوال المساعدة المركزية (Utilities)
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

const getRequesterUid = (body = {}) => body?.requester?.uid || body?.requester?.id || null;

const isPrivilegedRole = (role = '') => ['owner', 'admin', 'trainer'].includes(String(role).toLowerCase());

const resolveRequester = async (body = {}) => {
  const requesterUid = getRequesterUid(body);
  if (!requesterUid) return { ok: false, status: 401, error: 'MISSING_REQUESTER' };
  const userDoc = await db.collection('users').doc(requesterUid).get();
  if (!userDoc.exists) return { ok: false, status: 403, error: 'FORBIDDEN' };
  const role = (userDoc.data()?.role || '').toLowerCase();
  return { ok: true, requesterUid, role };
};

const serializeTimestamps = (data = {}) => {
    const result = { ...data };
    for (const key in result) {
        if (result[key] && typeof result[key].toDate === 'function') {
            result[key] = result[key].toDate().toISOString();
        }
    }
    return result;
};

// تجميع الموارد لتمريرها للملفات المقسمة
const utils = { snapshotToArray, asInt, sortTrainings, getRequesterUid, isPrivilegedRole, resolveRequester, serializeTimestamps };
const config = { db, admin, GEMINI_API_KEY, FIREBASE_API_KEY, axios };

// ==========================================
// 🔗 استدعاء المسارات المقسمة (Modular Routes)
// ==========================================
require('./routes/auth_users')(router, config, utils);
require('./routes/ai_learning')(router, config, utils);
require('./routes/assets_system')(router, config, utils);
require('./routes/tasks_progress')(router, config, utils);

router.get('/ping', (req, res) => res.send('pong'));

console.log("🚀 تم قراءة ملف api_routes.js وتفعيل جميع المسارات المقسمة!");

module.exports = router;
