// routes/ai_learning.js

module.exports = (router, { db, admin, GEMINI_API_KEY, axios }, utils) => {
    // 🤖 الذكاء الاصطناعي (Gemini AI)
    router.post('/analyze_notes', async (req, res) => {
        const { notes, requester } = req.body;
        if (!utils.isPrivilegedRole(requester?.role)) return res.status(403).json({ success: false, summary: 'عذراً، غير مصرح لك.' });
        if (!notes || !Array.isArray(notes) || notes.length === 0) return res.json({ summary: "لا توجد ملاحظات كافية للتحليل." });
        
        const notesText = notes.join('\n- ');
        const prompt = `بصفتك خبير تدريب، قم بتحليل الملاحظات التالية لمتدرب:\n- ${notesText}\nالمطلوب: اكتب ملخصاً قصيراً جداً ومفيداً (باللغة العربية) يوضح نقاط القوة والضعف والتوصية. اجعل الرد نصياً مباشراً.`;      

        try {
            const url = `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${GEMINI_API_KEY}`;
            const response = await axios.post(url, { contents: [{ parts: [{ text: prompt }] }] });
            res.json({ summary: response.data?.candidates?.[0]?.content?.parts?.[0]?.text || "تعذر استخراج النص." });
        } catch (error) { res.json({ summary: `فشل الاتصال بخدمة الذكاء الاصطناعي: ${error.message}` }); }
    });

    router.post('/analyze_bulk_notes', async (req, res) => {
        const { traineesNotes, requester } = req.body;
        if (!utils.isPrivilegedRole(requester?.role)) return res.status(403).json({ success: false, summaries: {}, error: 'FORBIDDEN' });
        if (!traineesNotes || Object.keys(traineesNotes).length === 0) return res.json({ summaries: {} });

        try {
            let prompt = "بصفتك خبير تدريب، قم بتحليل ملاحظات المتدربين التالية وأعطني ملخصاً لكل متدرب بنسق JSON حصراً. المفتاح هو معرف المتدرب والقيمة هي الملخص:\n";
            for (const [id, notes] of Object.entries(traineesNotes)) prompt += `المتدرب ${id}:\n- ${notes.join('\n- ')}\n`;

            const url = `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${GEMINI_API_KEY}`;
            const response = await axios.post(url, { contents: [{ parts: [{ text: prompt }] }] });
            const resultText = response.data?.candidates?.[0]?.content?.parts?.[0]?.text || "{}";
            const jsonMatch = resultText.match(/\{[\s\S]*\}/);
            res.json({ summaries: jsonMatch ? JSON.parse(jsonMatch[0]) : {} });
        } catch (error) { res.json({ summaries: {}, error: `فشل التحليل المجمع: ${error.message}` }); }
    });

    router.post('/ai_admin_query', async (req, res) => {
        const { question, mode, scope, requester, editId, trainingId } = req.body;
        if (!question || typeof question !== 'string') return res.status(400).json({ error: 'INVALID_QUESTION' });
        if (!requester?.uid) return res.status(401).json({ error: 'MISSING_REQUESTER' });

        try {
            const userDoc = await db.collection('users').doc(requester.uid).get();
            if (!userDoc.exists) return res.status(403).json({ error: 'FORBIDDEN' });
            const role = (userDoc.data().role || '').toLowerCase();
            if (!['admin', 'owner'].includes(role)) return res.status(403).json({ error: 'FORBIDDEN' });

            const data = {};
            const limit = 200;

            if (scope?.users) data.users = utils.snapshotToArray(await db.collection('users').limit(limit).get());
            if (scope?.trainings) {
                data.trainings = utils.sortTrainings(utils.snapshotToArray(await db.collection('trainings').orderBy('level').limit(limit).get()));
                if (mode.includes('training_steps')) {
                    for (let training of data.trainings) training.steps = utils.snapshotToArray(await db.collection('trainings').doc(training.id).collection('steps').orderBy('order').get());
                }
            }
            if (scope?.results) data.results = utils.snapshotToArray(await db.collection('results').orderBy('date', 'desc').limit(limit).get());
            if (scope?.dailyNotes) data.dailyNotes = utils.snapshotToArray(await db.collection('daily_notes').orderBy('date', 'desc').limit(limit).get());
            if (scope?.equipment) data.equipment = utils.snapshotToArray(await db.collection('equipment').limit(limit).get());
            if (scope?.competitions) data.competitions = utils.snapshotToArray(await db.collection('competitions').limit(limit).get());
            if (scope?.schedule) data.schedule = utils.snapshotToArray(await db.collection('schedule').orderBy('startTime', 'desc').limit(limit).get());

            const dataJson = JSON.stringify(data);
            const trimmedData = dataJson.length > 120000 ? dataJson.slice(0, 120000) : dataJson;

            let prompt = `أنت مساعد إداري وطيار درون محترف. المطلوب: ${question}\nنوع الطلب: ${mode}\nالبيانات المتاحة: ${trimmedData}`;

            if (mode === 'add_quiz') {
                prompt += `\n\n**تعليمات هندسة الاختبار النظري (إجباري الصرامة):**
            1. بناءً على 'البيانات المتاحة' (التدريبات الملحقة للمستوى المطلوب)، قم بصياغة اختبار نظري يقيس الفهم العميق.
            2. استنتج مستوى الاختبار، وعدد الأسئلة المطلوب، والوقت المخصص من سياق الطلب ونفذها بدقة.
            3. ⚠️ **مهم جداً - تنويع الأسئلة:** يجب أن يتضمن الاختبار الأنواع الثلاثة التالية بشكل مختلط:
            - خيارات متعددة ("type": "multiple_choice"): ⚠️ يجب أن يكون رقم الإجابة الصحيحة عشوائياً.
            - صح أو خطأ ("type": "true_false"): الخيارات تكون ["صح", "خطأ"].
            - سؤال مقالي كتابي ("type": "text"): الخيارات تكون مصفوفة فارغة [].
            4. ردك يجب أن يكون JSON فقط نظيف تماماً.
            5. الهيكل المطلوب: { "title": "اختبار...", "description": "...", "level": 1, "timeLimit": 15, "questions": [...] }`;
            }

            const url = `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${GEMINI_API_KEY}`;
            const response = await axios.post(url, { contents: [{ parts: [{ text: prompt }] }] });
            let answer = response.data?.candidates?.[0]?.content?.parts?.[0]?.text || 'تعذر استخراج النص.';

            if (mode === 'add_quiz') {
                try {
                    const jsonMatch = answer.match(/\{[\s\S]*\}/);
                    if (jsonMatch) {
                        const parsedQuiz = JSON.parse(jsonMatch[0]);
                        parsedQuiz.createdAt = admin.firestore.Timestamp.now();
                        parsedQuiz.type = 'theoretical';
                        parsedQuiz.level = parseInt(parsedQuiz.level) || 1;
                        parsedQuiz.timeLimit = parseInt(parsedQuiz.timeLimit) || 15;
                        if (Array.isArray(parsedQuiz.questions)) {
                            parsedQuiz.questions = parsedQuiz.questions.map(q => ({
                                ...q, correctOptionIndex: parseInt(q.correctOptionIndex) || 0, points: parseInt(q.points) || 10
                            }));
                        }
                        await db.collection('quizzes').add(parsedQuiz);
                        answer = `✅ **تم بناء واصدار الاختبار بنجاح!**\n📌 **العنوان:** ${parsedQuiz.title}\n⏱️ **الوقت المخصص:** ${parsedQuiz.timeLimit} دقيقة\n📝 **عدد الأسئلة المتنوعة:** ${parsedQuiz.questions?.length || 0} أسئلة.\nتم تنويع الأسئلة والاختبار جاهز الآن!`;
                    } else { answer = `❌ لم يتمكن الذكاء الاصطناعي من تكوين مصفوفة الأسئلة بنسق JSON.`; }
                } catch (e) { answer = `❌ فشل حفظ الاختبار في النظام: ${e.message}`; }
            } else if (mode.startsWith('add_') || mode.startsWith('edit_')) {
                try {
                    const jsonMatch = answer.match(/\{[\s\S]*\}/) || answer.match(/\[[\s\S]*\]/);
                    if (jsonMatch) answer += `\n(تم استخراج البيانات بنجاح)`;
                } catch (e) { console.error('Failed to parse AI JSON', e); }
            }

            return res.json({ answer });
        } catch (error) { 
            const detailMsg = error.response?.data?.error?.message || error.message || "خطأ داخلي مجهول";
            return res.status(500).json({ error: 'AI_ADMIN_QUERY_FAILED', details: detailMsg }); 
        }
    });  

    router.post('/admin/quizzes/ai-grade-text', async (req, res) => {
        const { questionText, traineeAnswer, maxPoints, requester } = req.body;
        if (!['admin', 'owner', 'trainer'].includes(String(requester?.role).toLowerCase())) {
            return res.status(403).json({ success: false, error: 'غير مصرح لك للوصول لهذه الميزة' });
        }
        if (!questionText || !traineeAnswer) return res.status(400).json({ success: false, error: 'البيانات غير كاملة' });

        const prompt = `أنت مقيم ومصحح خبير. السؤال: "${questionText}". الدرجة القصوى: ${maxPoints || 10}. الإجابة: "${traineeAnswer}".
ردك يجب أن يكون كائن JSON فقط بالصيغة: { "suggestedScore": 8, "aiJustification": "تبرير التقييم..." }`;

        try {
            const url = `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${GEMINI_API_KEY}`;
            const response = await axios.post(url, { contents: [{ parts: [{ text: prompt }] }] });
            const resultText = response.data?.candidates?.[0]?.content?.parts?.[0]?.text || "{}";
            const jsonMatch = resultText.match(/\{[\s\S]*\}/);
            if (jsonMatch) {
                const parsedGrade = JSON.parse(jsonMatch[0]);
                res.json({ success: true, suggestedScore: parseInt(parsedGrade.suggestedScore) || 0, aiJustification: parsedGrade.aiJustification || "مُقيّم بالذكاء الاصطناعي." });
            } else { res.status(500).json({ success: false, error: "فشل استخراج التقييم" }); }
        } catch (error) { res.status(500).json({ success: false, error: error.message }); }
    });

    // 🚁 نظام التدريبات (Trainings) والخطوات
    router.get('/trainings', async (req, res) => {
        try { res.json(utils.sortTrainings(utils.snapshotToArray(await db.collection('trainings').orderBy('level').get()))); } 
        catch (e) { res.status(500).send(e.message); }
    });
    router.post('/trainings', async (req, res) => { 
        try { req.body.createdAt = admin.firestore.Timestamp.now(); const r = await db.collection('trainings').add(req.body); res.json({success:true, id:r.id}); } 
        catch(e) { res.status(500).send(e.message); } 
    });
    router.post('/trainings/reorder', async (req, res) => { 
        try { 
            const trainings = Array.isArray(req.body?.trainings) ? req.body.trainings : []; 
            const batch = db.batch(); 
            for (const training of trainings) { const ref = db.collection('trainings').doc(training.id); batch.update(ref, { order: training.order }); } 
            await batch.commit(); res.json({success:true}); 
        } catch(e) { res.status(500).send(e.message); } 
    });
    router.put('/trainings/:id', async (req, res) => { 
        try { await db.collection('trainings').doc(req.params.id).update(req.body); res.json({success:true}); } 
        catch(e) { res.status(500).send(e.message); } 
    });
    router.delete('/trainings/:id', async (req, res) => { 
        try { await db.collection('trainings').doc(req.params.id).delete(); res.json({success:true}); } 
        catch(e) { res.status(500).send(e.message); } 
    });
    router.get('/trainings/:id/steps', async (req, res) => {
        try { res.json(utils.snapshotToArray(await db.collection('trainings').doc(req.params.id).collection('steps').orderBy('order').get())); } 
        catch (e) { res.status(500).send(e.message); }
    });
    router.post('/trainings/:id/steps', async (req, res) => { 
        try { await db.collection('trainings').doc(req.params.id).collection('steps').add(req.body); res.json({success:true}); } 
        catch(e) { res.status(500).send(e.message); } 
    });
    router.post('/trainings/:id/steps/reorder', async (req, res) => { 
        try { 
            const steps = Array.isArray(req.body?.steps) ? req.body.steps : []; 
            const batch = db.batch(); 
            for (const step of steps) { const ref = db.collection('trainings').doc(req.params.id).collection('steps').doc(step.id); batch.update(ref, { order: step.order }); } 
            await batch.commit(); res.json({success:true}); 
        } catch(e) { res.status(500).send(e.message); } 
    });
    router.put('/trainings/:id/steps/:stepId', async (req, res) => { 
        try { await db.collection('trainings').doc(req.params.id).collection('steps').doc(req.params.stepId).update(req.body); res.json({success:true}); } 
        catch(e) { res.status(500).send(e.message); } 
    });
    router.delete('/trainings/:id/steps/:stepId', async (req, res) => { 
        try { await db.collection('trainings').doc(req.params.id).collection('steps').doc(req.params.stepId).delete(); res.json({success:true}); } 
        catch(e) { res.status(500).send(e.message); } 
    });

    // 📚 نظام الاختبارات (Quizzes)
    router.get('/quizzes', async (req, res) => {
        try {
            let q = db.collection('quizzes');
            if (req.query.level) q = q.where('level', '==', utils.asInt(req.query.level));
            res.json(utils.snapshotToArray(await q.get()));
        } catch (e) { res.status(500).send(e.message); }
    });
    router.post('/quizzes', async (req, res) => {
        try { const doc = await db.collection('quizzes').add({ ...req.body, createdAt: admin.firestore.Timestamp.now() }); res.json({ success: true, id: doc.id }); } 
        catch (e) { res.status(500).send(e.message); }
    });
    router.put('/quizzes/:id', async (req, res) => {
        try {
            const { title, description, level, questions } = req.body;
            await db.collection('quizzes').doc(req.params.id).update({ title, description, level, questions, updatedAt: new Date().toISOString() });
            res.json({ success: true });
        } catch (e) { res.status(500).send(e.message); }
    });
    router.delete('/quizzes/:id', async (req, res) => {
        try { await db.collection('quizzes').doc(req.params.id).delete(); res.json({ success: true }); } 
        catch (e) { res.status(500).send(e.message); }
    });
    router.post('/quizzes/submit', async (req, res) => {
        try {
            const { quizId, traineeUid, answers } = req.body;
            const quizDoc = await db.collection('quizzes').doc(quizId).get();
            if (!quizDoc.exists) return res.status(404).send('الاختبار غير موجود');

            const quizData = quizDoc.data();
            let earnedScore = 0; let totalScore = 0; const feedback = [];

            quizData.questions.forEach((q, index) => {
                const userAnswer = answers[index];
                const points = q.points || 10;
                totalScore += points;
                if (userAnswer === q.correctOptionIndex) { earnedScore += points; feedback.push({ questionIndex: index, isCorrect: true }); } 
                else { feedback.push({ questionIndex: index, isCorrect: typeof userAnswer === 'string' ? null : false }); }
            });

            await db.collection('quiz_results').add({ quizId, traineeUid, earnedScore, totalScore, answers, feedback, date: new Date().toISOString() });
            await db.collection('users').doc(traineeUid).update({ totalPoints: admin.firestore.FieldValue.increment(earnedScore), quizzesCompleted: admin.firestore.FieldValue.increment(1) });

            res.json({ success: true, score: earnedScore, total: totalScore });
        } catch (e) { res.status(500).send(e.message); }
    });

    router.get('/quizzes/leaderboard', async (req, res) => {
        try {
            const snapshot = await db.collection('users').orderBy('totalPoints', 'desc').get();
            const leaderboard = [];
            snapshot.docs.forEach(doc => {
                const data = doc.data();
                if (data.role === 'trainee' && (data.totalPoints || 0) > 0) {
                    leaderboard.push({ traineeUid: doc.id, displayName: data.displayName || 'متدرب', photoUrl: data.photoUrl || '', totalPoints: data.totalPoints || 0, quizzesCompleted: data.quizzesCompleted || 0 });
                }
            });
            res.json(leaderboard.slice(0, 100));
        } catch (e) { res.status(500).send(e.message); }
    });
    router.post('/admin/leaderboard/reset', async (req, res) => {
        try {
            const snapshot = await db.collection('users').where('role', '==', 'trainee').get();
            if (snapshot.empty) return res.json({ success: true, message: 'لا يوجد متدربين' });
            
            // 🚀 تعديل آمن: تقسيم تصفير لوحة الصدارة إلى دفعات لحماية الذاكرة
            const docs = snapshot.docs;
            const MAX_BATCH_SIZE = 400;
            for (let i = 0; i < docs.length; i += MAX_BATCH_SIZE) {
                const batch = db.batch();
                docs.slice(i, i + MAX_BATCH_SIZE).forEach(doc => batch.update(doc.ref, { totalPoints: 0, quizzesCompleted: 0 }));
                await batch.commit();
            }
            res.json({ success: true, message: 'تم تصفير نقاط النخبة بنجاح' });
        } catch (e) { res.status(500).send(e.message); }
    });
    router.get('/quizzes/results/:traineeUid', async (req, res) => {
        try { res.json(utils.snapshotToArray(await db.collection('quiz_results').where('traineeUid', '==', req.params.traineeUid).orderBy('date', 'desc').get())); } 
        catch (e) { res.status(500).send(e.message); }
    });
    router.get('/admin/quizzes/all-results', async (req, res) => {
        try {
            const s = await db.collection('quiz_results').orderBy('date', 'desc').get();
            const results = utils.snapshotToArray(s);
            for (let result of results) {
                const userDoc = await db.collection('users').doc(result.traineeUid).get();
                const quizDoc = await db.collection('quizzes').doc(result.quizId).get();
                result.traineeName = userDoc.exists ? userDoc.data().displayName : 'متدرب غير معروف';
                if (quizDoc.exists) { result.quizTitle = quizDoc.data().title; result.quizData = quizDoc.data(); } 
                else { result.quizTitle = 'اختبار محذوف'; result.quizData = null; }
            }
            res.json(results);
        } catch (e) { res.status(500).send(e.message); }
    });
    router.put('/admin/quizzes/update-result/:id', async (req, res) => {
        try {
            const { earnedScore, feedback, manualScores } = req.body;
            let updateData = { earnedScore: parseInt(earnedScore), feedback: feedback, status: 'completed', updatedAt: admin.firestore.FieldValue.serverTimestamp() };
            if (manualScores) updateData.manualScores = manualScores;
            await db.collection('quiz_results').doc(req.params.id).update(updateData);
            res.json({ success: true, message: 'تم تحديث التقييم بنجاح' });
        } catch (e) { res.status(500).send(e.message); }
    });
    router.delete('/admin/quizzes/result/:id', async (req, res) => {
        try { await db.collection('quiz_results').doc(req.params.id).delete(); res.json({ success: true, message: 'تم حذف النتيجة بنجاح' }); } 
        catch (e) { res.status(500).send(e.message); }
    });
    router.delete('/admin/quizzes/all-results', async (req, res) => {
        try {
            const snapshot = await db.collection('quiz_results').get();
            if (snapshot.empty) return res.json({ success: true, message: 'السجل فارغ بالفعل' });
            
            // 🚀 تعديل آمن: تقسيم تصفير كامل سجل الاختبارات إلى دفعات لحماية الذاكرة
            const docs = snapshot.docs;
            const MAX_BATCH_SIZE = 400;
            for (let i = 0; i < docs.length; i += MAX_BATCH_SIZE) {
                const batch = db.batch();
                docs.slice(i, i + MAX_BATCH_SIZE).forEach(doc => batch.delete(doc.ref));
                await batch.commit();
            }
            res.json({ success: true, message: 'تم مسح كامل السجل بنجاح' });
        } catch (e) { res.status(500).send(e.message); }
    });

    // 🏆 المسابقات (Competitions)
    router.get('/competitions', async (req, res) => { 
        try { res.json(utils.snapshotToArray(await db.collection('competitions').get())); } 
        catch (e) { res.status(500).send(e.message); } 
    });
    router.post('/competitions', async (req, res) => { 
        try { await db.collection('competitions').add(req.body); res.json({success:true}); } 
        catch (e) { res.status(500).send(e.message); } 
    });
    router.put('/competitions/:id', async (req, res) => { 
        try { await db.collection('competitions').doc(req.params.id).update(req.body); res.json({success:true}); } 
        catch (e) { res.status(500).send(e.message); } 
    });
    router.delete('/competitions/:id', async (req, res) => { 
        try { await db.collection('competitions').doc(req.params.id).delete(); res.json({success:true}); } 
        catch (e) { res.status(500).send(e.message); } 
    });
    router.get('/competition_entries', async (req, res) => {
        try {
            let q = db.collection('competition_entries');
            if (req.query.competitionId) q = q.where('competitionId', '==', req.query.competitionId);
            if (req.query.traineeUid) q = q.where('traineeUid', '==', req.query.traineeUid);
            const entries = utils.snapshotToArray(await q.get()).sort((a, b) => Number(a.score || 0) - Number(b.score || 0));
            res.json(entries);
        } catch (e) { res.status(500).send(e.message); }
    });
    router.post('/competition_entries', async (req, res) => { 
        try { req.body.date = admin.firestore.Timestamp.now(); await db.collection('competition_entries').add(req.body); res.json({success:true}); } 
        catch(e) { res.status(500).send(e.message); } 
    });
};
