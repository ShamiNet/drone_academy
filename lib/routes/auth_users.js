// routes/auth_users.js

module.exports = (router, { db, admin, FIREBASE_API_KEY, axios }, utils) => {
    // 🔐 نظام الحماية والمصادقة
    router.post('/signup', async (req, res) => {
        const { email, password, displayName, role, fcmToken, deviceId } = req.body;
        try {
            if (deviceId) {
                const banDoc = await db.collection('blocked_devices').doc(deviceId).get();
                if (banDoc.exists) return res.status(403).json({ success: false, error: "DEVICE_BANNED", reason: banDoc.data().reason });
            }
            const userRecord = await admin.auth().createUser({ email, password, displayName });
            const defaultPermissions = {
                canViewProgress: true,
                canViewCompetitions: true,
                canViewQuizzes: false,
            };
            const userData = {
                uid: userRecord.uid, email, displayName, role: role || 'trainee', photoUrl: '',
                fcmToken: fcmToken || '', createdAt: admin.firestore.Timestamp.now(),
                isBlocked: false, lastDeviceId: deviceId,
                permissions: defaultPermissions,
                ...defaultPermissions,
            };
            await db.collection('users').doc(userRecord.uid).set(userData);
            res.json({ success: true, uid: userRecord.uid });
        } catch (error) { res.status(400).json({ success: false, error: error.message }); }
    });

    router.post('/login', async (req, res) => {
        // ✅ 1. أضف fcmToken هنا لاستقباله من التطبيق
        const { email, password, deviceId, fcmToken } = req.body; 
        try {
            if (deviceId) {
                const banDoc = await db.collection('blocked_devices').doc(deviceId).get();
                if (banDoc.exists) return res.status(403).json({ success: false, error: "DEVICE_BANNED", reason: banDoc.data().reason });
            }
            const authResponse = await axios.post(`https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=${FIREBASE_API_KEY}`, { email, password, returnSecureToken: true });
            const uid = authResponse.data.localId;
            const userRef = db.collection('users').doc(uid);
            const userDoc = await userRef.get();
            
            let userData = userDoc.exists ? userDoc.data() : { uid, email, role: 'trainee' };
            if (userData.isBlocked) return res.status(403).json({ success: false, error: "USER_BANNED" });
            
            // ✅ 2. تحديث التوكن ومعرف الجهاز في قاعدة البيانات
            let updatePayload = {};
            if (deviceId) updatePayload.lastDeviceId = deviceId;
            if (fcmToken) updatePayload.fcmToken = fcmToken; // إضافة التوكن الجديد
            // داخل مسار /login بعد تحديث التوكن
            if (fcmToken) {
                updatePayload.fcmToken = fcmToken;
                console.log(`✅ [FCM] تم تحديث التوكن للمستخدم ${uid}: ${fcmToken.substring(0, 10)}...`); 
            }
            if (Object.keys(updatePayload).length > 0) {
                await userRef.update(updatePayload);
            }
            
            res.json({ success: true, ...userData, uid, email, fcmToken });
        } catch (error) { res.status(400).json({ success: false, error: "فشل تسجيل الدخول" }); }
    });

    router.post('/check_device_ban', async (req, res) => {
        const { deviceId } = req.body;
        if (!deviceId) return res.json({ isBanned: false });
        try {
            const doc = await db.collection('blocked_devices').doc(deviceId).get();
            if (doc.exists) return res.json({ isBanned: true, reason: doc.data().reason });
            res.json({ isBanned: false });
        } catch (error) { res.status(500).send(error.message); }
    });

    router.post('/ban_device', async (req, res) => {
        const { deviceId, reason, bannedBy } = req.body;
        try {
            await db.collection('blocked_devices').doc(deviceId).set({
                reason: reason || 'Violating rules', bannedAt: admin.firestore.Timestamp.now(), bannedBy
            });
            res.json({ success: true });
        } catch (error) { res.status(500).send(error.message); }
    });

    router.post('/unban_device', async (req, res) => {
        const { deviceId } = req.body;
        try {
            await db.collection('blocked_devices').doc(deviceId).delete();
            res.json({ success: true });
        } catch (error) { res.status(500).send(error.message); }
    });

    // 👥 إدارة المستخدمين والصلاحيات
    router.get('/users', async (req, res) => {
        try {
            let q = db.collection('users');
            if (req.query.role) q = q.where('role', '==', req.query.role);
            if (req.query.affiliation) q = q.where('affiliation', '==', req.query.affiliation);
            const s = await q.get();
            res.json(utils.snapshotToArray(s));
        } catch (e) { res.status(500).send(e.message); }
    });

    router.get('/users/by-affiliation/:affiliation', async (req, res) => {
        try {
            const s = await db.collection('users').where('affiliation','==',req.params.affiliation).orderBy('displayName').get();
            res.json(utils.snapshotToArray(s));
        } catch(e) { res.status(500).send(e.message); }
    });

    router.get('/users/by-affiliation-and-role/:affiliation/:role', async (req, res) => {
        try {
            const s = await db.collection('users').where('affiliation','==',req.params.affiliation).where('role','==',req.params.role).orderBy('displayName').get();
            res.json(utils.snapshotToArray(s));
        } catch(e) { res.status(500).send(e.message); }
    });

    router.get('/users/:id', async (req, res) => {
        try {
            const d = await db.collection('users').doc(req.params.id).get();
            res.json(d.exists ? { id: d.id, ...d.data() } : { error: 'NF' });
        } catch (e) { res.status(500).send(e.message); }
    });

    router.delete('/users/:id', async (req, res) => { 
        try { await db.collection('users').doc(req.params.id).delete(); res.json({success:true}); } 
        catch(e){ res.status(500).send(e.message); } 
    });

    router.post('/users', async (req, res) => {
        try {
            const { uid, requester, ...updateData } = req.body;
            const requesterUid = requester?.uid || requester?.id;
            const targetUid = uid || req.body.id;

            if (!targetUid) return res.status(400).json({ success: false, error: "MISSING_UID" });

            if (requesterUid) {
                const userDoc = await db.collection('users').doc(requesterUid).get();
                if (userDoc.exists) {
                    const role = (userDoc.data().role || '').toLowerCase();
                    const isOwner = role === 'owner';
                    const isAdmin = role === 'admin';
                    const isSelf = requesterUid === targetUid;
                    if (!isOwner && !isAdmin && !isSelf) return res.status(403).json({ success: false, error: "UNAUTHORIZED_ACCESS" });
                }
            }

            await db.collection('users').doc(targetUid).set(updateData, { merge: true });
            res.json({ success: true, message: "User updated successfully" });
        } catch (e) { res.status(500).json({ success: false, error: e.message }); }
    });

    router.post('/users/toggle-progress-access', async (req, res) => {
        try {
            const uid = req.body.uid;
            const canView = !!req.body.canView;
            const ref = db.collection('users').doc(uid);
            const currentDoc = await ref.get();
            const currentPermissions = currentDoc.exists && currentDoc.data().permissions && typeof currentDoc.data().permissions === 'object'
                ? currentDoc.data().permissions
                : {};

            const nextPermissions = { ...currentPermissions, canViewProgress: canView };
            await ref.set({ permissions: nextPermissions, canViewProgress: canView }, { merge: true });
            res.json({ success: true });
        } catch (e) { res.status(500).send(e.message); }
    });

    router.post('/users/toggle-competitions-access', async (req, res) => {
        try {
            const uid = req.body.uid;
            const canView = !!req.body.canView;
            const ref = db.collection('users').doc(uid);
            const currentDoc = await ref.get();
            const currentPermissions = currentDoc.exists && currentDoc.data().permissions && typeof currentDoc.data().permissions === 'object'
                ? currentDoc.data().permissions
                : {};

            const nextPermissions = { ...currentPermissions, canViewCompetitions: canView };
            await ref.set({ permissions: nextPermissions, canViewCompetitions: canView }, { merge: true });
            res.json({ success: true });
        } catch (e) { res.status(500).send(e.message); }
    });

    router.post('/users/toggle-quizzes-permission', async (req, res) => {
        try {
            const uid = req.body.uid;
            const canView = !!req.body.canView;
            const ref = db.collection('users').doc(uid);
            const currentDoc = await ref.get();
            const currentPermissions = currentDoc.exists && currentDoc.data().permissions && typeof currentDoc.data().permissions === 'object'
                ? currentDoc.data().permissions
                : {};

            const nextPermissions = { ...currentPermissions, canViewQuizzes: canView };
            await ref.set({ permissions: nextPermissions, canViewQuizzes: canView }, { merge: true });
            res.json({ success: true });
        } catch (e) { res.status(500).send(e.message); }
    });

    router.put('/admin/permissions/bulk', async (req, res) => {
        try {
            const { targetType, targetValue, includeAdmins, permissions } = req.body;
            let query = db.collection('users');

            if (targetType === 'brigade' && targetValue) {
                query = query.where('affiliation', '==', targetValue);
            }
            if (!includeAdmins) {
                query = query.where('role', '==', 'trainee');
            }

            const snapshot = await query.get();

            if (snapshot.empty) {
                const sampleSnap = await db.collection('users').limit(3).get();
                let dbInfo = "";
                sampleSnap.forEach(doc => {
                    const data = doc.data();
                    dbInfo += `\n- الاسم: ${data.displayName || 'بدون'} | التبعية: ${data.affiliation || 'فارغ'} | الرتبة: ${data.role || 'فارغ'}`;
                });
                return res.status(400).send(`النتيجة 0! التبعية المستلمة: (${targetValue}).\nهذه عينة من قاعدتك الحقيقية: ${dbInfo}`);
            }

            const batch = db.batch();
            snapshot.docs.forEach(doc => {
                batch.set(doc.ref, permissions, { merge: true });
            });

            await batch.commit();
            res.json({ success: true, message: 'تم تحديث الصلاحيات بنجاح', updatedCount: snapshot.size });
        } catch (e) { res.status(500).send(e.message); }
    });

    // 🌳 الهيكل التنظيمي
    router.get('/org_nodes', async (req, res) => { 
        try { res.json(utils.snapshotToArray(await db.collection('org_nodes').get())); } 
        catch(e) { res.status(500).send(e.message); } 
    });
    router.post('/org_nodes', async (req, res) => { 
        try { await db.collection('org_nodes').add(req.body); res.json({success:true}); } 
        catch(e) { res.status(500).send(e.message); } 
    });
    router.put('/org_nodes/:id', async (req, res) => { 
        try { await db.collection('org_nodes').doc(req.params.id).update(req.body); res.json({success:true}); } 
        catch(e) { res.status(500).send(e.message); } 
    });
    router.delete('/org_nodes/:id', async (req, res) => { 
        try { await db.collection('org_nodes').doc(req.params.id).delete(); res.json({success:true}); } 
        catch(e) { res.status(500).send(e.message); } 
    });
};