const {test,before,after}=require('node:test');
const fs=require('node:fs');
const {initializeTestEnvironment,assertSucceeds:ok,assertFails:no}=require('@firebase/rules-unit-testing');
const {doc,setDoc,updateDoc}=require('firebase/firestore');
const {ref,uploadBytes,getMetadata,deleteObject}=require('firebase/storage');
let env;
before(async()=>{
 env=await initializeTestEnvironment({projectId:'demo-drone-security',firestore:{host:'127.0.0.1',port:8085,rules:fs.readFileSync('../firestore.rules','utf8')},storage:{host:'127.0.0.1',port:9199,rules:fs.readFileSync('../storage.academy-chat.rules','utf8')}});
 await env.withSecurityRulesDisabled(async ctx=>{
  for(const id of ['member','outside','blocked'])await setDoc(doc(ctx.firestore(),'academy_users',id),{role:'trainee',isBlocked:id==='blocked'});
  await setDoc(doc(ctx.firestore(),'academy_chats','qa-room'),{members:['member','blocked']});
  await setDoc(doc(ctx.firestore(),'academy_chats','qa-room','messages','photo'),{kind:'image',imagePath:'academy_chat_media/qa-room/member/photo'});
 });
});
after(async()=>{await env?.cleanup();});
function storage(uid){return uid?env.authenticatedContext(uid,{email:uid+'@qa.example'}).storage():env.unauthenticatedContext().storage();}
const path='academy_chat_media/qa-room/member/photo';
test('chat photos require membership, own upload path, image type and size',async()=>{
 await ok(uploadBytes(ref(storage('member'),path),new Uint8Array([1,2,3]),{contentType:'image/jpeg'}));
 await ok(getMetadata(ref(storage('member'),path)));
 await no(getMetadata(ref(storage('outside'),path)));
 await no(getMetadata(ref(storage(),path)));
 await no(getMetadata(ref(storage('blocked'),path)));
 await no(uploadBytes(ref(storage('member'),'academy_chat_media/qa-room/outside/forged'),new Uint8Array([1]),{contentType:'image/jpeg'}));
 await no(uploadBytes(ref(storage('member'),'academy_chat_media/qa-room/member/script'),new Uint8Array([1]),{contentType:'text/html'}));
 await no(uploadBytes(ref(storage('member'),'academy_chat_media/qa-room/member/huge'),new Uint8Array(5*1024*1024+1),{contentType:'image/jpeg'}));
 await env.withSecurityRulesDisabled(ctx=>updateDoc(doc(ctx.firestore(),'academy_chats','qa-room'),{members:['outside']}));
 await no(getMetadata(ref(storage('member'),path)));
});
test('other application bus photo access is preserved exactly',async()=>{
 const item=ref(storage('outside'),'bus_photos/qa-photo');
 await ok(uploadBytes(item,new Uint8Array([1,2]),{contentType:'image/jpeg'}));
 await ok(getMetadata(item));
 await no(getMetadata(ref(storage(),'bus_photos/qa-photo')));
 await ok(deleteObject(item));
});
