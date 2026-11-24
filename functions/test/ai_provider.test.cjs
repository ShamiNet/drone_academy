const {test}=require('node:test');const assert=require('node:assert/strict');
const {createGoogleGenerator}=require('../lib/ai_provider.js');
const keys=['first-private-dummy-key-00000001','second-private-dummy-key-00000002','third-private-dummy-key-00000003'];
const catalog={models:[{name:'models/gemini-3.8-flash',supportedGenerationMethods:['generateContent']},{name:'models/gemini-3.5-flash-lite',supportedGenerationMethods:['generateContent']}]};
const answer={candidates:[{finishReason:'STOP',content:{parts:[{text:'Actual answer'}]}}]};
const response=(status,body={})=>new Response(JSON.stringify(body),{status,headers:{'Content-Type':'application/json'}});
function fixture(action){const attempts=[],events=[];const generate=createGoogleGenerator(()=>keys,{transport:async(url,options)=>{
 const slot=keys.indexOf(options.headers['x-goog-api-key']);const operation=url.includes(':generateContent')?'generate':'models';attempts.push({slot,operation,url,body:options.body});return action(slot,operation,options);
},log:(event,data)=>events.push({event,data})});return {generate,attempts,events};}
const code=c=>e=>e.code===c;
test('invalid first key uses second key and never logs credentials or prompts',async()=>{
 const f=fixture((slot,operation)=>operation==='models'?response(200,catalog):response(slot===0?401:200,answer));
 const result=await f.generate('private question',false);assert.equal(result.text,'Actual answer');assert.deepEqual(f.attempts.filter(a=>a.operation==='generate').map(a=>a.slot),[0,1]);
 const logs=JSON.stringify(f.events);for(const secret of [...keys,'private question'])assert.ok(!logs.includes(secret));
});
test('two failed keys use the third key with bounded total attempts',async()=>{
 const f=fixture((slot,operation)=>operation==='models'?response(200,catalog):response(slot===0?503:slot===1?403:200,answer));
 assert.equal((await f.generate('Hi',false)).text,'Actual answer');assert.deepEqual(f.attempts.filter(a=>a.operation==='generate').map(a=>a.slot),[0,1,2]);assert.equal(f.attempts.length,4);
});
test('timeout fails over and requested JSON format is preserved',async()=>{
 const f=fixture((slot,operation,options)=>{if(operation==='models')return response(200,catalog);if(slot===0)throw Object.assign(new Error('network'),{name:'TimeoutError'});assert.equal(JSON.parse(options.body).generationConfig.responseMimeType,'application/json');return response(200,answer);});
 assert.equal((await f.generate('Grade',true)).text,'Actual answer');
});
test('all exhausted keys return quota error without fabricated output',async()=>{
 const f=fixture((slot,operation)=>response(operation==='models'?200:429,operation==='models'?catalog:{}));
 await assert.rejects(f.generate('Hi',false),code('resource-exhausted'));assert.equal(f.attempts.filter(a=>a.operation==='generate').length,3);
});
test('policy blocks and truncated answers are not retried with another key',async()=>{
 for(const finishReason of ['SAFETY','MAX_TOKENS']){const f=fixture((slot,operation)=>response(200,operation==='models'?catalog:{candidates:[{finishReason}]}));await assert.rejects(f.generate('Hi',false),code('failed-precondition'));assert.equal(f.attempts.filter(a=>a.operation==='generate').length,1);}
});
test('catalog authentication failure tries next credential before generation',async()=>{
 const f=fixture((slot,operation)=>operation==='models'?response(slot===0?401:200,catalog):response(200,answer));
 await f.generate('Hi',false);assert.deepEqual(f.attempts.map(a=>[a.slot,a.operation]),[[0,'models'],[1,'models'],[1,'generate']]);
});
test('recent failed credentials cool down; next query prefers successful key',async()=>{
 const f=fixture((slot,operation)=>operation==='models'?response(200,catalog):response(slot===0?503:200,answer));
 await f.generate('one',false);const before=f.attempts.length;await f.generate('two',false);assert.deepEqual(f.attempts.slice(before).map(a=>a.slot),[1]);assert.ok(f.attempts.at(-1).url.includes('gemini-3.5-flash-lite'));
});
test('missing keys fail before any network request',async()=>{
 let calls=0;const generate=createGoogleGenerator(()=>[],{transport:async()=>{calls++;return response(200,{});}});await assert.rejects(generate('Hi',false),code('failed-precondition'));assert.equal(calls,0);
});
test('empty provider output cannot be reported as success',async()=>{
 const f=fixture((slot,operation)=>response(200,operation==='models'?catalog:{candidates:[{finishReason:'STOP',content:{parts:[]}}]}));await assert.rejects(f.generate('Hi',false),code('unavailable'));
});

test('trusted instructions are separate from untrusted user data',async()=>{
 const f=fixture((slot,operation,options)=>{if(operation==='models')return response(200,catalog);const data=JSON.parse(options.body);assert.equal(data.systemInstruction.parts[0].text,'Trusted server instruction');assert.equal(data.contents[0].parts[0].text,'Untrusted question');return response(200,answer);});await f.generate('Untrusted question',false,'Trusted server instruction');
});

test('available verified production model is preferred over slower newer models',async()=>{
 const f=fixture((slot,operation)=>response(200,operation==='models'?{models:[...catalog.models,{name:'models/gemini-3.6-flash',supportedGenerationMethods:['generateContent']}]}:answer));
 const result=await f.generate('Hi',false);assert.equal(result.model,'gemini-3.6-flash');
});

test('manual selection starts with requested key and still fails over safely',async()=>{
 const f=fixture((slot,operation)=>operation==='models'?response(200,catalog):response(slot===2?503:200,answer));
 const result=await f.generate('Hi',false,undefined,3);
 assert.deepEqual(f.attempts.filter(a=>a.operation==='generate').map(a=>a.slot),[2,0]);
 assert.equal(result.credentialSlot,1);
});
