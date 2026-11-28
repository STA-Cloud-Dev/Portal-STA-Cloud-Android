const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawnSync } = require('node:child_process');

function fixture(t) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'portal-version-'));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  fs.mkdirSync(path.join(root, 'scripts'));
  fs.mkdirSync(path.join(root, 'src-tauri'));
  for (const name of ['version.ps1', 'version-lock.cjs', 'build-lock.ps1']) {
    fs.copyFileSync(path.join(__dirname, '../scripts', name), path.join(root, 'scripts', name));
  }
  fs.writeFileSync(path.join(root, 'verapk.txt'), '0.1.0\n');
  fs.writeFileSync(path.join(root, 'package.json'), JSON.stringify({ version: '0.1.0' }));
  fs.writeFileSync(path.join(root, 'package-lock.json'), JSON.stringify({ version: '0.1.0', packages: { '': {version: '0.1.0'} } }));
  fs.writeFileSync(path.join(root, 'src-tauri/tauri.conf.json'), JSON.stringify({ version: '0.1.0', bundle: {android: {versionCode: 1000}} }));
  fs.writeFileSync(path.join(root, 'src-tauri/Cargo.toml'), '[package]\nname = "portal-sta-cloud"\nversion = "0.1.0"\n\n[dependencies.example]\nversion = "2"\n');
  fs.writeFileSync(path.join(root, 'src-tauri/Cargo.lock'), '[[package]]\nname = "portal-sta-cloud"\nversion = "0.1.0"\n\n[[package]]\nname = "example"\nversion = "2.0.0"\n');
  return root;
}
function change(root, value) {
  return spawnSync('powershell.exe', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', path.join(root, 'scripts/version.ps1'), '-Version', value], {encoding: 'utf8'});
}
test('version updates Android metadata and lockfiles while preserving dependency versions', t => {
  const root = fixture(t);
  const result = change(root, '1.2.3');
  assert.equal(result.status, 0, result.stdout + result.stderr);
  const read = name => fs.readFileSync(path.join(root, name), 'utf8');
  assert.equal(read('verapk.txt').trim(), '1.2.3');
  assert.equal(JSON.parse(read('package.json')).version, '1.2.3');
  assert.equal(JSON.parse(read('package-lock.json')).packages[''].version, '1.2.3');
  assert.equal(JSON.parse(read('src-tauri/tauri.conf.json')).bundle.android.versionCode, 1002003);
  assert.match(read('src-tauri/Cargo.toml'), /version = "1.2.3"/);
  assert.match(read('src-tauri/Cargo.toml'), /\[dependencies.example\]\nversion = "2"/);
  assert.match(read('src-tauri/Cargo.lock'), /name = "portal-sta-cloud"\nversion = "1.2.3"/);
  assert.match(read('src-tauri/Cargo.lock'), /name = "example"\nversion = "2.0.0"/);
});
test('invalid or incomplete version changes leave metadata untouched', t => {
  const root = fixture(t);
  const before = fs.readFileSync(path.join(root, 'package.json'), 'utf8');
  for (const invalid of ['0.0.0', '01.2.3', '1000.0.0', '1.0.0-beta']) {
    assert.notEqual(change(root, invalid).status, 0);
    assert.equal(fs.readFileSync(path.join(root, 'package.json'), 'utf8'), before);
  }
  fs.writeFileSync(path.join(root, 'src-tauri/tauri.conf.json'), 'invalid json');
  assert.notEqual(change(root, '1.2.3').status, 0);
  assert.equal(fs.readFileSync(path.join(root, 'package.json'), 'utf8'), before);
  assert.equal(fs.readFileSync(path.join(root, 'verapk.txt'), 'utf8'), '0.1.0\n');
});
