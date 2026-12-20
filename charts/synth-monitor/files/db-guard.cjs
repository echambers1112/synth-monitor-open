// Runs as an init container, before the monitor opens its database.
//
// 1. Rollback: when RESTORE_FROM names a file under <data>/backups that has
//    not been restored yet, the current database is set aside as a backup
//    and the named copy put in its place. Applied once: a marker records it,
//    so a later restart does not restore again.
// 2. Upgrade: when the image differs from the one that last ran on this
//    volume, the database is copied with VACUUM INTO (a consistent copy of a
//    WAL database) before the new image migrates it. The newest BACKUP_KEEP
//    copies are kept.
//
// It changes nothing else, and an empty volume (first install) is left alone.
'use strict';
const fs = require('node:fs');
const path = require('node:path');
// APP_DIR lets the unit test run it against the repository's own modules.
const Database = require('node:module').createRequire(`${process.env.APP_DIR || '/app'}/package.json`)('better-sqlite3');

const dbPath = process.env.DB_PATH || '/data/synth-monitor.db';
const dir = path.join(path.dirname(dbPath), 'backups');
const image = process.env.SYNTH_IMAGE || 'unknown';
const keep = Math.max(1, Number(process.env.BACKUP_KEEP || 2));
const enabled = process.env.BACKUP_ENABLED !== 'false';
const restoreFrom = (process.env.RESTORE_FROM || '').trim();
const imageMarker = path.join(dir, '.last-image');
const restoreMarker = path.join(dir, '.restored');

const stamp = () => new Date().toISOString().replace(/[-:]/g, '').replace(/\..*$/, 'Z');
const short = s => s.replace(/^.*[/]/, '');
const slug = s => s.replace(/[^A-Za-z0-9._-]+/g, '_').slice(0, 80);
const read = p => (fs.existsSync(p) ? fs.readFileSync(p, 'utf8').trim() : '');
const log = m => console.log(`[db-guard] ${m}`);

function schemaOf(file) {
  const db = new Database(file, { readonly: true, fileMustExist: true });
  try { return db.prepare('SELECT version FROM schema_version').get()?.version ?? 'none'; }
  finally { db.close(); }
}

function copyOut(label) {
  const target = path.join(dir, `${stamp()}-${slug(label)}.db`);
  const db = new Database(dbPath, { fileMustExist: true });
  try { db.prepare('VACUUM INTO ?').run(target); } finally { db.close(); }
  fs.chmodSync(target, 0o600);
  log(`copied the database (schema ${schemaOf(target)}) to backups/${path.basename(target)}`);
}

function prune() {
  const copies = fs.readdirSync(dir).filter(f => f.endsWith('.db')).sort();
  for (const f of copies.slice(0, Math.max(0, copies.length - keep))) {
    if (f === restoreFrom) continue; // never delete the copy a rollback names
    fs.rmSync(path.join(dir, f));
    log(`removed old backup ${f}`);
  }
}

fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
const exists = fs.existsSync(dbPath);

if (restoreFrom && read(restoreMarker) !== restoreFrom) {
  const source = path.join(dir, path.basename(restoreFrom));
  if (!fs.existsSync(source)) {
    console.error(`[db-guard] controlPlane.restoreFrom names backups/${restoreFrom}, which does not exist. Present: ${fs.readdirSync(dir).filter(f => f.endsWith('.db')).join(', ') || 'none'}`);
    process.exit(1);
  }
  if (exists) copyOut(`before-restore-of-${restoreFrom}`);
  for (const suffix of ['-wal', '-shm']) fs.rmSync(dbPath + suffix, { force: true });
  fs.copyFileSync(source, dbPath + '.restoring');
  fs.renameSync(dbPath + '.restoring', dbPath);
  fs.writeFileSync(restoreMarker, restoreFrom);
  fs.writeFileSync(imageMarker, image);
  log(`restored backups/${restoreFrom} (schema ${schemaOf(dbPath)}) for ${image}`);
  prune();
  process.exit(0);
}

const last = read(imageMarker);
if (exists && enabled && last !== image) {
  copyOut(last ? `${short(last)}-before-${short(image)}` : `before-${short(image)}`);
  prune();
} else if (!exists) {
  log('no database yet (first start); nothing to copy');
} else {
  log(`image unchanged (${image}); no copy needed`);
}
fs.writeFileSync(imageMarker, image);
