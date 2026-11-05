const {test,after}=require('node:test');
const fs=require('node:fs');
const {initializeTestEnvironment,assertSucceeds:ok,assertFails:no}=require('@firebase/rules-unit-testing');
const {doc,setDoc,getDoc,setLogLevel}=require('firebase/firestore');
setLogLevel('silent');
let env;after(async()=>env?.cleanup());
test('bootstrap locks new authority before migration without changing legacy app access',async()=>{
 env=await initializeTestEnvironment({projectId:'demo-drone-bootstrap',firestore:{host:'127.0.0.1',port:8085,rules:fs.readFileSync('../security/firestore.bootstrap.rules','utf8')}});
 const guest=env.unauthenticatedContext().firestore();
 for(const path of ['users/shared','config/shared','locations/shared','measurements/shared'])await ok(setDoc(doc(guest,path),{role:'owner'}));
 const ordinary=env.authenticatedContext('ordinary',{email:'ordinary@example.com'}).firestore();
 await ok(setDoc(doc(ordinary,'tasks/bootstrap-preserved'),{title:'same pre-migration access'}));
 await no(setDoc(doc(ordinary,'academy_users/ordinary'),{role:'owner'}));
 await no(getDoc(doc(guest,'academy_users/ordinary')));
 const root=env.authenticatedContext('root',{email:'kloklop8@gmail.com'}).firestore();
 await ok(setDoc(doc(root,'academy_users/root'),{role:'owner'}));
});
