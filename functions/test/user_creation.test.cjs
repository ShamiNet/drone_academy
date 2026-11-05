const {test} = require('node:test');
const assert = require('node:assert/strict');
const {handleCreateUser, actorFromRecords} = require('../lib/user_creation.js');
const payload = () => ({email:'student@example.com',password:'Strong-pass-123',displayName:'Test student',role:'trainee',requestId:'qa_request_00000001'});
function fixture(owner=true) {
 const profiles=new Map(), identities=new Map();
 let calls=0, failProfile=false, failCleanup=false, revoke=false;
 const deps={
  authorize:async uid=>{calls++; if(revoke && calls>1) throw Object.assign(new Error('revoked'),{code:'permission-denied'}); return {uid,owner,admin:true};},
  getProfile:async uid=>profiles.get(uid)??null,
  createAuth:async data=>{if(identities.has(data.uid)) throw Object.assign(new Error('exists'),{code:'auth/uid-already-exists'}); identities.set(data.uid,{email:data.email});},
  createProfile:async(uid,data)=>{if(failProfile) throw new Error('write denied'); profiles.set(uid,data);},
  deleteAuth:async uid=>{if(failCleanup)throw new Error('cleanup');identities.delete(uid);},
  timestamp:()=>123,cleanupFailed:()=>{},
 };
 return {profiles,identities,deps,fail:()=>{failProfile=true;},failCleanup:()=>{failCleanup=true;},revoke:()=>{revoke=true;}};
}
const request=data=>({auth:{uid:'caller'},data});
const rejected=code=>e=>e.code===code;
test('native owner email grants full authority despite edited profile role/block',()=>{
 assert.equal(actorFromRecords('u',{email:'KLOKLOP8@gmail.com'},{role:'trainee',isBlocked:true}).owner,true);
 assert.throws(()=>actorFromRecords('u',{email:'other@example.com'},{email:'kloklop8@gmail.com',role:'trainee'}),rejected('permission-denied'));
 assert.throws(()=>actorFromRecords('u',{email:'kloklop8@gmail.com',disabled:true},null),rejected('permission-denied'));
});
test('blocked administrators and missing profiles have no authority',()=>{
 assert.throws(()=>actorFromRecords('u',{}, {role:'admin',isBlocked:true}),rejected('permission-denied'));
 assert.throws(()=>actorFromRecords('u',{},null),rejected('permission-denied'));
});
test('unauthenticated calls and forged permissions never create Auth users',async()=>{
 const f=fixture();
 await assert.rejects(handleCreateUser({data:payload()},f.deps),rejected('unauthenticated'));
 for(const bad of [{permissions:{canSendBroadcast:true}},{uid:'owner'},{customClaims:{admin:true}},{isBlocked:false}]) {
  await assert.rejects(handleCreateUser(request({...payload(),...bad}),f.deps),rejected('invalid-argument'));
 }
 assert.equal(f.identities.size,0);
});
for(const role of ['owner','admin','root','ADMIN'])test('admin cannot grant '+role,async()=>{
 const f=fixture(false);
 await assert.rejects(handleCreateUser(request({...payload(),role}),f.deps),rejected(['owner','admin'].includes(role)?'permission-denied':'invalid-argument'));
 assert.equal(f.identities.size,0);
});
for(const role of ['trainee','trainer'])test('admin can create '+role+' with server-selected defaults',async()=>{
 const f=fixture(false),r=await handleCreateUser(request({...payload(),role}),f.deps);
 assert.equal(f.profiles.get(r.uid).role,role);
 assert.equal(f.profiles.get(r.uid).permissions.canViewQuizzes,false);
 assert.equal(Object.hasOwn(f.profiles.get(r.uid),'password'),false);
});
for(const role of ['owner','admin'])test('owner can grant '+role,async()=>{
 const f=fixture(),r=await handleCreateUser(request({...payload(),role}),f.deps);
 assert.equal(f.profiles.get(r.uid).role,role);
});
test('duplicate request returns same UID and never duplicates accounts',async()=>{
 const f=fixture(),p=payload();
 const first=await handleCreateUser(request(p),f.deps),second=await handleCreateUser(request(p),f.deps);
 assert.deepEqual(second,first);assert.equal(f.profiles.size,1);assert.equal(f.identities.size,1);
 await assert.rejects(handleCreateUser(request({...p,role:'admin'}),f.deps),rejected('already-exists'));
});
test('invalid fields and parent fail before Auth creation',async()=>{
 for(const data of [{...payload(),password:'123'},{...payload(),role:'unknown'},{...payload(),parentId:'missing'},{...payload(),requestId:'../bad'},{...payload(),displayName:5}]){
  const f=fixture(); await assert.rejects(handleCreateUser(request(data),f.deps)); assert.equal(f.identities.size,0);
 }
});
test('profile failure rolls back only the new Auth account',async()=>{
 const f=fixture();f.identities.set('untouched',{email:'existing@example.com'});f.fail();
 await assert.rejects(handleCreateUser(request(payload()),f.deps),rejected('internal'));
 assert.equal(f.identities.size,1);assert.ok(f.identities.has('untouched'));assert.equal(f.profiles.size,0);
});
test('revoked authority during Auth creation prevents profile grant and rolls back',async()=>{
 const f=fixture();f.revoke();await assert.rejects(handleCreateUser(request(payload()),f.deps));
 assert.equal(f.identities.size,0);assert.equal(f.profiles.size,0);
});
test('lost profile response is safely recognized as committed',async()=>{
 const f=fixture(),create=f.deps.createProfile;
 f.deps.createProfile=async(...args)=>{await create(...args);throw new Error('response lost');};
 assert.equal((await handleCreateUser(request(payload()),f.deps)).success,true);
 assert.equal(f.identities.size,1);
});
test('failed cleanup is explicitly reported without a false success',async()=>{
 const f=fixture();f.fail();f.failCleanup();
 await assert.rejects(handleCreateUser(request(payload()),f.deps),e=>e.code==='internal'&&e.message.includes('تنظيفه'));
});
