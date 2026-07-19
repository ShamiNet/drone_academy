// routes/assets_system.js

module.exports = (router, { db, admin }, utils) => {
    // 🛠️ سجلات المعدات والمخزون
    router.get('/equipment', async (req, res) => { 
        try { const snapshot = await db.collection('equipment').get(); res.json(utils.snapshotToArray(snapshot)); } 
        catch (e) { res.status(500).send(e.message); } 
    });
    router.post('/equipment', async (req, res) => {
        try {
            const payload = { ...req.body };
            delete payload.requester;
            if (payload.createdAt) payload.createdAt = admin.firestore.Timestamp.fromDate(new Date(payload.createdAt));
            await db.collection('equipment').add(payload);
            res.json({ success: true });
        } catch (e) { res.status(500).send(e.message); }
    });
    router.put('/equipment/:id', async (req, res) => {
        try {
            const payload = { ...req.body };
            delete payload.requester;
            await db.collection('equipment').doc(req.params.id).update(payload);
            res.json({ success: true });
        } catch (e) { res.status(500).send(e.message); }
    });
    router.delete('/equipment/:id', async (req, res) => {
        try { await db.collection('equipment').doc(req.params.id).delete(); res.json({ success: true }); } 
        catch (e) { res.status(500).send(e.message); }
    });
    router.get('/equipment_log', async (req, res) => { 
        try { 
            let q = db.collection('equipment_log'); 
            if (req.query.equipmentId) q = q.where('equipmentId', '==', req.query.equipmentId); 
            const snapshot = await q.get(); 
            let logs = utils.snapshotToArray(snapshot);
            
            for (let log of logs) {
                const uid = log.userId || log.uid || log.requesterUid; 
                if (uid) {
                    const userDoc = await db.collection('users').doc(uid).get();
                    if (userDoc.exists) log.userName = userDoc.data().displayName || userDoc.data().email || 'غير معروف';
                    else log.userName = 'مستخدم محذوف';
                } else { log.userName = log.userName || 'غير معروف'; }
            }
            logs.sort((a, b) => new Date(b.checkOutTime || 0) - new Date(a.checkOutTime || 0));
            res.json(logs); 
        } catch (e) { res.status(500).send(e.message); } 
    });
    router.post('/equipment_log', async (req, res) => {
        try {
            const payload = { ...req.body };
            if (payload.requester?.displayName) payload.userName = payload.requester.displayName;
            delete payload.requester;
            if (payload.checkOutTime) payload.checkOutTime = admin.firestore.Timestamp.fromDate(new Date(payload.checkOutTime));
            if (payload.checkInTime) payload.checkInTime = admin.firestore.Timestamp.fromDate(new Date(payload.checkInTime));
            await db.collection('equipment_log').add(payload);
            res.json({ success: true });
        } catch (e) { res.status(500).send(e.message); }
    });
    router.delete('/equipment_log/:id', async (req, res) => {
      try { await db.collection('equipment_log').doc(req.params.id).delete(); res.json({ success: true }); } 
      catch (e) { res.status(500).send(e.message); }
    });

    router.get('/inventory', async (req, res) => { 
        try { const snapshot = await db.collection('inventory').get(); res.json(utils.snapshotToArray(snapshot)); } 
        catch(e) { res.status(500).send(e.message); } 
    });
    router.post('/inventory', async (req, res) => {
        try {
            const payload = { ...req.body };
            delete payload.requester;
            if (payload.createdAt) payload.createdAt = admin.firestore.Timestamp.fromDate(new Date(payload.createdAt));
            await db.collection('inventory').add(payload);
            res.json({ success: true });
        } catch (e) { res.status(500).send(e.message); }
    });
    router.put('/inventory/:id', async (req, res) => {
        try {
            const payload = { ...req.body };
            delete payload.requester;
            await db.collection('inventory').doc(req.params.id).update(payload);
            res.json({ success: true });
        } catch (e) { res.status(500).send(e.message); }
    });
    router.delete('/inventory/:id', async (req, res) => {
        try { await db.collection('inventory').doc(req.params.id).delete(); res.json({ success: true }); } 
        catch (e) { res.status(500).send(e.message); }
    });
    router.get('/inventory_log', async (req, res) => { 
        try { 
            let q = db.collection('inventory_log'); 
            if (req.query.itemId) q = q.where('itemId', '==', req.query.itemId); 
            const snapshot = await q.get(); 
            let logs = utils.snapshotToArray(snapshot);
            
            for (let log of logs) {
                const uid = log.userId || log.uid || log.requesterUid; 
                if (uid) {
                    const userDoc = await db.collection('users').doc(uid).get();
                    if (userDoc.exists) log.userName = userDoc.data().displayName || userDoc.data().email || 'غير معروف';
                    else log.userName = 'مستخدم محذوف';
                } else { log.userName = log.userName || 'غير معروف'; }
            }
            logs.sort((a, b) => new Date(b.date || 0) - new Date(a.date || 0));
            res.json(logs); 
        } catch(e) { res.status(500).send(e.message); } 
    });
    router.post('/inventory_log', async (req, res) => {
        try {
            const payload = { ...req.body };
            if (payload.requester?.displayName) payload.userName = payload.requester.displayName;
            delete payload.requester;
            if (payload.date) payload.date = admin.firestore.Timestamp.fromDate(new Date(payload.date));
            await db.collection('inventory_log').add(payload);
            res.json({ success: true });
        } catch (e) { res.status(500).send(e.message); }
    });

    // 🚨 إدارة أخطاء النظام (System Errors)
    router.post('/system_errors', async (req, res) => {
        try {
            const errorData = req.body;
            errorData.serverTimestamp = admin.firestore.Timestamp.now();
            await db.collection('system_errors').add(errorData);
            res.json({ success: true });
        } catch (error) { res.status(500).json({ success: false, error: error.message }); }
    });
    router.get('/system_errors', async (req, res) => {
        try {
            const snapshot = await db.collection('system_errors').orderBy('serverTimestamp', 'desc').limit(100).get();
            res.json(utils.snapshotToArray(snapshot));
        } catch (error) { res.status(500).json({ success: false, error: error.message }); }
    });
    router.delete('/system_errors/:id', async (req, res) => {
        try { await db.collection('system_errors').doc(req.params.id).delete(); res.json({ success: true }); } 
        catch (error) { res.status(500).json({ success: false, error: error.message }); }
    });
    router.delete('/system_errors_all', async (req, res) => {
        try {
            const snapshot = await db.collection('system_errors').get();
            if (snapshot.empty) return res.json({ success: true, message: "لا توجد أخطاء لحذفها." });
            const MAX_BATCH_SIZE = 400;
            const docs = snapshot.docs;
            for (let i = 0; i < docs.length; i += MAX_BATCH_SIZE) {
                const batch = db.batch();
                docs.slice(i, i + MAX_BATCH_SIZE).forEach((doc) => batch.delete(doc.ref));
                await batch.commit();
            }
            res.json({ success: true, message: "تم حذف جميع السجلات بنجاح." });
        } catch (error) { res.status(500).json({ success: false, error: error.message }); }
    });

    // 📱 تحديثات التطبيق وإعداداته (Config)
    router.post('/check_version', async (req, res) => {
        const { currentVersion } = req.body;
        try {
            const configDoc = await db.collection('app_status').doc('config').get();
            const config = configDoc.exists ? configDoc.data() : {};
            const minRequiredVersion = config.minVersion || '1.0.0';
            const latestVersion = config.latestVersion || '1.0.2';
            const compareVersions = (v1, v2) => {
                const parts1 = v1.replace(/v/i, '').split('.').map(Number);
                const parts2 = v2.replace(/v/i, '').split('.').map(Number);
                for (let i = 0; i < 3; i++) { if ((parts1[i] || 0) > (parts2[i] || 0)) return 1; if ((parts1[i] || 0) < (parts2[i] || 0)) return -1; }
                return 0;
            };
            res.json({
                success: true, currentVersion, minRequiredVersion, latestVersion,
                isOutdated: compareVersions(currentVersion, minRequiredVersion) < 0,
                hasNewVersion: compareVersions(currentVersion, latestVersion) < 0,
                updateRequired: config.updateRequired || false,
                updateMessage: config.updateMessage || 'تحديث جديد متاح.',
                releaseLog: config.releaseLog || { appName: 'Drone Academy', version: latestVersion, highlights: [] },
                appConfig: { isEnabled: config.isEnabled !== false, updateUrl: config.updateUrl || '' }
            });
        } catch (error) { res.status(500).json({ success: false, error: error.message }); }
    });
    router.post('/update_version_config', async (req, res) => {
        const { requester, latestVersion, minVersion, updateRequired, updateMessage, releaseLog } = req.body;
        try {
            if (!requester?.uid) return res.status(401).json({ error: 'MISSING_REQUESTER' });
            const userDoc = await db.collection('users').doc(requester.uid).get();
            if (!userDoc.exists || !['admin', 'owner'].includes((userDoc.data().role || '').toLowerCase())) return res.status(403).json({ error: 'FORBIDDEN' });
            
            const updateData = { updatedAt: admin.firestore.Timestamp.now(), updatedBy: requester.uid };
            if (latestVersion) updateData.latestVersion = latestVersion;
            if (minVersion) updateData.minVersion = minVersion;
            if (updateRequired !== undefined) updateData.updateRequired = updateRequired;
            if (updateMessage) updateData.updateMessage = updateMessage;
            if (releaseLog) updateData.releaseLog = releaseLog;
            
            await db.collection('app_status').doc('config').set(updateData, { merge: true });
            res.json({ success: true, updatedConfig: updateData });
        } catch (error) { res.status(500).json({ success: false, error: error.message }); }
    });
    router.get('/app_config', async (req, res) => {
        try {
            const d = await db.collection('app_status').doc('config').get();
            res.json(d.exists ? d.data() : { isEnabled: true, minVersion: '1.0.0', latestVersion: '1.1.1+2' });
        } catch (e) { res.status(500).send(e.message); }
    });
    router.post('/app_config', async (req, res) => {
        try {
            const newConfig = req.body;
            await db.collection('app_status').doc('config').set(newConfig, { merge: true });
            res.json({ success: true, savedConfig: newConfig });
        } catch(e) { res.status(500).send(e.message); }
    });

    router.get('/owner/system-summary', async (req, res) => {
        try {
            const usersCount = (await db.collection('users').get()).size;
            const errorsCount = (await db.collection('system_errors').get()).size;
            const activeQuizzes = (await db.collection('quizzes').get()).size;
            res.json({ usersCount, errorsCount, activeQuizzes, serverStatus: 'العمليات مستقرة' });
        } catch (e) { res.status(500).send(e.message); }
    });

    // ==========================================
// 📢 نظام الإشعارات (Firebase Cloud Messaging) - [محدث وآمن]
// ==========================================
router.post('/notifications/broadcast', async (req, res) => {
    try {
        const { title, body } = req.body;
        if (!title || !body) {
            return res.status(400).json({ error: 'عنوان ونص الإشعار مطلوبان.' });
        }

        const usersSnapshot = await db.collection('users').get();
        if (usersSnapshot.empty) {
            return res.status(404).json({ message: 'لا يوجد مستخدمون مسجلون.' });
        }

        const now = admin.firestore.Timestamp.now();
        const tokens = [];
        const userIds = [];

        const docs = usersSnapshot.docs;
        const BATCH_SIZE = 400;
        for (let i = 0; i < docs.length; i += BATCH_SIZE) {
            const batch = db.batch();
            docs.slice(i, i + BATCH_SIZE).forEach((doc) => {
                const userData = doc.data();
                userIds.push(doc.id);

                // 1. ضمان الكتابة في الفايرستور لتقفز في شريط الواجهة الرئيسية الحية للتطبيق فوراً
                const notifRef = db.collection('user_notifications').doc();
                batch.set(notifRef, {
                    uid: doc.id,
                    title,
                    body,
                    data: { type: 'broadcast' },
                    isRead: false,
                    createdAt: now,
                });

                if (userData.fcmToken && typeof userData.fcmToken === 'string' && userData.fcmToken.trim() !== '') {
                    tokens.push(userData.fcmToken.trim());
                }
            });
            await batch.commit();
        }

        const uniqueTokens = [...new Set(tokens)];
        if (uniqueTokens.length === 0) {
            return res.status(200).json({
                success: true,
                message: 'تم حفظ الإشعار داخل التطبيق بنجاح. لا توجد أجهزة نشطة لإرسال Push.',
                inAppCount: userIds.length,
                successCount: 0,
            });
        }

        let totalSuccess = 0;
        let totalFailure = 0;

        // 2. استخدام الدالة المحدثة الآمنة المتوافقة مع حزمة firebase-admin الحديثة
        for (let i = 0; i < uniqueTokens.length; i += 500) {
            const chunk = uniqueTokens.slice(i, i + 500);
            const message = {
                notification: { title, body },
                tokens: chunk,
            };
            
            // الحل البديل والتكتيكي الصحيح للحزم الجديدة
            const response = await admin.messaging().sendEachForMulticast(message);
            totalSuccess += response.successCount;
            totalFailure += response.failureCount;
        }

        console.log(`📡 بث إشعار: in-app=${userIds.length} | push نجاح=${totalSuccess} | فشل=${totalFailure}`);

        res.status(200).json({
            success: true,
            message: 'تم إرسال التعميم بنجاح وتحديث شريط الواجهة.',
            inAppCount: userIds.length,
            successCount: totalSuccess,
            failureCount: totalFailure,
        });
    } catch (error) {
        console.error('❌ خطأ في إرسال البث الجماعي:', error.message || error);
        res.status(500).json({ error: 'حدث خطأ داخلي في سيرفر الإشعارات.' });
    }
});
};
