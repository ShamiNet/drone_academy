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
