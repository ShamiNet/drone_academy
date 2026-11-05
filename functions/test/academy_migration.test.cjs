const {test}=require('node:test');
const assert=require('node:assert/strict');
const {membershipPlan}=require('../scripts/academy-membership-plan.cjs');
function profile(uid,role,extra={}){return {name:'projects/qa/databases/(default)/documents/users/'+uid,fields:{role:{stringValue:role},...extra}};}
test('migration revokes all other owners without shared writes, Auth deletion, or unrelated enrollments',()=>{
 const source=[profile('root','owner'),...Array.from({length:5},(_,i)=>profile('owner'+i,'owner',{permissions:{mapValue:{fields:{canViewTasks:{booleanValue:true},canSendBroadcast:{booleanValue:true}}}}})),profile('admin','admin'),profile('trainer','trainer'),profile('trainee','trainee'),profile('erp','ADMIN'),profile('map','user')];
 const before=JSON.stringify(source),plan=membershipPlan(source,'root',new Map(source.map(d=>[d.name.split('/').at(-1),{}])));
 assert.equal(plan.revoked.length,5);assert.equal(plan.excluded,2);
 assert.equal(plan.writes.length,9);
 assert.equal(plan.writes.filter(w=>w.update.fields.role.stringValue==='owner').length,1);
 for(const write of plan.writes){assert.ok(write.update.name.includes('/documents/academy_users/'));assert.deepEqual(write.currentDocument,{exists:false});assert.equal(write.delete,undefined);}
 const revoked=plan.writes.find(w=>w.update.name.endsWith('/owner0'));
 assert.equal(revoked.update.fields.role.stringValue,'trainee');
 assert.equal(revoked.update.fields.permissions.mapValue.fields.canViewTasks.booleanValue,true);
 assert.equal(revoked.update.fields.permissions.mapValue.fields.canSendBroadcast.booleanValue,false);
 assert.equal(JSON.stringify(source),before);
});
test('fixed owner is resolved by native UID rather than an editable shared email or role',()=>{
 const source=[profile('root','user'),profile('fake','owner',{email:{stringValue:'kloklop8@gmail.com'}})];
 const plan=membershipPlan(source,'root',new Map([['root',{}],['fake',{email:'other@example.com'}]]));
 assert.equal(plan.writes[0].update.fields.role.stringValue,'owner');
 assert.equal(plan.writes[1].update.fields.role.stringValue,'trainee');
 assert.equal(plan.writes[1].update.fields.email.stringValue,'other@example.com');
 assert.throws(()=>membershipPlan(source,'missing',new Map([['missing',{}]])),/Fixed owner missing/);
});

test('administrator role alone never enrolls a legacy app code or an unverified identity',()=>{
 const source=[profile('root','owner'),profile('native','admin',{displayName:{stringValue:'Verified'}}),profile('code-only','admin',{code:{stringValue:'fixture-only'},name:{stringValue:'Legacy'},isTrackingAllowed:{booleanValue:true}}),profile('missing-auth','admin',{displayName:{stringValue:'Historical'}})];
 assert.throws(()=>membershipPlan(source,'root'),/Verified native Auth/);
 const identities=new Map([['root',{}],['native',{email:'native@example.com'}],['code-only',{}]]);
 const plan=membershipPlan(source,'root',identities);
 assert.deepEqual(plan.selectedIds,['root','native']);assert.equal(plan.excluded,2);
 assert.equal(plan.writes.some(w=>w.update.name.endsWith('/code-only')),false);
});
test('missing academy name may be recovered only from a verified native identity',()=>{
 const source=[profile('root','owner'),profile('member','admin')];
 const plan=membershipPlan(source,'root',new Map([['root',{}],['member',{email:'member@example.com',displayName:'Verified Name'}]]));
 assert.equal(plan.writes[1].update.fields.displayName.stringValue,'Verified Name');
 assert.equal(source[1].fields.displayName,undefined);
});
