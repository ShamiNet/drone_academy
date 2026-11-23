const {test,before,after} = require('node:test');
const assert=require('node:assert/strict');
const admin=require('firebase-admin');
const projectId='demo-drone-security';
let app,db,auth;
before(()=>{app=admin.initializeApp({projectId},'qa-integration'); db=app.firestore();auth=app.auth();});
after(async()=>{await app?.delete();});
async function session(email,role,extra={}) {
 const response=await fetch('http://127.0.0.1:9098/identitytoolkit.googleapis.com/v1/accounts:signUp?key=qa-emulator-only',{
  method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email,password:'QA-password-12345',returnSecureToken:true}),
 });
 const data=await response.json();assert.ok(data.idToken,JSON.stringify(data.error));
 await db.collection('academy_users').doc(data.localId).set({role,email,...extra});
 return data;
}
async function call(token,data) {
 const response=await fetch('http://127.0.0.1:5005/'+projectId+'/us-central1/createnewuser',{
  method:'POST',headers:{'Content-Type':'application/json',...(token?{Authorization:'Bearer '+token}:{})},body:JSON.stringify({data}),
 });
 return response.json();
}
let sequence=0;
function input(role='trainee') {sequence++;return {email:'created-'+sequence+'@qa.example',password:'QA-password-12345',displayName:'QA integration',role,requestId:'qa_integration_'+String(sequence).padStart(10,'0')};}
test('unauthenticated deployed adapter denies before creating an account',async()=>{
 const result=await call(null,input());assert.equal(result.error.status,'UNAUTHENTICATED');
});
test('native fixed owner can create an admin despite a downgraded/blocked profile',async()=>{
 const owner=await session('kloklop8@gmail.com','trainee',{isBlocked:true});
 const payload=input('admin');
 const result=await call(owner.idToken,payload);assert.equal(result.result?.success,true,JSON.stringify(result));
 const uid=result.result.uid;
 assert.equal((await auth.getUser(uid)).email,payload.email);
 const profile=(await db.collection('academy_users').doc(uid).get()).data();
 assert.equal(profile.role,'admin');assert.equal(Object.hasOwn(profile,'password'),false);
 const retry=await call(owner.idToken,payload);assert.equal(retry.result.uid,uid);
});
test('native admin creates a trainee but cannot grant an elevated role or inject permissions',async()=>{
 const actor=await session('admin@qa.example','admin');
 for(const role of ['owner','admin']){
  const result=await call(actor.idToken,input(role));assert.equal(result.error.status,'PERMISSION_DENIED');
 }
 const forged=await call(actor.idToken,{...input(),permissions:{canSendBroadcast:true}});
 assert.equal(forged.error.status,'INVALID_ARGUMENT');
 const result=await call(actor.idToken,input());assert.equal(result.result?.success,true,JSON.stringify(result));
 assert.equal((await db.collection('academy_users').doc(result.result.uid).get()).data().role,'trainee');
});
test('forged profile owner email and revoked native admin cannot create accounts',async()=>{
 const spoof=await session('spoof@qa.example','trainee',{email:'kloklop8@gmail.com'});
 assert.equal((await call(spoof.idToken,input())).error.status,'PERMISSION_DENIED');
 const blocked=await session('blocked@qa.example','admin',{isBlocked:true});
 assert.equal((await call(blocked.idToken,input())).error.status,'PERMISSION_DENIED');
});

test('a shared-app owner cannot acquire academy authority from legacy users',async()=>{
 const actor=await session('shared-owner@qa.example','trainee');
 await db.collection('academy_users').doc(actor.localId).delete();
 await db.collection('users').doc(actor.localId).set({role:'owner',email:'kloklop8@gmail.com'});
 assert.equal((await call(actor.idToken,input('admin'))).error.status,'PERMISSION_DENIED');
});
test('removing academy membership retains the shared native Auth identity',async()=>{
 const identity=await auth.getUserByEmail('shared-owner@qa.example');
 const {onuserdeleted}=require('../lib/index.js');
 await onuserdeleted.run({params:{userId:identity.uid}});
 assert.equal((await auth.getUser(identity.uid)).email,'shared-owner@qa.example');
});

test('notification delivery isolates academy, supports large audiences and retries without resetting reads',async()=>{
 const {notifyUsers}=require('../lib/notifications.js');
 const ids=Array.from({length:505},(_,i)=>'notify-'+i);
 for(let i=0;i<ids.length;i+=400){const batch=db.batch();for(const uid of ids.slice(i,i+400))batch.set(db.collection('academy_users').doc(uid),{role:'trainee'});await batch.commit();}
 await db.collection('academy_users').doc('notify-blocked').set({role:'trainee',isBlocked:true});
 await db.collection('users').doc('notify-foreign').set({role:'admin'});
 await notifyUsers([...ids,ids[0],'notify-blocked','notify-foreign'],'QA notification','QA body',{eventId:'integration-large',type:'new_task'});
 const inbox=await db.collection('user_notifications').where('title','==','QA notification').get();
 assert.equal(inbox.size,505);
 const first=inbox.docs[0];await first.ref.update({isRead:true});
 await notifyUsers(ids,'QA notification','QA body',{eventId:'integration-large',type:'new_task'});
 assert.equal((await db.collection('user_notifications').where('title','==','QA notification').get()).size,505);
 assert.equal((await first.ref.get()).data().isRead,true);
 assert.equal((await db.collection('users').doc('notify-foreign').get()).data().role,'admin');
});
test('broadcast trigger ignores other app events and targets only selected academy membership',async()=>{
 const {onacademybroadcastcreated}=require('../lib/notifications.js');
 const ref=db.collection('notifications').doc('qa-broadcast');
 const request={source:'drone-academy',title:'QA targeted',body:'QA body',targetType:'users',targetValue:['notify-1','notify-foreign','notify-blocked']};
 await ref.set(request);
 await onacademybroadcastcreated.run({id:'integration-broadcast',data:{data:()=>request,ref},params:{id:ref.id}});
 const inbox=await db.collection('user_notifications').where('title','==','QA targeted').get();
 assert.equal(inbox.size,1);assert.equal(inbox.docs[0].data().uid,'notify-1');
 await onacademybroadcastcreated.run({id:'integration-foreign',data:{data:()=>({...request,source:'other-app'}),ref},params:{id:ref.id}});
 assert.equal((await db.collection('user_notifications').where('title','==','QA targeted').get()).size,1);
});

test('a banned academy device denies managed creation while native owner and shared app remain intact',async()=>{
 const actor=await auth.getUserByEmail('admin@qa.example');
 const id='academy_android_'+'d'.repeat(64);
 await db.collection('academy_users').doc(actor.uid).update({lastDeviceId:id});
 await db.collection('blocked_devices').doc(id).set({scope:'drone-academy'});
 const login=await fetch('http://127.0.0.1:9098/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=qa-emulator-only',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email:'admin@qa.example',password:'QA-password-12345',returnSecureToken:true})}).then(r=>r.json());
 assert.equal((await call(login.idToken,input())).error.status,'PERMISSION_DENIED');
 const root=await auth.getUserByEmail('kloklop8@gmail.com');await db.collection('academy_users').doc(root.uid).update({lastDeviceId:id});
 const rootLogin=await fetch('http://127.0.0.1:9098/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=qa-emulator-only',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email:'kloklop8@gmail.com',password:'QA-password-12345',returnSecureToken:true})}).then(r=>r.json());
 assert.equal((await call(rootLogin.idToken,input('admin'))).result?.success,true);
 assert.equal((await auth.getUser(actor.uid)).disabled,false);
 await db.collection('blocked_devices').doc(id).delete();
});

test('only an academy owner may update a member password', async () => {
 const adminSession = await session('password-admin@qa.example', 'admin');
 const member = await session('password-member@qa.example', 'trainee');
 const foreign = await auth.createUser({email: 'password-foreign@qa.example'});
 const password = 'QA-new-password-54321';
 const signIn = (email, password) => fetch(
  'http://127.0.0.1:9098/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=qa-emulator-only',
  {method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email,password,returnSecureToken:true})},
 ).then(r => r.json());
 const owner = await signIn('kloklop8@gmail.com', 'QA-password-12345');
 assert.ok(owner.idToken);
 const change = (token, uid) => fetch(
  'http://127.0.0.1:5005/'+projectId+'/us-central1/academychangeuserpassword',
  {method:'POST',headers:{'Content-Type':'application/json',...(token?{Authorization:'Bearer '+token}:{})},body:JSON.stringify({data:{uid,password}})},
 ).then(r => r.json());

 assert.equal((await change(null, member.localId)).error.status, 'UNAUTHENTICATED');
 assert.equal((await change(adminSession.idToken, member.localId)).error.status, 'PERMISSION_DENIED');
 assert.equal((await change(owner.idToken, foreign.uid)).error.status, 'NOT_FOUND');
 assert.equal((await change(owner.idToken, member.localId)).result?.ok, true);
 assert.ok((await signIn('password-member@qa.example', password)).idToken);
 assert.equal((await signIn('password-member@qa.example', 'QA-password-12345')).error.message, 'INVALID_PASSWORD');
 const stored = (await db.collection('academy_users').doc(member.localId).get()).data();
 assert.equal(Object.hasOwn(stored, 'password'), false);
});
