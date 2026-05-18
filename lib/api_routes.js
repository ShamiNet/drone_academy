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
            isBlocked: false, lastDeviceId: deviceId, canViewProgress: true, canViewCompetitions: true, canViewQuizzes: false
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
        
        let userData = userDoc.exists ? userDoc.data() : { uid, email, role: 'trainee' };
        if (userData.isBlocked) return res.status(403).json({ success: false, error: "USER_BANNED" });
        if (deviceId) await userRef.update({ lastDeviceId: deviceId });
        
        res.json({ success: true, ...userData, uid, email });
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


// ==========================================
// 🤖 الذكاء الاصطناعي (Gemini AI)
// ==========================================
router.post('/analyze_notes', async (req, res) => {
    const { notes, requester } = req.body;
    if (!isPrivilegedRole(requester?.role)) return res.status(403).json({ success: false, summary: 'عذراً، غير مصرح لك.' });
    if (!notes || !Array.isArray(notes) || notes.length === 0) return res.json({ summary: "لا توجد ملاحظات كافية للتحليل." });
    
    const notesText = notes.join('\n- ');
    const prompt = `بصفتك خبير تدريب، قم بتحليل الملاحظات التالية لمتدرب:\n- ${notesText}\nالمطلوب: اكتب ملخصاً  قصيراً جداً ومفيداً (باللغة العربية) يوضح نقاط القوة والضعف والتوصية. اجعل الرد نصياً مباشراً.`;      

    try {
        const url = `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${GEMINI_API_KEY}`;
        const response = await axios.post(url, { contents: [{ parts: [{ text: prompt }] }] });
        res.json({ summary: response.data?.candidates?.[0]?.content?.parts?.[0]?.text || "تعذر استخراج النص." });
    } catch (error) { res.json({ summary: `فشل الاتصال بخدمة الذكاء الاصطناعي: ${error.message}` }); }
});

router.post('/analyze_bulk_notes', async (req, res) => {
    const { traineesNotes, requester } = req.body;
    if (!isPrivilegedRole(requester?.role)) return res.status(403).json({ success: false, summaries: {}, error: 'FORBIDDEN' });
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

    if (scope?.users) data.users = snapshotToArray(await db.collection('users').limit(limit).get());
    if (scope?.trainings) {
      data.trainings = sortTrainings(snapshotToArray(await db.collection('trainings').orderBy('level').limit(limit).get()));
      if (mode.includes('training_steps')) {
        for (let training of data.trainings) training.steps = snapshotToArray(await db.collection('trainings').doc(training.id).collection('steps').orderBy('order').get());
      }
    }
    if (scope?.results) data.results = snapshotToArray(await db.collection('results').orderBy('date', 'desc').limit(limit).get());
    if (scope?.dailyNotes) data.dailyNotes = snapshotToArray(await db.collection('daily_notes').orderBy('date', 'desc').limit(limit).get());
    if (scope?.equipment) data.equipment = snapshotToArray(await db.collection('equipment').limit(limit).get());
    if (scope?.competitions) data.competitions = snapshotToArray(await db.collection('competitions').limit(limit).get());
    if (scope?.schedule) data.schedule = snapshotToArray(await db.collection('schedule').orderBy('startTime', 'desc').limit(limit).get());

    const dataJson = JSON.stringify(data);
    const trimmedData = dataJson.length > 120000 ? dataJson.slice(0, 120000) : dataJson;

    let prompt = `أنت مساعد إداري وطيار درون محترف. المطلوب: ${question}\nنوع الطلب: ${mode}\nالبيانات المتاحة: ${trimmedData}`;

    // 🚀 [جديد] التلقين الذكي لإنشاء الاختبارات النظرية
    // 🚀 تخصيص التلقين لإنشاء الاختبارات النظرية بناءً على التدريبات المتاحة
    // 🚀 تخصيص التلقين لإنشاء الاختبارات المتنوعة والمتقدمة
    if (mode === 'add_quiz') {
        prompt += `\n\n**تعليمات هندسة الاختبار النظري (إجباري الصرامة):**
    1. بناءً على 'البيانات المتاحة' (التدريبات الملحقة للمستوى المطلوب)، قم بصياغة اختبار نظري يقيس الفهم العميق.
    2. استنتج مستوى الاختبار، وعدد الأسئلة المطلوب، والوقت المخصص من سياق الطلب ونفذها بدقة.
    3. ⚠️ **مهم جداً - تنويع الأسئلة:** يجب أن يتضمن الاختبار الأنواع الثلاثة التالية بشكل مختلط:
    - خيارات متعددة ("type": "multiple_choice"): ⚠️ يجب أن يكون رقم الإجابة الصحيحة (correctOptionIndex) عشوائياً بين 0 و 3، يمنع منعاً باتاً وضع الإجابة الصحيحة في الخيار الأول دائماً.
    - صح أو خطأ ("type": "true_false"): الخيارات تكون ["صح", "خطأ"] والإجابة الصحيحة (0 أو 1).
    - سؤال مقالي كتابي ("type": "text"): الخيارات تكون مصفوفة فارغة []، و correctOptionIndex يكون -1.
    4. ردك يجب أن يكون JSON فقط نظيف تماماً بدون كود تنسيق Markdown.
    5. الهيكل المطلوب:
    {
    "title": "اختبار تقييم مستوى كذا",
    "description": "وصف الاختبار...",
    "level": 1,
    "timeLimit": 15, // الوقت بالدقائق كما طلب المستخدم
    "questions": [
        {
        "questionText": "نص السؤال الأول؟",
        "type": "multiple_choice",
        "options": ["خيار 1", "خيار 2", "خيار 3", "خيار 4"],
        "correctOptionIndex": 2, // تذكر: عشوائي!
        "points": 10
        },
        {
        "questionText": "نص السؤال الثاني؟",
        "type": "true_false",
        "options": ["صح", "خطأ"],
        "correctOptionIndex": 1,
        "points": 5
        },
        {
        "questionText": "اشرح الإجراء المتبع عند كذا؟",
        "type": "text",
        "options": [],
        "correctOptionIndex": -1,
        "points": 15
        }
    ]
    }`;
    }

    const url = `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${GEMINI_API_KEY}`;
    const response = await axios.post(url, { contents: [{ parts: [{ text: prompt }] }] });
    let answer = response.data?.candidates?.[0]?.content?.parts?.[0]?.text || 'تعذر استخراج النص.';

    // 🚀 [جديد] معالجة الرد وحفظه كاختبار فعلي في قاعدة البيانات
    // 🚀 استقبال الإجابة وتحويلها إلى مستند حقيقي داخل كولكشن quizzes
    // 🚀 استقبال الإجابة وتحويلها إلى مستند حقيقي داخل كولكشن quizzes
    if (mode === 'add_quiz') {
        try {
            const jsonMatch = answer.match(/\{[\s\S]*\}/);
            if (jsonMatch) {
                const parsedQuiz = JSON.parse(jsonMatch[0]);
                parsedQuiz.createdAt = admin.firestore.Timestamp.now();
                parsedQuiz.type = 'theoretical';
                
                // ضمان حفظ الأرقام كقيم صحيحة وإضافة الوقت
                parsedQuiz.level = parseInt(parsedQuiz.level) || 1;
                parsedQuiz.timeLimit = parseInt(parsedQuiz.timeLimit) || 15; // 👈 تم إضافة دعم الوقت
                
                if (Array.isArray(parsedQuiz.questions)) {
                    parsedQuiz.questions = parsedQuiz.questions.map(q => ({
                        ...q,
                        correctOptionIndex: parseInt(q.correctOptionIndex) || 0,
                        points: parseInt(q.points) || 10
                    }));
                }

                // الحفظ المباشر
                await db.collection('quizzes').add(parsedQuiz);
                
                answer = `✅ **تم بناء واصدار الاختبار بنجاح!**\n\n` + 
                         `📌 **العنوان:** ${parsedQuiz.title}\n` +
                         `⏱️ **الوقت المخصص:** ${parsedQuiz.timeLimit} دقيقة\n` +
                         `📝 **عدد الأسئلة المتنوعة:** ${parsedQuiz.questions?.length || 0} أسئلة.\n\n` +
                         `تم تنويع الأسئلة وخلط الإجابات الصحيحة بذكاء، الاختبار جاهز الآن في النظام!`;
            } else {
                answer = `❌ لم يتمكن الذكاء الاصطناعي من تكوين مصفوفة الأسئلة بنسق JSON.`;
            }
        } catch (e) {
            console.error('Failed to parse Quiz JSON', e);
            answer = `❌ فشل حفظ الاختبار في النظام: ${e.message}`;
        }
    }
    // تنفيذ الإضافات والتعديلات برمجياً للأنواع الأخرى
    else if (mode.startsWith('add_') || mode.startsWith('edit_')) {
        try {
            const jsonMatch = answer.match(/\{[\s\S]*\}/) || answer.match(/\[[\s\S]*\]/);
            if (jsonMatch) {
                const parsedData = JSON.parse(jsonMatch[0]);
                answer += `\n(تم استخراج البيانات بنجاح: ${JSON.stringify(parsedData)})`;
            }
        } catch (e) { console.error('Failed to parse AI JSON', e); }
    }

    return res.json({ answer });
  } catch (error) { 
    // جلب التفاصيل الدقيقة سواء كانت من Gemini أو من سيرفرك الداخلي
    console.error("🚨 تفاصيل الخطأ الداخلي:", error.response?.data || error.message || error);
    
    const detailMsg = error.response?.data?.error?.message || error.message || "خطأ داخلي مجهول";
    
    return res.status(500).json({ 
        error: 'AI_ADMIN_QUERY_FAILED', 
        details: detailMsg 
    }); 
  }
});  

// أضف هذا السطر هنا ليتأكد من تحميل الملف
console.log("🚀 تم قراءة ملف api_routes.js وتفعيل مسار الذكاء الاصطناعي!");
// 🚀 [جديد] مسار التقييم التلقائي الذكي للأسئلة المقالية والكتابية
router.post('/admin/quizzes/ai-grade-text', async (req, res) => {
    const { questionText, traineeAnswer, maxPoints, requester } = req.body;
    // أضف هذا السطر هنا ليتأكد من وصول الطلب من التطبيق
    console.log("📥 وصل طلب تقييم ذكي من التطبيق الآن!");
    // التحقق من الصلاحيات الإدارية
    if (!['admin', 'owner', 'trainer'].includes(String(requester?.role).toLowerCase())) {
        return res.status(403).json({ success: false, error: 'غير مصرح لك للوصول لهذه الميزة' });
    }

    if (!questionText || !traineeAnswer) {
        return res.status(400).json({ success: false, error: 'البيانات المرسلة غير كاملة' });
    }

    // بناء الـ Prompt لتعليم Gemini كيف يصبح مصححاً عسكرياً وتكتيكياً صارماً وعادلاً
    const prompt = `أنت مقيم ومصحح خبير ومحترف في أكاديمية طيران المسيرات (الدرون).
المطلوب منك تقييم إجابة المتدرب النصية على السؤال التالي بكل دقة وأمانة علمية وتكتيكية.

السؤال المطروح: "${questionText}"
الدرجة القصوى المستحقة لهذا السؤال: ${maxPoints || 10} درجات.
إجابة المتدرب الفعلية المكتوبة: "${traineeAnswer}"

تعليمات التقييم:
1. قم بتحليل الإجابة ميكانيكياً وتكتيكياً وعلمياً بناءً على معايير سلامة الطيران وقوانين الأكاديمية.
2. حدد نقاط القوة وما إذا كانت الإجابة ناقصة أو تحتمل مخاطر طيران.
3. يجب أن يكون ردك عبارة عن كائن JSON فقط ومباشر، بدون أي مقدمات أو علامات تنسيق مثل \`\`\`json.
4. استخدم الهيكل التالي حرفياً:
{
  "suggestedScore": 8, // الدرجة التي يستحقها المتدرب كرق م صحيح من أصل الدرجة القصوى
  "aiJustification": "اكتب تبريراً باللغة العربية بأسلوب مدرب محترف يوضح للمدير والمتدرب لماذا حصل على هذه الدرجة وما هي الثغرات في إجابته إن وجدت"
}`;

    try {
        const url = `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${GEMINI_API_KEY}`;
        const response = await axios.post(url, { contents: [{ parts: [{ text: prompt }] }] });
        const resultText = response.data?.candidates?.[0]?.content?.parts?.[0]?.text || "{}";
        
        // استخراج كائن الـ JSON من الرد
        const jsonMatch = resultText.match(/\{[\s\S]*\}/);
        if (jsonMatch) {
            const parsedGrade = JSON.parse(jsonMatch[0]);
            res.json({
                success: true,
                suggestedScore: parseInt(parsedGrade.suggestedScore) || 0,
                aiJustification: parsedGrade.aiJustification || "تم التقييم بواسطة الذكاء الاصطناعي."
            });
        } else {
            res.status(500).json({ success: false, error: "فشل استخراج قالب التقييم الذكي" });
        }
    } catch (error) {
        console.error("AI Grading Error:", error.message);
        res.status(500).json({ success: false, error: error.message });
    }
});

// ==========================================
// 📱 تحديثات التطبيق وإعداداته (Config)
// ==========================================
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

// ==========================================\
// 🛡️ نظام التحكم المتقدم بالصلاحيات (Advanced Permissions)
// ==========================================\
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

        // 🚨 هنا الطريقة المضمونة: إذا كانت النتيجة 0، سنرسل البيانات لشاشة الجوال
        if (snapshot.empty) {
            // جلب عينة من 3 مستخدمين من قاعدة البيانات لنرى كيف تم حفظهم
            const sampleSnap = await db.collection('users').limit(3).get();
            let dbInfo = "";
            sampleSnap.forEach(doc => {
                const data = doc.data();
                dbInfo += `\n- الاسم: ${data.displayName || 'بدون'} | التبعية: ${data.affiliation || 'فارغ'} | الرتبة: ${data.role || 'فارغ'}`;
            });

            // إرجاع كود 400 لكي يظهر كخطأ في التطبيق (Toast)
            return res.status(400).send(`النتيجة 0! التبعية المستلمة: (${targetValue}).\nهذه عينة من قاعدتك الحقيقية: ${dbInfo}`);
        }

        // إذا وجد مستخدمين، يكمل التحديث بشكل طبيعي
        const batch = db.batch();
        snapshot.docs.forEach(doc => {
            batch.set(doc.ref, permissions, { merge: true });
        });

        await batch.commit();

        res.json({ 
            success: true, 
            message: 'تم تحديث الصلاحيات بنجاح', 
            updatedCount: snapshot.size 
        });

    } catch (e) {
        console.error("Bulk Permissions Error:", e);
        res.status(500).send(e.message);
    }
});
 
// مسار تحديث درجة الاختبار والملاحظات من قبل المدير
router.put('/admin/quizzes/update-result/:id', async (req, res) => {
    try {
        const { earnedScore, feedback, manualScores } = req.body;
        
        let updateData = {
            earnedScore: parseInt(earnedScore), // الدرجة الكلية (الآلي + اليدوي)
            feedback: feedback,                 // ملاحظات المدير
            status: 'completed',
            updatedAt: admin.firestore.FieldValue.serverTimestamp()
        };

        // حفظ تفاصيل العلامات اليدوية إذا تم إرسالها
        if (manualScores) {
            updateData.manualScores = manualScores;
        }

        await db.collection('quiz_results').doc(req.params.id).update(updateData);
        res.json({ success: true, message: 'تم تحديث التقييم بنجاح' });
    } catch (e) {
        console.error("خطأ في السيرفر أثناء تحديث النتيجة:", e);
        res.status(500).send(e.message);
    }
});


// ==========================================
// 🗑️ مسارات الحذف لنتائج الاختبارات
// ==========================================

// 1. حذف نتيجة اختبار محددة
// ==========================================
// 🗑️ مسارات الحذف لنتائج الاختبارات (تم التصحيح)
// ==========================================

// 1. حذف نتيجة اختبار محددة
router.delete('/admin/quizzes/result/:id', async (req, res) => {
    try {
        // تم تصحيح اسم المجلد من results إلى quiz_results
        await db.collection('quiz_results').doc(req.params.id).delete();
        res.json({ success: true, message: 'تم حذف النتيجة بنجاح' });
    } catch (e) {
        res.status(500).send(e.message);
    }
});

// 2. حذف كامل سجل نتائج الاختبارات (مسح شامل)
router.delete('/admin/quizzes/all-results', async (req, res) => {
    try {
        // تم تصحيح اسم المجلد من results إلى quiz_results
        const snapshot = await db.collection('quiz_results').get();
        if (snapshot.empty) {
            return res.json({ success: true, message: 'السجل فارغ بالفعل' });
        }
        
        const batch = db.batch();
        snapshot.docs.forEach(doc => {
            batch.delete(doc.ref);
        });
        
        await batch.commit();
        res.json({ success: true, message: 'تم مسح كامل السجل بنجاح' });
    } catch (e) {
        res.status(500).send(e.message);
    }
});


// ==========================================
// 🚨 إدارة أخطاء النظام (System Errors)
// ==========================================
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
        res.json(snapshotToArray(snapshot));
    } catch (error) { res.status(500).json({ success: false, error: error.message }); }
});

router.delete('/system_errors/:id', async (req, res) => {
    try {
        await db.collection('system_errors').doc(req.params.id).delete();
        res.json({ success: true });
    } catch (error) { res.status(500).json({ success: false, error: error.message }); }
});


// حذف جميع أخطاء النظام دفعة واحدة
// حذف جميع أخطاء النظام دفعة واحدة (مع تتبع الأخطاء)
// حذف جميع أخطاء النظام دفعة واحدة (مع معالجة الحجم الكبير)
router.delete('/system_errors_all', async (req, res) => {
    console.log("=== 🗑️ [السيرفر] وصل طلب حذف جميع الأخطاء ===");
    try {
        const snapshot = await db.collection('system_errors').get();
        console.log(`- [السيرفر] عدد السجلات الإجمالي: ${snapshot.size}`);
        
        if (snapshot.empty) {
            console.log("- [السيرفر] ⚠️ الكولكشن فارغ، لا يوجد شيء لحذفه.");
            return res.json({ success: true, message: "لا توجد أخطاء لحذفها." });
        }

        // الحد الأقصى المسموح به في فايربيس للدفعة الواحدة هو 500، سنستخدم 400 للأمان
        const MAX_BATCH_SIZE = 400;
        const docs = snapshot.docs;
        
        // تقسيم السجلات وحذفها على دفعات
        for (let i = 0; i < docs.length; i += MAX_BATCH_SIZE) {
            const batch = db.batch();
            const chunk = docs.slice(i, i + MAX_BATCH_SIZE);
            
            chunk.forEach((doc) => {
                batch.delete(doc.ref);
            });
            
            await batch.commit();
            console.log(`- [السيرفر] ✅ تم حذف دفعة من ${chunk.length} سجلات.`);
        }

        console.log("- [السيرفر] 🎉 تم الانتهاء من تنظيف الكولكشن بالكامل!");
        res.json({ success: true, message: "تم حذف جميع السجلات بنجاح." });
    } catch (error) { 
        console.error("- [السيرفر] ❌ حدث خطأ داخلي أثناء محاولة الحذف:", error);
        res.status(500).json({ success: false, error: error.message }); 
    }
});

// ==========================================
// 👥 إدارة المستخدمين والصلاحيات
// ==========================================
router.get('/users', async (req, res) => {
  try {
    let q = db.collection('users');
    if (req.query.role) q = q.where('role', '==', req.query.role);
    if (req.query.affiliation) q = q.where('affiliation', '==', req.query.affiliation);
    const s = await q.get();
    res.json(snapshotToArray(s));
  } catch (e) { res.status(500).send(e.message); }
});

router.get('/users/by-affiliation/:affiliation', async (req, res) => {
  try {
    const s = await db.collection('users').where('affiliation','==',req.params.affiliation).orderBy('displayName').get();
    res.json(snapshotToArray(s));
  } catch(e) { res.status(500).send(e.message); }
});

router.get('/users/by-affiliation-and-role/:affiliation/:role', async (req, res) => {
  try {
    const s = await db.collection('users').where('affiliation','==',req.params.affiliation).where('role','==',req.params.role).orderBy('displayName').get();
    res.json(snapshotToArray(s));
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
    try { await db.collection('users').doc(req.body.uid).update({ canViewProgress: req.body.canView }); res.json({ success: true }); }
    catch (e) { res.status(500).send(e.message); }
});

router.post('/users/toggle-competitions-access', async (req, res) => {
    try { await db.collection('users').doc(req.body.uid).update({ canViewCompetitions: req.body.canView }); res.json({ success: true }); }
    catch (e) { res.status(500).send(e.message); }
});

router.post('/users/toggle-quizzes-permission', async (req, res) => {
    try { await db.collection('users').doc(req.body.uid).update({ canViewQuizzes: req.body.canView }); res.json({ success: true }); }
    catch (e) { res.status(500).send(e.message); }
});


// ==========================================
// 🚁 نظام التدريبات (Trainings) والخطوات
// ==========================================
router.get('/trainings', async (req, res) => {
    try {
        const s = await db.collection('trainings').orderBy('level').get();
        res.json(sortTrainings(snapshotToArray(s)));
    } catch (e) { res.status(500).send(e.message); }
});

router.post('/trainings', async (req, res) => { 
    try { 
        req.body.createdAt = admin.firestore.Timestamp.now(); 
        const r = await db.collection('trainings').add(req.body); res.json({success:true, id:r.id}); 
    } catch(e) { res.status(500).send(e.message); } 
});

router.post('/trainings/reorder', async (req, res) => { 
    try { 
        const trainings = Array.isArray(req.body?.trainings) ? req.body.trainings : []; 
        const batch = db.batch(); 
        for (const training of trainings) { 
            const ref = db.collection('trainings').doc(training.id); 
            batch.update(ref, { order: training.order }); 
        } 
        await batch.commit(); 
        res.json({success:true}); 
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

// الخطوات (Steps)
router.get('/trainings/:id/steps', async (req, res) => {
    try {
        const s = await db.collection('trainings').doc(req.params.id).collection('steps').orderBy('order').get();
        res.json(snapshotToArray(s));
    } catch (e) { res.status(500).send(e.message); }
});

router.post('/trainings/:id/steps', async (req, res) => { 
    try { await db.collection('trainings').doc(req.params.id).collection('steps').add(req.body); res.json({success:true}); } 
    catch(e) { res.status(500).send(e.message); } 
});

router.post('/trainings/:id/steps/reorder', async (req, res) => { 
    try { 
        const steps = Array.isArray(req.body?.steps) ? req.body.steps : []; 
        const batch = db.batch(); 
        for (const step of steps) { 
            const ref = db.collection('trainings').doc(req.params.id).collection('steps').doc(step.id); 
            batch.update(ref, { order: step.order }); 
        } 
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


// ==========================================
// 🛠️ سجلات المعدات والمخزون (بدون أخطاء + مع جلب الأسماء الحقيقية)
// ==========================================

router.get('/equipment', async (req, res) => { 
    try { const snapshot = await db.collection('equipment').get(); res.json(snapshotToArray(snapshot)); } 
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

// --- سجلات المعدات (Equipment Logs) ---
router.get('/equipment_log', async (req, res) => { 
    try { 
        let q = db.collection('equipment_log'); 
        if (req.query.equipmentId) q = q.where('equipmentId', '==', req.query.equipmentId); 
        const snapshot = await q.get(); 
        let logs = snapshotToArray(snapshot);
        
        for (let log of logs) {
            const uid = log.userId || log.uid || log.requesterUid; 
            if (uid) {
                const userDoc = await db.collection('users').doc(uid).get();
                if (userDoc.exists) log.userName = userDoc.data().displayName || userDoc.data().email || 'غير معروف';
                else log.userName = 'مستخدم محذوف';
            } else {
                log.userName = log.userName || 'غير معروف';
            }
        }

        logs.sort((a, b) => {
            const dateA = new Date(a.checkOutTime || 0);
            const dateB = new Date(b.checkOutTime || 0);
            return dateB - dateA;
        });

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

// --- سجلات المخزون (Inventory Logs) ---
router.get('/inventory', async (req, res) => { 
    try { const snapshot = await db.collection('inventory').get(); res.json(snapshotToArray(snapshot)); } 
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
        let logs = snapshotToArray(snapshot);
        
        for (let log of logs) {
            const uid = log.userId || log.uid || log.requesterUid; 
            if (uid) {
                const userDoc = await db.collection('users').doc(uid).get();
                if (userDoc.exists) log.userName = userDoc.data().displayName || userDoc.data().email || 'غير معروف';
                else log.userName = 'مستخدم محذوف';
            } else {
                log.userName = log.userName || 'غير معروف';
            }
        }

        logs.sort((a, b) => {
            const dateA = new Date(a.date || 0);
            const dateB = new Date(b.date || 0);
            return dateB - dateA;
        });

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


// ==========================================
// 📊 النتائج والملاحظات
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


// ==========================================
// 📚 نظام الاختبارات (Quizzes)
// ==========================================
router.get('/quizzes', async (req, res) => {
    try {
        let q = db.collection('quizzes');
        if (req.query.level) q = q.where('level', '==', asInt(req.query.level));
        res.json(snapshotToArray(await q.get()));
    } catch (e) { res.status(500).send(e.message); }
});

router.post('/quizzes', async (req, res) => {
    try {
        const quizData = { ...req.body, createdAt: admin.firestore.Timestamp.now() };
        const doc = await db.collection('quizzes').add(quizData);
        res.json({ success: true, id: doc.id });
    } catch (e) { res.status(500).send(e.message); }
});

router.put('/quizzes/:id', async (req, res) => {
    try {
        const { title, description, level, questions } = req.body;
        await db.collection('quizzes').doc(req.params.id).update({
            title, description, level, questions, updatedAt: new Date().toISOString()
        });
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
            if (userAnswer === q.correctOptionIndex) {
                earnedScore += points;
                feedback.push({ questionIndex: index, isCorrect: true });
            } else {
                feedback.push({ questionIndex: index, isCorrect: typeof userAnswer === 'string' ? null : false });
            }
        });

        const resultData = { quizId, traineeUid, earnedScore, totalScore, answers, feedback, date: new Date().toISOString() };
        await db.collection('quiz_results').add(resultData);
        await db.collection('users').doc(traineeUid).update({
            totalPoints: admin.firestore.FieldValue.increment(earnedScore),
            quizzesCompleted: admin.firestore.FieldValue.increment(1)
        });

        res.json({ success: true, score: earnedScore, total: totalScore });
    } catch (e) { res.status(500).send(e.message); }
});

// 1. مسار جلب لوحة الصدارة (تم تسريعه ليعتمد على المستخدمين مباشرة)
// 1. مسار جلب لوحة الصدارة (معدل لتجنب أخطاء الفهارس المركبة في فايربيس)
router.get('/quizzes/leaderboard', async (req, res) => {
    try {
        // نجلب المستخدمين المرتبين حسب النقاط تنازلياً فقط
        const snapshot = await db.collection('users')
            .orderBy('totalPoints', 'desc')
            .get();
        
        const leaderboard = [];
        
        snapshot.docs.forEach(doc => {
            const data = doc.data();
            // 🟢 الفلترة تتم هنا برمجياً: يجب أن يكون متدرباً ولديه نقاط أكثر من 0
            if (data.role === 'trainee' && (data.totalPoints || 0) > 0) {
                leaderboard.push({
                    traineeUid: doc.id,
                    displayName: data.displayName || 'متدرب',
                    photoUrl: data.photoUrl || '',
                    totalPoints: data.totalPoints || 0,
                    quizzesCompleted: data.quizzesCompleted || 0
                });
            }
        });
        
        // نقتطع أفضل 100 متسابق فقط لإرسالهم للتطبيق
        res.json(leaderboard.slice(0, 100));
    } catch (e) { 
        console.error("Leaderboard Error:", e);
        res.status(500).send(e.message); 
    }
});

// 2. مسار جديد لتصفير نقاط لوحة الصدارة لجميع المتدربين (بدون مسح الأرشيف)
router.post('/admin/leaderboard/reset', async (req, res) => {
    try {
        const snapshot = await db.collection('users').where('role', '==', 'trainee').get();
        if (snapshot.empty) return res.json({ success: true, message: 'لا يوجد متدربين' });

        const batch = db.batch();
        snapshot.docs.forEach(doc => {
            batch.update(doc.ref, {
                totalPoints: 0,
                quizzesCompleted: 0
            });
        });

        await batch.commit();
        res.json({ success: true, message: 'تم تصفير نقاط النخبة بنجاح' });
    } catch (e) { res.status(500).send(e.message); }
});

router.get('/quizzes/results/:traineeUid', async (req, res) => {
    try {
        const snapshot = await db.collection('quiz_results').where('traineeUid', '==', req.params.traineeUid).orderBy('date', 'desc').get();
        res.json(snapshotToArray(snapshot));
    } catch (e) { res.status(500).send(e.message); }
});

router.get('/admin/quizzes/all-results', async (req, res) => {
    try {
        const s = await db.collection('quiz_results').orderBy('date', 'desc').get();
        const results = snapshotToArray(s);
        for (let result of results) {
            const userDoc = await db.collection('users').doc(result.traineeUid).get();
            const quizDoc = await db.collection('quizzes').doc(result.quizId).get();
            result.traineeName = userDoc.exists ? userDoc.data().displayName : 'متدرب غير معروف';
            if (quizDoc.exists) {
                result.quizTitle = quizDoc.data().title;
                result.quizData = quizDoc.data();
            } else {
                result.quizTitle = 'اختبار محذوف';
                result.quizData = null;
            }
        }
        res.json(results);
    } catch (e) { res.status(500).send(e.message); }
});


// ==========================================
// 🏆 المسابقات (Competitions)
// ==========================================
router.get('/competitions', async (req, res) => { 
    try { res.json(snapshotToArray(await db.collection('competitions').get())); } 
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
    const entries = snapshotToArray(await q.get()).sort((a, b) => Number(a.score || 0) - Number(b.score || 0));
    res.json(entries);
  } catch (e) { res.status(500).send(e.message); }
});

router.post('/competition_entries', async (req, res) => { 
    try { req.body.date = admin.firestore.Timestamp.now(); await db.collection('competition_entries').add(req.body); res.json({success:true}); } 
    catch(e) { res.status(500).send(e.message); } 
});


// ==========================================
// 📅 الجدولة والمفضلة والتقدم الخارجي
// ==========================================
router.get('/schedule', async (req, res) => { 
    try { let q = db.collection('schedule'); if(req.query.traineeId) q = q.where('traineeId', '==', req.query.traineeId); res.json(snapshotToArray(await q.get())); } 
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
    try { let q = db.collection('user_favorites'); if(req.query.trainerId) q = q.where('trainerId', '==', req.query.trainerId); res.json(snapshotToArray(await q.get())); } 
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
    try { let q = db.collection('user_favorite_competitions'); if(req.query.trainerId) q = q.where('trainerId', '==', req.query.trainerId); res.json(snapshotToArray(await q.get())); } 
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
        res.json(snapshotToArray(await q.get())); 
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
        const b = db.batch(); s.docs.forEach(d => b.delete(d.ref)); await b.commit(); res.json({success:true}); 
    } catch(e) { res.status(500).send(e.message); } 
});

router.get('/org_nodes', async (req, res) => { 
    try { res.json(snapshotToArray(await db.collection('org_nodes').get())); } 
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

// مسار المالك الشامل (متاح للجميع مؤقتاً حسب طلبك لعدم حذف الأكواد)
router.get('/owner/system-summary', async (req, res) => {
    try {
        const usersCount = (await db.collection('users').get()).size;
        const errorsCount = (await db.collection('system_errors').get()).size;
        const activeQuizzes = (await db.collection('quizzes').get()).size;
        res.json({ usersCount, errorsCount, activeQuizzes, serverStatus: 'العمليات مستقرة' });
    } catch (e) { res.status(500).send(e.message); }
});

router.get('/ping', (req, res) => res.send('pong'));

module.exports = router;