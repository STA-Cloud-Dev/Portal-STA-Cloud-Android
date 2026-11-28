const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const { spawn, spawnSync } = require('node:child_process');
const { setTimeout: delay } = require('node:timers/promises');
const javaHome = process.env.JAVA_HOME;
const available = javaHome && fs.existsSync(path.join(javaHome, 'bin/jcmd.exe'));

test('cleanup stops only build daemons using this workspace helper JAR; preview changes nothing',
  { skip: !available }, async t => {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'portal-daemon-test-'));
  const processes = [];
  t.after(async () => {
    for (const child of processes) {
      if (child.exitCode === null) {
        const closed = new Promise(resolve => child.once('exit', resolve));
        child.kill();
        await closed;
      }
    }
    assert.ok(path.resolve(root).startsWith(path.resolve(os.tmpdir()) + path.sep));
    fs.rmSync(root, {recursive: true, force: true});
  });
  const classes = path.join(root, 'classes');
  fs.mkdirSync(classes);
  const daemonSource = path.join(root, 'GradleDaemon.java');
  const otherSource = path.join(root, 'KeepAlive.java');
  fs.writeFileSync(daemonSource, 'package org.gradle.launcher.daemon.bootstrap; public class GradleDaemon { public static void main(String[] args) throws Exception { Thread.sleep(120000); } }');
  fs.writeFileSync(otherSource, 'public class KeepAlive { public static void main(String[] args) throws Exception { Thread.sleep(120000); } }');
  const javac = spawnSync(path.join(javaHome, 'bin/javac.exe'), ['-d', classes, daemonSource, otherSource], {encoding: 'utf8', windowsHide: true});
  assert.equal(javac.status, 0, javac.stderr);
  const workspace = path.join(root, 'workspace');
  const foreign = path.join(root, 'workspace-other');
  const jars = [workspace, foreign].map(base => {
    const file = path.join(base, '.tools/java-pipe/hash/sta-tcp-pipes.jar');
    fs.mkdirSync(path.dirname(file), {recursive: true});
    const jar = spawnSync(path.join(javaHome, 'bin/jar.exe'), ['--create', '--file', file, '-C', classes, '.'], {encoding: 'utf8', windowsHide: true});
    assert.equal(jar.status, 0, jar.stderr);
    return file;
  });
  for (const [jar, main] of [[jars[0], 'org.gradle.launcher.daemon.bootstrap.GradleDaemon'],
    [jars[1], 'org.gradle.launcher.daemon.bootstrap.GradleDaemon'], [jars[0], 'KeepAlive']]) {
    processes.push(spawn(path.join(javaHome, 'bin/java.exe'), ['-Xbootclasspath/a:' + jar, '-cp', classes, main], {stdio: 'ignore', windowsHide: true}));
  }
  await delay(700);
  const helper = path.resolve(__dirname, '../scripts/stop-build-daemons.ps1').replaceAll("'", "''");
  const escapedRoot = workspace.replaceAll("'", "''");
  function stop(preview) {
    return spawnSync('powershell.exe', ['-NoProfile', '-Command',
      "$ErrorActionPreference='Stop'; . '" + helper + "'; Stop-PortalBuildDaemons -Root '" + escapedRoot + "'" + (preview ? ' -WhatIf' : '')],
      {encoding: 'utf8', windowsHide: true});
  }
  const preview = stop(true);
  assert.equal(preview.status, 0, preview.stdout + preview.stderr);
  if (!preview.stdout) {
    const diagnostic = spawnSync(path.join(javaHome, 'bin/jcmd.exe'), [String(processes[0].pid), 'VM.command_line'], {encoding: 'utf8', windowsHide: true});
    assert.fail('Workspace: ' + workspace + '\n' + diagnostic.stdout + diagnostic.stderr);
  }
  assert.match(preview.stdout, new RegExp('Would stop Portal build daemon PID ' + processes[0].pid));
  assert.ok(!preview.stdout.includes(String(processes[1].pid)));
  assert.ok(!preview.stdout.includes(String(processes[2].pid)));
  assert.ok(processes.every(child => child.exitCode === null));
  const result = stop(false);
  assert.equal(result.status, 0, result.stdout + result.stderr);
  await delay(300);
  assert.notEqual(processes[0].exitCode, null, 'matching daemon should stop');
  assert.equal(processes[1].exitCode, null, 'another workspace must stay running');
  assert.equal(processes[2].exitCode, null, 'an ordinary Java app must stay running');
});
