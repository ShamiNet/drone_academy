// routes/tasks_progress.js

module.exports = (router, { db, admin }, utils) => {
    const TASK_TZ = 'Asia/Riyadh';

    const getDateKey = (date = new Date()) => new Intl.DateTimeFormat('en-CA', { timeZone: TASK_TZ, year: 'numeric', month: '2-digit', day: '2-digit' }).format(date);

    const getIsoWeekday = (date = new Date()) => {
        const map = { Mon: 1, Tue: 2, Wed: 3, Thu: 4, Fri: 5, Sat: 6, Sun: 7 };
        return map[new Intl.DateTimeFormat('en-US', { timeZone: TASK_TZ, weekday: 'short' }).format(date)] || 1;
    };

    const isOwnerOrAdminRole = (role = '') => ['owner', 'admin'].includes(String(role).toLowerCase());

    const resolveRequesterAny = async (req) => {
        const requesterUid = utils.getRequesterUid(req.body) || req.query.requesterUid || req.query.uid || null;
        if (!requesterUid) return { ok: false, status: 401, error: 'MISSING_REQUESTER' };
        const userDoc = await db.collection('users').doc(requesterUid).get();
        if (!userDoc.exists) return { ok: false, status: 403, error: 'FORBIDDEN' };
        const role = (userDoc.data()?.role || '').toLowerCase();
        return { ok: true, requesterUid, role };
    };

    const isUserTargetedByTask = (task, user, uid) => {
        if (task.assignMode === 'all') return true;
        if (task.assignMode === 'role') return String(user.role || '').toLowerCase() === String(task.assignRole || '').toLowerCase();
        if (task.assignMode === 'users') return Array.isArray(task.assignUserIds) && task.assignUserIds.includes(uid);
        return false;
    };

    const resolveOccurrenceKeyForToday = (task, now = new Date()) => {
        if (task.recurrence === 'weekly') {
            const days = Array.isArray(task.daysOfWeek) ? task.daysOfWeek : [];
            if (!days.includes(getIsoWeekday(now))) return null;
            return getDateKey(now);
        }
        return 'once';
    };

    const resolveDeadlineForOccurrence = (task, occurrenceKey) => {
        const timeStr = task.dailyDeadlineTime || '23:59';
        const parts = String(timeStr).split(':').map((v) => parseInt(v, 10) || 0);
        const hh = parts[0] || 0;
        const mm = parts[1] || 0;

        if (task.recurrence === 'weekly' && occurrenceKey && occurrenceKey !== 'once') {
            const [y, m, d] = occurrenceKey.split('-').map(Number);
            return new Date(Date.UTC(y, m - 1, d, hh, mm));
        }
        if (task.endDate) return task.endDate.toDate ? task.endDate.toDate() : new Date(task.endDate);
        return null;
    };

    const computePercent = (task, progressData) => {
        if (task.type === 'counter') {
            const target = Number(task.targetValue) || 1;
            return Math.max(0, Math.min(100, Math.round(((progressData.currentValue || 0) / target) * 100)));
        }
        if (task.type === 'checklist') {
            const total = Array.isArray(task.checklistItems) ? task.checklistItems.length : 0;
            if (total === 0) return 0;
            const checked = Array.isArray(progressData.checkedItemIds) ? progressData.checkedItemIds.length : 0;
            return Math.max(0, Math.min(100, Math.round((checked / total) * 100)));
        }
        return progressData.isDone ? 100 : 0;
    };

    const computeStatus = (progressLike, deadlineAt) => {
        if ((progressLike.percent || 0) >= 100 || progressLike.isDone) return 'completed';
        if (deadlineAt && new Date() > deadlineAt) return 'overdue';
        if ((progressLike.percent || 0) > 0) return 'in_progress';
        return 'pending';
    };

    const buildProgressId = (taskId, uid, occurrenceKey) => `${taskId}_${uid}_${occurrenceKey}`;

    const getOrCreateProgressDoc = async (task, taskId, uid, userData) => {
        const occurrenceKey = resolveOccurrenceKeyForToday(task, new Date());
        if (!occurrenceKey) return null;

        const progressId = buildProgressId(taskId, uid, occurrenceKey);
        const ref = db.collection('task_progress').doc(progressId);
        const doc = await ref.get();
        if (doc.exists) return { id: doc.id, ...doc.data() };

        const deadlineAt = resolveDeadlineForOccurrence(task, occurrenceKey);
        const initialData = {
            taskId, taskTitle: task.title || '', userId: uid, userName: userData?.displayName || userData?.email || 'مستخدم', userRole: userData?.role || '',
            occurrenceKey, type: task.type || 'counter', targetValue: task.targetValue || 0, unit: task.unit || '', currentValue: 0, checkedItemIds: [], isDone: false,
            percent: 0, status: 'pending', deadlineAt: deadlineAt ? admin.firestore.Timestamp.fromDate(deadlineAt) : null, lastUpdateAt: admin.firestore.Timestamp.now(),
            completedAt: null, createdAt: admin.firestore.Timestamp.now(),
        };
        await ref.set(initialData);
        return { id: ref.id, ...initialData };
    };

    // 📊 النتائج والملاحظات
    router.get('/results', async (req, res) => { 
        try { 
            let q = db.collection('results').orderBy('date', 'desc'); 
            if (req.query.traineeUid) q = q.where('traineeUid', '==', req.query.traineeUid); 
            res.json(utils.snapshotToArray(await q.get())); 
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
            res.json(utils.snapshotToArray(await q.get())); 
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
    router.put('/daily_notes/:id', async (req, res) => { 
        try { 
            if(req.body.date) req.body.date = admin.firestore.Timestamp.fromDate(new Date(req.body.date)); 
            await db.collection('daily_notes').doc(req.params.id).update(req.body); res.json({success:true}); 
        } catch(e) { res.status(500).send(e.message); } 
    });
    router.delete('/daily_notes/:id', async (req, res) => { 
        try { await db.collection('daily_notes').doc(req.params.id).delete(); res.json({success:true}); } 
        catch(e) { res.status(500).send(e.message); } 
    });

    // 📅 الجدولة والمفضلة والتقدم الخارجي
    router.get('/schedule', async (req, res) => { 
        try { let q = db.collection('schedule'); if(req.query.traineeId) q = q.where('traineeId', '==', req.query.traineeId); res.json(utils.snapshotToArray(await q.get())); } 
        catch(e) { res.status(500).send(e.message); } 
    });
    router.post('/schedule', async (req, res) => { 
        try { 
            if(req.body.startTime) req.body.startTime = admin.firestore.Timestamp.fromDate(new Date(req.body.startTime)); 
            if(req.body.endTime) req.body.endTime = admin.firestore.Timestamp.fromDate(new Date(req.body.endTime)); 
            await db.collection('schedule').add(req.body); res.json({success:true}); 
        } catch(e) { res.status(500).send(e.message); } 
    });
    router.get('/user_favorites', async (req, res) => { 
        try { let q = db.collection('user_favorites'); if(req.query.trainerId) q = q.where('trainerId', '==', req.query.trainerId); res.json(utils.snapshotToArray(await q.get())); } 
        catch(e) { res.status(500).send(e.message); } 
    });
    router.post('/user_favorites', async (req, res) => { 
        try { await db.collection('user_favorites').add(req.body); res.json({success:true}); } 
        catch(e) { res.status(500).send(e.message); } 
    });
    router.delete('/user_favorites/:id', async (req, res) => { 
        try { await db.collection('user_favorites').doc(req.params.id).delete(); res.json({success:true}); } 
        catch(e) { res.status(500).send(e.message); } 
    });
    router.get('/user_favorite_competitions', async (req, res) => { 
        try { let q = db.collection('user_favorite_competitions'); if(req.query.trainerId) q = q.where('trainerId', '==', req.query.trainerId); res.json(utils.snapshotToArray(await q.get())); } 
        catch(e) { res.status(500).send(e.message); } 
    });
    router.post('/user_favorite_competitions', async (req, res) => { 
        try { await db.collection('user_favorite_competitions').add(req.body); res.json({success:true}); } 
        catch(e) { res.status(500).send(e.message); } 
    });
    router.delete('/user_favorite_competitions/:id', async (req, res) => { 
        try { await db.collection('user_favorite_competitions').doc(req.params.id).delete(); res.json({success:true}); } 
        catch(e) { res.status(500).send(e.message); } 
    });
    router.get('/step_progress', async (req, res) => { 
        try { 
            let q = db.collection('step_progress'); 
            if (req.query.userId) q = q.where('userId', '==', req.query.userId); 
            if (req.query.trainingId) q = q.where('trainingId', '==', req.query.trainingId); 
            res.json(utils.snapshotToArray(await q.get())); 
        } catch (e) { res.status(500).send(e.message); } 
    });
    router.post('/step_progress', async (req, res) => { 
        try { await db.collection('step_progress').add(req.body); res.json({success:true}); } 
        catch(e) { res.status(500).send(e.message); } 
    });
    router.delete('/step_progress', async (req, res) => { 
        try { 
            const {userId,trainingId,stepId} = req.body; 
            const s = await db.collection('step_progress').where('userId', '==', userId).where('trainingId', '==', trainingId).where('stepId', '==', stepId).get(); 
            
            // 🚀 التعديل الآمن: تقسيم حذف تقدم الخطوات المكرر لمنع اختناق السيرفر
            const docs = s.docs;
            const MAX_BATCH_SIZE = 400;
            for (let i = 0; i < docs.length; i += MAX_BATCH_SIZE) {
                const b = db.batch();
                docs.slice(i, i + MAX_BATCH_SIZE).forEach(d => b.delete(d.ref));
                await b.commit();
            }
            res.json({success:true}); 
        } catch(e) { res.status(500).send(e.message); } 
    });

    // ✅ نظام الواجبات اليومية (Daily Tasks)
    router.get('/tasks', async (req, res) => {
        try { res.json(utils.snapshotToArray(await db.collection('tasks').orderBy('createdAt', 'desc').get())); } 
        catch (e) { res.status(500).send(e.message); }
    });
    router.post('/tasks', async (req, res) => {
        try {
            const auth = await resolveRequesterAny(req);
            if (!auth.ok || !isOwnerOrAdminRole(auth.role)) return res.status(403).json({ success: false, error: 'FORBIDDEN' });

            const body = { ...req.body };
            delete body.requester;

            const taskData = {
                title: body.title || '', description: body.description || '', type: body.type || 'counter', targetValue: utils.asInt(body.targetValue, 0), unit: body.unit || '',
                checklistItems: Array.isArray(body.checklistItems) ? body.checklistItems : [], assignMode: body.assignMode || 'all', assignRole: body.assignRole || '',
                assignUserIds: Array.isArray(body.assignUserIds) ? body.assignUserIds : [], recurrence: body.recurrence || 'once', daysOfWeek: Array.isArray(body.daysOfWeek) ? body.daysOfWeek : [],
                startDate: body.startDate ? admin.firestore.Timestamp.fromDate(new Date(body.startDate)) : admin.firestore.Timestamp.now(),
                endDate: body.endDate ? admin.firestore.Timestamp.fromDate(new Date(body.endDate)) : null,
                dailyDeadlineTime: body.dailyDeadlineTime || '23:59', priority: body.priority || 'medium', reminderEnabled: body.reminderEnabled !== false,
                photoRequirement: body.photoRequirement || 'optional', isActive: true, createdBy: auth.requesterUid, createdByName: body.createdByName || '',
                createdAt: admin.firestore.Timestamp.now(), updatedAt: admin.firestore.Timestamp.now(),
            };
            const doc = await db.collection('tasks').add(taskData);
            res.json({ success: true, id: doc.id });
        } catch (e) { res.status(500).json({ success: false, error: e.message }); }
    });
    router.put('/tasks/:id', async (req, res) => {
        try {
            const auth = await resolveRequesterAny(req);
            if (!auth.ok || !isOwnerOrAdminRole(auth.role)) return res.status(403).json({ success: false, error: 'FORBIDDEN' });

            const updateData = { ...req.body };
            delete updateData.requester;
            delete updateData.id;
            if (updateData.startDate) updateData.startDate = admin.firestore.Timestamp.fromDate(new Date(updateData.startDate));
            if (updateData.endDate) updateData.endDate = admin.firestore.Timestamp.fromDate(new Date(updateData.endDate));
            updateData.updatedAt = admin.firestore.Timestamp.now();

            await db.collection('tasks').doc(req.params.id).update(updateData);
            res.json({ success: true });
        } catch (e) { res.status(500).json({ success: false, error: e.message }); }
    });
    router.delete('/tasks/:id', async (req, res) => {
        try {
            const auth = await resolveRequesterAny(req);
            if (!auth.ok || !isOwnerOrAdminRole(auth.role)) return res.status(403).json({ success: false, error: 'FORBIDDEN' });

            const taskId = req.params.id;
            const progressSnap = await db.collection('task_progress').where('taskId', '==', taskId).get();
            const MAX_BATCH_SIZE = 400;
            const docs = progressSnap.docs;
            for (let i = 0; i < docs.length; i += MAX_BATCH_SIZE) {
                const batch = db.batch();
                docs.slice(i, i + MAX_BATCH_SIZE).forEach((d) => batch.delete(d.ref));
                await batch.commit();
            }

            await db.collection('tasks').doc(taskId).delete();
            res.json({ success: true });
        } catch (e) { res.status(500).json({ success: false, error: e.message }); }
    });

    router.get('/tasks/overview', async (req, res) => {
        try {
            const tasks = utils.snapshotToArray(await db.collection('tasks').get());
            const progressList = utils.snapshotToArray(await db.collection('task_progress').get());

            res.json({
                totalTasks: tasks.length, activeTasksCount: tasks.filter((t) => t.isActive).length, totalAssignments: progressList.length,
                overdueCount: progressList.filter((p) => p.status === 'overdue').length, completedCount: progressList.filter((p) => p.status === 'completed').length,
                inProgressCount: progressList.filter((p) => p.status === 'in_progress').length, pendingCount: progressList.filter((p) => p.status === 'pending').length,
            });
        } catch (e) { res.status(500).send(e.message); }
    });

    router.get('/tasks/my-tasks/:uid', async (req, res) => {
        try {
            const uid = req.params.uid;
            const userDoc = await db.collection('users').doc(uid).get();
            if (!userDoc.exists) return res.status(404).json({ error: 'USER_NOT_FOUND' });
            const userData = userDoc.data();

            const tasksSnap = await db.collection('tasks').where('isActive', '==', true).get();
            const now = new Date();
            const results = [];

            for (const taskDoc of tasksSnap.docs) {
                const task = { id: taskDoc.id, ...taskDoc.data() };
                if (!isUserTargetedByTask(task, userData, uid)) continue;

                const taskStartDate = task.startDate?.toDate ? task.startDate.toDate() : null;
                if (taskStartDate && taskStartDate > now) continue;

                const occurrenceKey = resolveOccurrenceKeyForToday(task, now);
                if (!occurrenceKey) continue; 

                const progress = await getOrCreateProgressDoc(task, task.id, uid, userData);
                if (!progress) continue;

                const deadlineAt = progress.deadlineAt?.toDate ? progress.deadlineAt.toDate() : null;
                const newStatus = computeStatus(progress, deadlineAt);
                if (newStatus !== progress.status) {
                    await db.collection('task_progress').doc(progress.id).update({ status: newStatus });
                    progress.status = newStatus;
                }

                results.push({ ...utils.serializeTimestamps(task), progress: utils.serializeTimestamps(progress) });
            }
            res.json(results);
        } catch (e) { res.status(500).json({ error: e.message }); }
    });

    // ... باقي المسارات الفرعية أدناه تترك بدون تغيير لمنع العبث ...
    router.get('/tasks/:id/progress', async (req, res) => {
        try {
            const snapshot = await db.collection('task_progress').where('taskId', '==', req.params.id).get();
            const list = utils.snapshotToArray(snapshot).sort((a, b) => new Date(b.lastUpdateAt || 0) - new Date(a.lastUpdateAt || 0));
            res.json(list);
        } catch (e) { res.status(500).send(e.message); }
    });

    router.get('/task_progress/user/:uid', async (req, res) => {
        try { res.json(utils.snapshotToArray(await db.collection('task_progress').where('userId', '==', req.params.uid).get())); } 
        catch (e) { res.status(500).send(e.message); }
    });

    router.get('/task_progress/:id/updates', async (req, res) => {
        try { res.json(utils.snapshotToArray(await db.collection('task_progress').doc(req.params.id).collection('updates').orderBy('createdAt', 'desc').get())); } 
        catch (e) { res.status(500).send(e.message); }
    });

    router.post('/task_progress/:id/update', async (req, res) => {
        try {
            const progressId = req.params.id;
            const { note, photoUrl, delta, absoluteValue, checkedItemIds, isDone } = req.body;

            const progressRef = db.collection('task_progress').doc(progressId);
            const progressDoc = await progressRef.get();
            if (!progressDoc.exists) return res.status(404).json({ success: false, error: 'PROGRESS_NOT_FOUND' });
            const progress = progressDoc.data();

            const taskDoc = await db.collection('tasks').doc(progress.taskId).get();
            const task = taskDoc.exists ? taskDoc.data() : { type: progress.type, targetValue: progress.targetValue, checklistItems: [] };

            if (task.photoRequirement === 'required' && !photoUrl) return res.status(400).json({ success: false, error: 'PHOTO_REQUIRED' });

            const updatePayload = {};
            let newCurrentValue = progress.currentValue || 0;
            let newCheckedItemIds = Array.isArray(progress.checkedItemIds) ? [...progress.checkedItemIds] : [];
            let newIsDone = !!progress.isDone;
            let deltaValue = 0;

            if (task.type === 'counter') {
                if (typeof absoluteValue === 'number') { deltaValue = absoluteValue - newCurrentValue; newCurrentValue = absoluteValue; } 
                else { deltaValue = Number(delta) || 0; newCurrentValue = newCurrentValue + deltaValue; }
                newCurrentValue = Math.max(0, newCurrentValue);
                updatePayload.currentValue = newCurrentValue;
            } else if (task.type === 'checklist') {
                newCheckedItemIds = Array.isArray(checkedItemIds) ? checkedItemIds : newCheckedItemIds;
                updatePayload.checkedItemIds = newCheckedItemIds;
            } else {
                newIsDone = isDone !== undefined ? !!isDone : true;
                updatePayload.isDone = newIsDone;
            }

            const percent = computePercent(task, { currentValue: newCurrentValue, checkedItemIds: newCheckedItemIds, isDone: newIsDone });
            const deadlineAt = progress.deadlineAt?.toDate ? progress.deadlineAt.toDate() : null;
            const status = computeStatus({ percent, isDone: newIsDone }, deadlineAt);

            updatePayload.percent = percent; updatePayload.status = status; updatePayload.lastUpdateAt = admin.firestore.Timestamp.now();
            if (status === 'completed' && !progress.completedAt) updatePayload.completedAt = admin.firestore.Timestamp.now();

            await progressRef.update(updatePayload);

            await progressRef.collection('updates').add({
                value: task.type === 'counter' ? newCurrentValue : (task.type === 'checklist' ? newCheckedItemIds.length : (newIsDone ? 1 : 0)),
                delta: task.type === 'counter' ? deltaValue : null, note: note || '', photoUrl: photoUrl || '', percent,
                createdAt: admin.firestore.Timestamp.now(), createdByUid: utils.getRequesterUid(req.body) || progress.userId,
            });

            res.json({ success: true, percent, status, currentValue: newCurrentValue, checkedItemIds: newCheckedItemIds, isDone: newIsDone });
        } catch (e) { res.status(500).json({ success: false, error: e.message }); }
    });
};
