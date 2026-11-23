const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const project = 'drone-academy-13a5f';
const root = path.resolve(__dirname, '..');
const out = path.join(root, 'dist', 'releases');
const cli = require(path.join(process.env.APPDATA, 'npm/node_modules/firebase-tools/lib/auth.js'));
const normalize = value => String(value ?? '').replace(/^v/, '').split('+')[0];
function versionParts(value) {
  const match = /^(\d+)\.(\d+)\.(\d+)$/.exec(normalize(value));
  if (!match) throw Error('Invalid release version.');
  return match.slice(1).map(Number);
}
function compare(a, b) {
  const first = versionParts(a), second = versionParts(b);
  for (let i = 0; i < 3; i++) if (first[i] !== second[i]) return first[i] - second[i];
  return 0;
}
async function main() {
  fs.mkdirSync(out, {recursive: true});
  const account = cli.getGlobalDefaultAccount();
  if (!account?.tokens?.refresh_token) throw Error('Run firebase login first.');
  const token = await cli.getAccessToken(account.tokens.refresh_token, ['https://www.googleapis.com/auth/cloud-platform']);
  const base = `https://firestore.googleapis.com/v1/projects/${project}/databases/(default)/documents`;
  async function request(url, body) {
    const res = await fetch(url, {method: body ? 'POST' : 'GET', headers: {Authorization: 'Bearer ' + token.access_token, 'Content-Type': 'application/json'}, body: body ? JSON.stringify(body) : undefined});
    if (res.status === 404 && !body) return null;
    if (!res.ok) throw Error('Release metadata request failed: ' + res.status);
    return res.json();
  }
  const paths = ['app_config/general_config', 'app_status/config'];
  if (process.argv[2] === 'plan') {
    const text = fs.readFileSync(path.join(root, 'pubspec.yaml'), 'utf8');
    const match = /^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$/m.exec(text);
    if (!match) throw Error('Expected version: x.y.z+build in pubspec.yaml.');
    let highest = match[1], build = Number(match[2]);
    for (const docPath of paths) {
      const doc = await request(base + '/' + docPath);
      for (const field of ['latestVersion', 'minVersion']) {
        const value = doc?.fields?.[field]?.stringValue;
        if (value && compare(value, highest) > 0) highest = normalize(value);
      }
      for (const field of ['latestBuildNumber', 'minBuildNumber']) build = Math.max(build, Number(doc?.fields?.[field]?.integerValue ?? 0));
    }
    const parts = versionParts(highest); parts[2]++;
    console.log(JSON.stringify({version: parts.join('.'), build: build + 1}));
    return;
  }
  if (process.argv[2] !== 'activate') throw Error('Use plan or activate.');
  const manifest = JSON.parse(fs.readFileSync(process.argv[3], 'utf8'));
  versionParts(manifest.version);
  if (!Number.isSafeInteger(manifest.build) || manifest.build < 1) throw Error('Invalid build.');
  const expectedUrl = `https://sh-da.web.app/downloads/drone-academy-${manifest.version}-${manifest.build}.apk`;
  if (manifest.url !== expectedUrl || !/^[a-f0-9]{64}$/.test(manifest.sha256)) throw Error('Invalid APK manifest.');
  const publishedWeb = await fetch('https://sh-da.web.app/version.json?verify=' + Date.now());
  if (!publishedWeb.ok) throw Error('Published web version is unavailable.');
  const webVersion = await publishedWeb.json();
  if (webVersion.version !== manifest.version || Number(webVersion.build_number) !== manifest.build) throw Error('Published web version does not match the APK.');
  // Never block installed clients until the public APK has been read and verified.
  const response = await fetch(manifest.url + '?verify=' + Date.now());
  if (!response.ok) throw Error('The published APK is unavailable: ' + response.status);
  const hash = crypto.createHash('sha256'); let size = 0; let signature;
  for await (const chunk of response.body) { signature ??= Buffer.from(chunk).subarray(0, 2).toString(); size += chunk.length; hash.update(chunk); }
  if (signature !== 'PK' || size !== manifest.bytes || hash.digest('hex') !== manifest.sha256) throw Error('Published APK verification failed. Old clients remain enabled.');
  const previous = await Promise.all(paths.map(p => request(base + '/' + p)));
  for (const doc of previous) {
    const latest = doc?.fields?.latestVersion?.stringValue;
    if (latest && (compare(latest, manifest.version) > 0 || (compare(latest, manifest.version) === 0 && Number(doc.fields.latestBuildNumber?.integerValue ?? 0) > manifest.build))) throw Error('A newer release exists. Refusing to downgrade.');
  }
  fs.writeFileSync(path.join(out, `metadata-before-${manifest.version}-${manifest.build}.json`), JSON.stringify(previous, null, 2));
  const str = value => ({stringValue: value});
  // Publishing a shareable APK must not silently opt members into its link.
  const delivery = previous[0]?.fields ?? {};
  const {enabled: usePublishedApkForUpdate, manualUrl: manualUpdateUrl, memberUrl} =
    require('./release-delivery.cjs').deliveryPolicy(delivery, manifest.url);
  const fields = {
    latestApkUrl: str(manifest.url), manualUpdateUrl: str(manualUpdateUrl),
    usePublishedApkForUpdate: {booleanValue: usePublishedApkForUpdate},
    latestVersion: str(manifest.version), minVersion: str(manifest.version),
    latestBuildNumber: {integerValue: String(manifest.build)}, minBuildNumber: {integerValue: String(manifest.build)},
    updateRequired: {booleanValue: true}, hasNewVersion: {booleanValue: false},
    updateUrl: str(memberUrl), updateMessage: str(manifest.notes),
    releaseLog: {mapValue: {fields: {appName: str('Drone Academy'), version: str(manifest.version), build: {integerValue: String(manifest.build)}, highlights: {arrayValue: {values: [str(manifest.notes)]}}}}},
  };
  await request(base + ':commit', {writes: paths.map((docPath, index) => ({update: {name: `projects/${project}/databases/(default)/documents/${docPath}`, fields}, updateMask: {fieldPaths: Object.keys(fields)}, currentDocument: previous[index] ? {updateTime: previous[index].updateTime} : {exists: false}}))});
  for (const docPath of paths) {
    const doc = await request(base + '/' + docPath);
    if (doc.fields.minVersion.stringValue !== manifest.version || doc.fields.latestApkUrl.stringValue !== manifest.url || doc.fields.updateUrl.stringValue !== memberUrl) throw Error('Release activation verification failed.');
  }
  console.log(`SUCCESS: public APK verified (${size} bytes); minimum supported version is ${manifest.version}+${manifest.build}. Only academy update settings were modified.`);
}
main().catch(error => {console.error(error.message); process.exitCode = 1;});
