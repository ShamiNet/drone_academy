const {test,before,after,beforeEach} = require('node:test');
const fs=require('node:fs');
const {initializeTestEnvironment,assertSucceeds:ok,assertFails:no}=require('@firebase/rules-unit-testing');
const {doc,setDoc,getDoc,updateDoc,deleteDoc,collection,getDocs,query,where,writeBatch,setLogLevel,deleteField,serverTimestamp}=require('firebase/firestore');
setLogLevel('silent');
let env;
const allPerms={canViewTrainings:true,canViewTasks:true,canViewProgress:true,canViewQuizzes:true,canViewCompetitions:true,canViewTerminology:true,canViewSchedule:true,canCheckoutEquipment:true,canViewInventory:true,canConsumeInventory:true};
before(async()=>{env=await initializeTestEnvironment({projectId:'demo-drone-security',firestore:{host:'127.0.0.1',port:8085,rules:fs.readFileSync('../firestore.rules','utf8').replace(/^\uFEFF/,'')}});});
after(async()=>{await env?.cleanup();});
beforeEach(async()=>{
 await env.clearFirestore();
 await env.withSecurityRulesDisabled(async ctx=>{
  const db=ctx.firestore();
  for(const [id,data] of Object.entries({owner:{role:'owner',email:'kloklop8@gmail.com'},otherOwner:{role:'owner'},admin:{role:'admin'},adminOther:{role:'admin'},trainer:{role:'trainer'},student:{role:'trainee',permissions:allPerms},other:{role:'trainee',permissions:allPerms},blocked:{role:'admin',isBlocked:true},fakeOwner:{role:'trainee',email:'kloklop8@gmail.com'}}))await setDoc(doc(db,'academy_users',id),data);
  await setDoc(doc(db,'tasks','assigned'),{isActive:true,assignMode:'users',assignUserIds:['student'],type:'counter',targetValue:10});
  await setDoc(doc(db,'tasks','otherTask'),{isActive:true,assignMode:'users',assignUserIds:['other']});
  await setDoc(doc(db,'task_progress','own'),{userId:'student',taskId:'assigned',currentValue:1,percent:10,occurrenceKey:'once'});
  await setDoc(doc(db,'task_progress','other'),{userId:'other',taskId:'otherTask',currentValue:1,percent:10});
  await setDoc(doc(db,'results','own'),{traineeUid:'student',score:10});
  await setDoc(doc(db,'results','other'),{traineeUid:'other',score:10});
  await setDoc(doc(db,'equipment','e'),{status:'available',name:'QA'});
  await setDoc(doc(db,'user_notifications','n'),{uid:'student',isRead:false});
  await setDoc(doc(db,'app_status','config'),{isEnabled:true});
 });
});
function db(uid){return uid?env.authenticatedContext(uid,{email:uid==='owner'?'kloklop8@gmail.com':uid+'@example.com'}).firestore():env.unauthenticatedContext().firestore();}
test('anonymous cannot read user profiles or write any privileged paths',async()=>{
 for(const path of ['academy_users/admin','academy_private/any','tasks/new','quizzes/new']){
  await no(setDoc(doc(db(),path),{role:'owner'}));await no(getDoc(doc(db(),path)));
 }
 await ok(getDoc(doc(db(),'app_status/config')));
});
test('fixed owner retains absolute access without a profile or with blocked profile',async()=>{
 const root=env.authenticatedContext('recovery',{email:'kloklop8@gmail.com'}).firestore();
 for(const path of ['academy_users/admin','config/any','unknown/doc','system_errors/qa','admin_user_creations/qa'])await ok(setDoc(doc(root,path),{any:'value'}));
 await env.withSecurityRulesDisabled(ctx=>setDoc(doc(ctx.firestore(),'academy_users/recovery'),{isBlocked:true}));
 await ok(setDoc(doc(root,'app_config/private'),{anything:true}));
});
test('profile email cannot impersonate owner and blocked users lose operations',async()=>{
 await no(setDoc(doc(db('fakeOwner'),'app_config/private'),{x:1}));
 await no(setDoc(doc(db('blocked'),'tasks/qa'),{title:'x'}));
 await no(getDoc(doc(db('blocked'),'academy_users/student')));
});
test('self registration only grants a trainee role and exact safe permissions',async()=>{
 const target=db('newcomer');
 const data={uid:'newcomer',email:'newcomer@example.com',displayName:'New',role:'trainee',permissions:{canViewTrainings:true,canViewProgress:true,canViewCompetitions:true,canViewQuizzes:false}};
 for(const role of ['trainer','admin','owner'])await no(setDoc(doc(target,'academy_users/newcomer'),{...data,role}));
 await no(setDoc(doc(target,'academy_users/newcomer'),{...data,permissions:{...data.permissions,canSendBroadcast:true}}));
 await no(setDoc(doc(target,'academy_users/newcomer'),{...data,hasAdvancedAccess:true}));
 await ok(setDoc(doc(target,'academy_users/newcomer'),data));
});
for(const actor of ['student','trainer','admin'])test(actor+' cannot promote self, change permissions or fake the owner email',async()=>{
 for(const updates of [{role:'owner'},{role:'admin'},{permissions:{canSendBroadcast:true}},{canViewQuizzes:true},{hasAdvancedAccess:true},{email:'kloklop8@gmail.com'}]) { if(actor==='admin' && updates.role==='admin') continue; await no(updateDoc(doc(db(actor),'academy_users',actor),updates)); }
 await ok(updateDoc(doc(db(actor),'academy_users',actor),{displayName:'Updated name',fcmToken:'qa-token'}));
});
test('admin manages ordinary account details but cannot grant authority or alter protected accounts',async()=>{
 const a=db('admin');
 await ok(updateDoc(doc(a,'academy_users/student'),{role:'trainer',level:2}));
 for(const update of [{role:'admin'},{role:'owner'},{permissions:{canViewTasks:true}},{canViewTasks:true},{isBlocked:true}])await no(updateDoc(doc(a,'academy_users/student'),update));
 for(const id of ['owner','otherOwner','adminOther','fakeOwner']){
  await no(updateDoc(doc(a,'academy_users',id),{displayName:'tampered'}));await no(deleteDoc(doc(a,'academy_users',id)));
 }
 await no(setDoc(doc(a,'academy_users/newAdmin'),{role:'admin'}));
});
test('only owner changes roles, permissions, global configuration and broadcasts',async()=>{
 for(const path of ['app_config/general_config','app_status/config','blocked_devices/device','notifications/broadcast','org_nodes/node','terminology_sessions/session','system_errors/qa'])await no(setDoc(doc(db('admin'),path),{role:'owner'}));
 await ok(updateDoc(doc(db('owner'),'academy_users/admin'),{role:'owner',permissions:{canViewTasks:true}}));
 await ok(setDoc(doc(db('otherOwner'),'app_config/general_config'),{isEnabled:false}));
});
test('admin retains ordinary operational tools',async()=>{
 for(const path of ['tasks/new','trainings/new','trainings/new/steps/s','quizzes/q','competitions/c','equipment/e','inventory/i','daily_schedule/d','field_duties/d','field_guards/g'])await ok(setDoc(doc(db('admin'),path),{title:'QA'}));
});
test('trainee cannot create administrative content or modify another trainee progress',async()=>{
 for(const path of ['tasks/new','trainings/new','quizzes/new','competitions/new','academy_private/new'])await no(setDoc(doc(db('student'),path),{title:'bad'}));
 await no(updateDoc(doc(db('student'),'task_progress/other'),{percent:100}));
 await no(updateDoc(doc(db('student'),'task_progress/own'),{taskId:'otherTask'}));
 await no(setDoc(doc(db('student'),'task_progress/unassigned'),{userId:'student',taskId:'otherTask',percent:50}));
 await no(updateDoc(doc(db('student'),'task_progress/own'),{percent:101}));
 await ok(updateDoc(doc(db('student'),'task_progress/own'),{percent:20,currentValue:2,notes:'QA'}));
});
test('new task progress and its history are accepted atomically only for the same actor',async()=>{
 const s=db('student'),batch=writeBatch(s);
 batch.set(doc(s,'task_progress/new'),{userId:'student',taskId:'assigned',percent:10,currentValue:1});
 batch.set(doc(s,'task_progress/new/updates/qa'),{createdByUid:'student',updatedBy:'student',note:'QA'});
 await ok(batch.commit());
 await no(setDoc(doc(s,'task_progress/new/updates/forged'),{createdByUid:'other',updatedBy:'other'}));
 await no(updateDoc(doc(s,'task_progress/new/updates/qa'),{note:'rewritten'}));
});
test('query scopes protect other trainee results and progress',async()=>{
 const s=db('student');
 await ok(getDocs(query(collection(s,'results'),where('traineeUid','==','student'))));
 await no(getDocs(collection(s,'results')));
 await no(getDoc(doc(s,'results/other')));
 await ok(getDocs(query(collection(s,'task_progress'),where('userId','==','student'))));
 await no(getDocs(collection(s,'task_progress')));
});
test('quiz submission cannot claim a grade or belong to somebody else',async()=>{
 const s=db('student'),data={quizId:'q',traineeUid:'student',answers:[1]};
 await ok(setDoc(doc(s,'quiz_results/own'),data));
 await no(setDoc(doc(s,'quiz_results/fake'),{...data,earnedScore:100}));
 await no(setDoc(doc(s,'quiz_results/other'),{...data,traineeUid:'other'}));
 await no(updateDoc(doc(s,'quiz_results/own'),{earnedScore:100}));
});
test('equipment custody permits own checkout and return but not editing master data or stealing custody',async()=>{
 const s=db('student');
 await ok(updateDoc(doc(s,'equipment/e'),{status:'inUse',currentUserId:'student',currentUserName:'QA'}));
 await no(updateDoc(doc(db('other'),'equipment/e'),{status:'available',currentUserId:''}));
 await no(updateDoc(doc(s,'equipment/e'),{name:'changed'}));
 await ok(updateDoc(doc(s,'equipment/e'),{status:'available',currentUserId:'',currentUserName:''}));
});
test('notifications cannot be readdressed or broadcast by trainees',async()=>{
 const s=db('student');
 await ok(updateDoc(doc(s,'user_notifications/n'),{isRead:true}));
 await no(updateDoc(doc(s,'user_notifications/n'),{uid:'other'}));
 await no(getDoc(doc(db('other'),'user_notifications/n')));
 await no(setDoc(doc(s,'notifications/all'),{title:'forged'}));
});

test('legacy app contracts remain unchanged while shared profile tampering cannot grant academy access',async()=>{
 const guest=env.unauthenticatedContext().firestore();
 for(const path of ['users/shared','config/shared','locations/shared','measurements/shared']) {
  await ok(setDoc(doc(guest,path),{role:'owner',permissions:{canViewTasks:true}}));
  await ok(getDoc(doc(guest,path)));
 }
 const otherApp=db('other-app');
 await ok(setDoc(doc(otherApp,'users/other-app'),{role:'owner',permissions:{canViewTasks:true}}));
 await ok(setDoc(doc(otherApp,'trips/shared'),{status:'active'}));
 await no(setDoc(doc(otherApp,'tasks/forged'),{title:'forged'}));
 await no(getDoc(doc(otherApp,'academy_users/admin')));
 await no(setDoc(doc(otherApp,'academy_users/other-app'),{role:'owner'}));
 await no(getDoc(doc(guest,'academy_users/admin')));
});
test('an owner revoked only in academy remains a legacy owner without academy authority and can be regranted explicitly',async()=>{
 await env.withSecurityRulesDisabled(async ctx=>{
  await setDoc(doc(ctx.firestore(),'users/revoked'),{role:'owner'});
  await setDoc(doc(ctx.firestore(),'academy_users/revoked'),{role:'trainee',permissions:{}});
 });
 await no(setDoc(doc(db('revoked'),'app_config/general_config'),{isEnabled:false}));
 await ok(getDoc(doc(db('revoked'),'users/revoked')));
 await ok(updateDoc(doc(db('owner'),'academy_users/revoked'),{role:'owner'}));
 await ok(setDoc(doc(db('revoked'),'app_config/general_config'),{isEnabled:true}));
});

test('owner blocking revokes academy access, user cannot unblock self, and owner restore preserves shared app',async()=>{
 const owner=db('owner'),student=db('student');
 await env.withSecurityRulesDisabled(ctx=>setDoc(doc(ctx.firestore(),'users/student'),{role:'CLIENT',isBlocked:false}));
 await ok(updateDoc(doc(owner,'academy_users/student'),{isBlocked:true}));
 await no(getDoc(doc(student,'tasks/assigned')));
 await no(updateDoc(doc(student,'academy_users/student'),{isBlocked:false}));
 await ok(getDoc(doc(student,'users/student')));
 await ok(updateDoc(doc(owner,'academy_users/student'),{isBlocked:false}));
 await ok(getDoc(doc(student,'tasks/assigned')));
 const shared=await getDoc(doc(student,'users/student'));
 if(shared.data().role!=='CLIENT'||shared.data().isBlocked!==false)throw new Error('Shared app profile changed');
});

test('scoped device ban denies academy operations but preserves fixed owner and legacy app',async()=>{
 const id='academy_android_'+'a'.repeat(64);
 await ok(updateDoc(doc(db('student'),'academy_users/student'),{lastDeviceId:id}));
 await ok(setDoc(doc(db('owner'),'blocked_devices',id),{scope:'drone-academy'}));
 await no(getDoc(doc(db('student'),'tasks/assigned')));
 await no(updateDoc(doc(db('student'),'academy_users/student'),{displayName:'cannot edit'}));
 await ok(getDoc(doc(db('student'),'users/student')));
 await ok(updateDoc(doc(db('owner'),'academy_users/owner'),{lastDeviceId:id,isBlocked:true}));
 await ok(getDoc(doc(db('owner'),'tasks/assigned')));
 await ok(deleteDoc(doc(db('owner'),'blocked_devices',id)));
 await ok(getDoc(doc(db('student'),'tasks/assigned')));
});
test('new device binding grants no roles or unblock authority and ignores old build IDs',async()=>{
 const id='academy_android_'+'b'.repeat(64);
 await no(updateDoc(doc(db('student'),'academy_users/student'),{lastDeviceId:id,role:'admin'}));
 await ok(updateDoc(doc(db('student'),'academy_users/student'),{lastDeviceId:id}));
 await ok(updateDoc(doc(db('owner'),'academy_users/student'),{isBlocked:true}));
 await no(updateDoc(doc(db('student'),'academy_users/student'),{lastDeviceId:'academy_android_'+'c'.repeat(64)}));
 await ok(updateDoc(doc(db('owner'),'academy_users/student'),{isBlocked:false,lastDeviceId:'legacy-build'}));
 await ok(setDoc(doc(db('owner'),'blocked_devices/legacy-build'),{reason:'legacy'}));
 await ok(getDoc(doc(db('student'),'tasks/assigned')));
});

test('revoked account may detach own push token but cannot replace it or regain access',async()=>{
 await ok(updateDoc(doc(db('owner'),'academy_users/student'),{fcmToken:'old',isBlocked:true}));
 await no(updateDoc(doc(db('student'),'academy_users/student'),{fcmToken:'replacement'}));
 await ok(updateDoc(doc(db('student'),'academy_users/student'),{fcmToken:deleteField()}));
 await no(getDoc(doc(db('student'),'tasks/assigned')));
 await no(updateDoc(doc(db('student'),'academy_users/student'),{isBlocked:false}));
});


test('future task start prevents progress and history writes, while owner retains access',async()=>{
 await env.withSecurityRulesDisabled(ctx=>updateDoc(doc(ctx.firestore(),'tasks/assigned'),{startAtMillis:Date.now()+86400000,startDate:'2099-01-01T00:00:00Z'}));
 await no(updateDoc(doc(db('student'),'task_progress/own'),{currentValue:2,percent:20}));
 await no(setDoc(doc(db('student'),'task_progress/new'),{taskId:'assigned',userId:'student',currentValue:2,percent:20}));
 await no(setDoc(doc(db('student'),'task_progress/own/updates/early'),{createdByUid:'student',updatedBy:'student'}));
 await ok(updateDoc(doc(db('owner'),'task_progress/own'),{currentValue:2,percent:20}));
});
test('past task start allows assigned users and legacy dates fail closed without a server timestamp',async()=>{
 await env.withSecurityRulesDisabled(ctx=>updateDoc(doc(ctx.firestore(),'tasks/assigned'),{startAtMillis:Date.now()-60000,startDate:'2020-01-01T00:00:00Z'}));
 await ok(updateDoc(doc(db('student'),'task_progress/own'),{currentValue:2,percent:20}));
 await ok(setDoc(doc(db('student'),'task_progress/own/updates/started'),{createdByUid:'student',updatedBy:'student'}));
 await env.withSecurityRulesDisabled(ctx=>updateDoc(doc(ctx.firestore(),'tasks/assigned'),{startAtMillis:deleteField()}));
 await no(updateDoc(doc(db('student'),'task_progress/own'),{currentValue:3,percent:30}));
});

async function seedChat(data={}){
 await env.withSecurityRulesDisabled(ctx=>setDoc(doc(ctx.firestore(),'academy_chats','room'),{
 type:'group',title:'QA',members:['owner','student','trainer'],memberMap:{owner:true,student:true,trainer:true},moderators:['trainer'],createdBy:'owner',...data}));
}
test('chat membership protects rooms and messages from outsiders and blocked users',async()=>{
 await seedChat();
 await ok(getDoc(doc(db('student'),'academy_chats','room')));
 await no(getDoc(doc(db('other'),'academy_chats','room')));
 await no(getDoc(doc(db(),'academy_chats','room')));
 await no(setDoc(doc(db('student'),'academy_chats','forged'),{type:'group',title:'forged',members:['student','other'],moderators:[],createdBy:'student',createdAt:serverTimestamp(),updatedAt:serverTimestamp()}));
 await no(setDoc(doc(db('student'),'academy_chats','dm'),{type:'direct',title:'DM',members:['student','other'],moderators:[],createdBy:'student',createdAt:serverTimestamp(),updatedAt:serverTimestamp()}));
});
test('moderator may manage members but cannot promote, rename or remove group creator',async()=>{
 await seedChat();
 await ok(updateDoc(doc(db('trainer'),'academy_chats','room'),{members:['owner','student','trainer','other'],memberMap:{owner:true,student:true,trainer:true,other:true},updatedAt:serverTimestamp()}));
 await no(updateDoc(doc(db('trainer'),'academy_chats','room'),{moderators:['trainer','other']}));
 await no(updateDoc(doc(db('trainer'),'academy_chats','room'),{members:['student','trainer'],updatedAt:serverTimestamp()}));
 await no(updateDoc(doc(db('student'),'academy_chats','room'),{members:['owner','student','trainer','other'],memberMap:{owner:true,student:true,trainer:true,other:true},updatedAt:serverTimestamp()}));
 await ok(updateDoc(doc(db('owner'),'academy_chats','room'),{moderators:['student']}));
});
test('chat messages bind sender identity and reject cross-room photos, invalid location and outsider reads',async()=>{
 await seedChat();
 const message={senderId:'student',senderName:'مستخدم',kind:'text',text:'QA',createdAt:serverTimestamp()};
 await ok(setDoc(doc(db('student'),'academy_chats','room','messages','m'),message));
 await no(setDoc(doc(db('student'),'academy_chats','room','messages','spoof'),{...message,senderId:'other'}));
 await no(setDoc(doc(db('student'),'academy_chats','room','messages','name'),{...message,senderName:'forged'}));
 await no(setDoc(doc(db('student'),'academy_chats','room','messages','badphoto'),{...message,kind:'image',imagePath:'academy_chat_media/other/student/x'}));
 await ok(setDoc(doc(db('student'),'academy_chats','room','messages','photo'),{...message,kind:'image',imagePath:'academy_chat_media/room/student/photo'}));
 await no(setDoc(doc(db('student'),'academy_chats','room','messages','badgeo'),{...message,kind:'location',location:{latitude:91,longitude:0}}));
 await ok(setDoc(doc(db('student'),'academy_chats','room','messages','geo'),{...message,kind:'location',location:{latitude:0,longitude:0}}));
 await no(getDocs(collection(db('other'),'academy_chats','room','messages')));
 await no(updateDoc(doc(db('student'),'academy_chats','room','messages','m'),{text:'rewrite'}));
 await env.withSecurityRulesDisabled(ctx=>updateDoc(doc(ctx.firestore(),'academy_chats','room'),{members:['owner','trainer']}));
 await no(getDoc(doc(db('student'),'academy_chats','room','messages','m')));
});

test('chat own edits, moderator deletion and replies preserve sender and original timestamp',async()=>{
 await seedChat();
 const message={senderId:'student',senderName:'مستخدم',kind:'text',text:'original',createdAt:serverTimestamp()};
 await ok(setDoc(doc(db('student'),'academy_chats','room','messages','original'),message));
 await ok(updateDoc(doc(db('student'),'academy_chats','room','messages','original'),{text:'edited',editedAt:serverTimestamp()}));
 await no(updateDoc(doc(db('trainer'),'academy_chats','room','messages','original'),{text:'forged edit',editedAt:serverTimestamp()}));
 await no(updateDoc(doc(db('student'),'academy_chats','room','messages','original'),{senderId:'trainer',text:'forged',editedAt:serverTimestamp()}));
 await ok(setDoc(doc(db('trainer'),'academy_chats','room','messages','reply'),{...message,senderId:'trainer',replyToId:'original'}));
 await no(setDoc(doc(db('trainer'),'academy_chats','room','messages','unknownreply'),{...message,senderId:'trainer',replyToId:'missing'}));
 await ok(updateDoc(doc(db('trainer'),'academy_chats','room','messages','original'),{kind:'deleted',text:'',deleted:true,deletedBy:'trainer',deletedAt:serverTimestamp()}));
 await no(updateDoc(doc(db('student'),'academy_chats','room','messages','original'),{text:'resurrect',editedAt:serverTimestamp()}));
 await ok(getDoc(doc(db('student'),'academy_chats','room','messages','reply')));
});
test('inbox preview cannot be forged and tracks atomic message creation and edits',async()=>{
 await seedChat();
 const student=db('student');
 await no(updateDoc(doc(student,'academy_chats','room'),{lastMessageId:'missing',lastMessage:'fake',lastSenderId:'student',updatedAt:serverTimestamp()}));
 const write=writeBatch(student);
 write.set(doc(student,'academy_chats','room','messages','last'),{senderId:'student',senderName:'مستخدم',kind:'text',text:'first',createdAt:serverTimestamp()});
 write.update(doc(student,'academy_chats','room'),{lastMessageId:'last',lastMessage:'first',lastSenderId:'student',updatedAt:serverTimestamp()});
 await ok(write.commit());
 const edit=writeBatch(student);edit.update(doc(student,'academy_chats','room','messages','last'),{text:'second',editedAt:serverTimestamp()});
 edit.update(doc(student,'academy_chats','room'),{lastMessage:'second',updatedAt:serverTimestamp()});await ok(edit.commit());
 const moderator=db('trainer'),remove=writeBatch(moderator);
 remove.update(doc(moderator,'academy_chats','room','messages','last'),{kind:'deleted',text:'',deleted:true,deletedBy:'trainer',deletedAt:serverTimestamp()});
 remove.update(doc(moderator,'academy_chats','room'),{lastMessage:'حُذفت الرسالة',updatedAt:serverTimestamp()});await ok(remove.commit());
});

test('group membership rejects malformed IDs that could break clients or notification paths',async()=>{
 await seedChat();
 for(const bad of [42,'bad/path','x'.repeat(129),'']) {
  await no(updateDoc(doc(db('trainer'),'academy_chats','room'),{members:['owner','student','trainer',bad],memberMap:Object.fromEntries(['owner','student','trainer',bad].filter(id=>id!=='').map(id=>[id,true])),updatedAt:serverTimestamp()}));
 }
});
