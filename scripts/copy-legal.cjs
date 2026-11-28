const fs = require('node:fs');
const path = require('node:path');
const root = path.resolve(__dirname, '..');
const out = path.join(root, '.tools/legal-assets/legal');
fs.mkdirSync(out, {recursive: true});
for (const name of ['LICENSE', 'NOTICE', 'THIRD_PARTY_NOTICES.md', 'PRIVACY.md', 'SOURCE_CODE.md', 'CODE_SIGNING_POLICY.md']) {
  fs.copyFileSync(path.join(root, name), path.join(out, name));
}
fs.cpSync(path.join(root, 'licenses'), path.join(out, 'licenses'), {recursive: true});
console.log('Bundled legal notices prepared.');
