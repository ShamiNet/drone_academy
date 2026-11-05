const roles=new Set(['owner','admin','trainer','trainee']);
function isCodeOnlyProfile(doc) {
 const f=doc.fields??{};
 return !!f.code && !!f.isTrackingAllowed && !f.displayName?.stringValue?.trim() && !f.email?.stringValue?.trim();
}
function membershipPlan(source,ownerUid,nativeIdentities) {
 if (!(nativeIdentities instanceof Map) || !nativeIdentities.has(ownerUid)) throw Error('Verified native Auth identities are required');
 const uid=doc=>doc.name.split('/').at(-1),role=doc=>doc.fields?.role?.stringValue;
 if(!source.some(doc=>uid(doc)===ownerUid))throw Error('Fixed owner missing from shared source');
 const selected=source.filter(doc=>uid(doc)===ownerUid||(roles.has(role(doc))&&nativeIdentities.has(uid(doc))&&!isCodeOnlyProfile(doc)));
 const revoked=selected.filter(doc=>uid(doc)!==ownerUid&&role(doc)==='owner').map(uid);
 const writes=selected.map(doc=>{
  if(!doc.name.includes('/documents/users/'))throw Error('Unexpected source collection');
  const id=uid(doc),fields=structuredClone(doc.fields??{});
  fields.uid={stringValue:id};fields.id={stringValue:id};
  if(nativeIdentities.get(id)?.email)fields.email={stringValue:nativeIdentities.get(id).email};
  if(!fields.displayName?.stringValue?.trim() && nativeIdentities.get(id)?.displayName)fields.displayName={stringValue:nativeIdentities.get(id).displayName};
  if(id!==ownerUid&&fields.email?.stringValue?.toLowerCase()==='kloklop8@gmail.com')fields.email={stringValue:''};
  if(id===ownerUid){fields.role={stringValue:'owner'};fields.email={stringValue:'kloklop8@gmail.com'};}
  else if(role(doc)==='owner'){
   fields.role={stringValue:'trainee'};
   fields.permissions={mapValue:{fields:{...(fields.permissions?.mapValue?.fields??{}),canSendBroadcast:{booleanValue:false},canUseAi:{booleanValue:false}}}};
   fields.canSendBroadcast={booleanValue:false};fields.canUseAi={booleanValue:false};
  }
  fields.academyMigrationVersion={integerValue:'1'};
  return {update:{name:doc.name.replace('/documents/users/','/documents/academy_users/'),fields},currentDocument:{exists:false}};
 });
 return {writes,revoked,selectedIds:selected.map(uid),excluded:source.length-selected.length};
}
module.exports={membershipPlan,isCodeOnlyProfile};
