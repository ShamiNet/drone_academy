const {test}=require('node:test');
const assert=require('node:assert/strict');
const {chunks,notificationId,broadcastTargets,DEFAULT_CHANNEL,URGENT_CHANNEL}=require('../lib/notifications.js');
test('large recipient sets are partitioned below write limits without loss',()=>{
 const ids=Array.from({length:1201},(_,i)=>String(i));
 const groups=chunks(ids); assert.deepEqual(groups.map(x=>x.length),[400,400,400,1]);assert.deepEqual(groups.flat(),ids);
});
test('notification retry keeps the same ID while different recipients/events stay isolated',()=>{
 assert.equal(notificationId('event','user'),notificationId('event','user'));
 assert.notEqual(notificationId('event','user'),notificationId('event','other'));
 assert.notEqual(notificationId('event','user'),notificationId('other','user'));
 assert.notEqual(notificationId('a:b','c'),notificationId('a','b:c'));
});
const users=[{id:'root',data:{role:'trainee',isBlocked:true}},
 {id:'admin',data:{role:'admin',affiliation:'A'}},
 {id:'student',data:{role:'trainee',affiliation:'B'}},
 {id:'blocked',data:{role:'trainer',isBlocked:true}},
 {id:'foreign',data:{role:'CLIENT'}}];
test('all scope preserves native owner while excluding blocked and foreign roles',()=>{
 assert.deepEqual(broadcastTargets(users,{targetType:'all'},'root'),['root','admin','student']);
});
test('role and affiliation scopes cannot expand into unrelated recipients',()=>{
 assert.deepEqual(broadcastTargets(users,{targetType:'role',targetValue:'admin'},'root'),['admin']);
 assert.deepEqual(broadcastTargets(users,{targetType:'affiliation',targetValue:'B'},'root'),['student']);
 assert.deepEqual(broadcastTargets(users,{targetType:'unknown'},'root'),[]);
});
test('individual QA targeting remains constrained to active academy members',()=>{
 assert.deepEqual(broadcastTargets(users,{targetType:'users',targetValue:['student','blocked','foreign','absent']},'root'),['student']);
});
test('Android server channels match actual client channel identifiers',()=>{
 const fs=require('fs'); const client=fs.readFileSync('../lib/services/notification_service.dart','utf8');
 const manifest=fs.readFileSync('../android/app/src/main/AndroidManifest.xml','utf8');
 assert.ok(client.includes(DEFAULT_CHANNEL));assert.ok(client.includes(URGENT_CHANNEL));assert.ok(manifest.includes(DEFAULT_CHANNEL));
});

test('push text respects a byte budget for Arabic and emoji without broken Unicode',()=>{
 const {pushText}=require('../lib/notifications.js');
 const text='\u0627\u0644\u0633\u0644\u0627\u0645\ud83d\ude80'.repeat(1000);
 const short=pushText(text,1800);assert.ok(Buffer.byteLength(short,'utf8')<=1800);
 assert.equal(Buffer.from(short).toString('utf8'),short);assert.ok(!short.includes('\ufffd'));
});

const {taskNoticeAllowed}=require('../lib/task_notification_guard.js');
const activeTask={isActive:true,startAtMillis:100};
const pendingProgress={taskId:'t',status:'pending',percent:0,deadlineAt:{toMillis:()=>200}};
function noticeCheck(task,progress=pendingProgress,now=300,type='task_overdue') {
 return taskNoticeAllowed({type,taskId:'t',progressId:'p'},async path=>path==='tasks/t'?task:progress,now);
}
test('deleted and inactive tasks never send overdue notices to learner or owner',async()=>{
 for(const type of ['task_overdue','user_overdue']) {
  assert.equal(await noticeCheck(undefined,pendingProgress,300,type),false);
  assert.equal(await noticeCheck({...activeTask,isActive:false},pendingProgress,300,type),false);
 }
});
test('only started, overdue and incomplete current progress can notify',async()=>{
 assert.equal(await noticeCheck(activeTask),true);
 for(const progress of [undefined,{...pendingProgress,status:'completed'},
  {...pendingProgress,percent:100},{...pendingProgress,taskId:'other'},
  {...pendingProgress,deadlineAt:{toMillis:()=>400}}]) {
  assert.equal(await taskNoticeAllowed({type:'task_overdue',taskId:'t',progressId:'p'},
   async path=>path==='tasks/t'?activeTask:progress,300),false);
 }
 assert.equal(await noticeCheck({...activeTask,startAtMillis:400}),false);
 assert.equal(await noticeCheck({isActive:true,startDate:'legacy'}),false);
});
test('ordinary broadcasts remain independent and delayed new-task events check deletion',async()=>{
 assert.equal(await taskNoticeAllowed({type:'broadcast'},async()=>{throw Error('unexpected read');}),true);
 assert.equal(await noticeCheck(undefined,pendingProgress,300,'new_task'),false);
 assert.equal(await noticeCheck(activeTask,pendingProgress,300,'new_task'),true);
});

test('removed chat members are excluded from delayed delivery while non-chat notices remain unchanged',async()=>{
 const {chatNoticeMembers}=require('../lib/notifications.js');
 assert.deepEqual(await chatNoticeMembers({type:'academy_chat',chatId:'room'},async()=>({members:['member']})),['member']);
 assert.deepEqual(await chatNoticeMembers({type:'academy_chat',chatId:'deleted'},async()=>undefined),[]);
 assert.equal(await chatNoticeMembers({type:'broadcast'},async()=>{throw Error('unexpected');}),null);
});
test('urgent call validates recipient scope and rejects malformed or oversized requests',()=>{
 const {validateUrgentCall}=require('../lib/academy_chat.js');
 const input={requestId:'call_12345678',message:'نداء',recipientIds:['one','one','two']};
 assert.deepEqual(validateUrgentCall(input).recipients,['one','two']);
 for(const patch of [{recipientIds:[]},{recipientIds:['bad/path']},{message:'x'.repeat(401)},{requestId:'../unsafe'},{recipientIds:Array(501).fill('one')}])assert.throws(()=>validateUrgentCall({...input,...patch}));
});

test('stale summons expires without changing ordinary notification delivery',()=>{
 const {urgentNoticeExpired}=require('../lib/notifications.js');
 const {Timestamp}=require('firebase-admin/firestore');
 const old={data:{type:'academy_call'},createdAt:Timestamp.fromMillis(1000)};
 assert.equal(urgentNoticeExpired(old,122000),true);
 assert.equal(urgentNoticeExpired(old,2000),false);
 assert.equal(urgentNoticeExpired({...old,data:{type:'broadcast'}},122000),false);
});

test('chat delivery retries transient failures at most three times within one invocation',async()=>{
 const {deliverChatNotification}=require('../lib/academy_chat.js');
 let calls=0;await deliverChatNotification(async()=>{if(++calls<3)throw Error('transient');});assert.equal(calls,3);
 calls=0;await assert.rejects(()=>deliverChatNotification(async()=>{calls++;throw Error('permanent');}));assert.equal(calls,3);
});
