const {test} = require('node:test');
const assert = require('node:assert/strict');
const {deliveryPolicy} = require('../scripts/release-delivery.cjs');
test('publishing does not opt members into the APK link and clears legacy auto-link',()=>{
 assert.deepEqual(deliveryPolicy({updateUrl:{stringValue:'old.apk'}},'new.apk'),{enabled:false,manualUrl:'',memberUrl:''});
});
test('enabled publishing follows new APK while preserving independent manual URL',()=>{
 assert.deepEqual(deliveryPolicy({usePublishedApkForUpdate:{booleanValue:true},manualUpdateUrl:{stringValue:'manual.apk'}},'new.apk'),
 {enabled:true,manualUrl:'manual.apk',memberUrl:'new.apk'});
});
test('disabled publishing uses only the saved manual URL and does not reuse prior auto-link',()=>{
 assert.equal(deliveryPolicy({usePublishedApkForUpdate:{booleanValue:false},manualUpdateUrl:{stringValue:'manual.apk'}},'new.apk').memberUrl,'manual.apk');
 assert.equal(deliveryPolicy({usePublishedApkForUpdate:{booleanValue:false},updateUrl:{stringValue:'old.apk'},latestApkUrl:{stringValue:'old.apk'}},'new.apk').memberUrl,'');
});
