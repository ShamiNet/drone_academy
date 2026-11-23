const {test,before,after}=require('node:test');
const assert=require('node:assert/strict');
const admin=require('firebase-admin');let app,db;
before(()=>{app=admin.initializeApp({projectId:'demo-drone-security'},'chat-integration');db=app.firestore();});
after(async()=>{await app?.delete();});
async function account(email,role,extra={}){
 const body={email,password:'QA-password-12345',returnSecureToken:true};
 const response=await fetch('http://127.0.0.1:9098/identitytoolkit.googleapis.com/v1/accounts:signUp?key=qa',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body)});
 const data=await response.json();assert.ok(data.idToken,JSON.stringify(data));
 await db.doc('academy_users/'+data.localId).set({email,role,displayName:'QA',...extra});return data;
}
async function call(token,data,fn='academyurgentcall'){const response=await fetch('http://127.0.0.1:5005/demo-drone-security/us-central1/'+fn,{method:'POST',headers:{'Content-Type':'application/json',...(token?{Authorization:'Bearer '+token}:{})},body:JSON.stringify({data})});return response.json();}
test('urgent call authenticates owner, excludes blocked recipients, is idempotent and throttled',async()=>{
 const owner=await account('kloklop8@gmail.com','trainee',{isBlocked:true});
 const adminUser=await account('chat-admin@qa.example','admin');
 const member=await account('chat-member@qa.example','trainee');
 const blocked=await account('chat-blocked@qa.example','trainee',{isBlocked:true});
 const input={requestId:'call_qa_12345678',message:'QA only',recipientIds:[member.localId,blocked.localId]};
 assert.equal((await call(null,input)).error.status,'UNAUTHENTICATED');
 assert.equal((await call(adminUser.idToken,input)).error.status,'PERMISSION_DENIED');
 const first=await call(owner.idToken,input);assert.equal(first.result?.recipients,1,JSON.stringify(first));
 const retry=await call(owner.idToken,input);assert.equal(retry.result?.recipients,1,JSON.stringify(retry));
 const notices=await db.collection('user_notifications').where('data.type','==','academy_call').get();assert.equal(notices.size,1);assert.equal(notices.docs[0].data().uid,member.localId);
 assert.equal((await call(owner.idToken,{...input,requestId:'call_qa_98765432'})).error.status,'RESOURCE_EXHAUSTED');
 const direct=await call(owner.idToken,{peerId:member.localId},'academycreatedirectchat');
 assert.ok(direct.result?.chatId,JSON.stringify(direct));
 const reverse=await call(member.idToken,{peerId:owner.localId},'academycreatedirectchat');
 assert.equal(reverse.result?.chatId,direct.result.chatId);
 assert.equal((await call(member.idToken,{peerId:blocked.localId},'academycreatedirectchat')).error.status,'PERMISSION_DENIED');
});
