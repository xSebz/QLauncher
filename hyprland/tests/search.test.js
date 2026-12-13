const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const path = require('node:path');
// search.js empieza con ".pragma library" (QML); se quita la línea para Node.
const src = fs.readFileSync(path.join(__dirname, '..', 'search.js'), 'utf8').replace(/^\.pragma.*$/m, '');
const m = { exports: {} };
new Function('module', src)(m);
const { rank, parseWofiCache } = m.exports;

const app = (id, name, extra) => Object.assign({ id, name }, extra);
const ids = (apps, q, counts) => rank(apps, q, counts).map((a) => a.id);

test('query vacía o espacios: todas, por usos y luego nombre', () => {
  const apps = [app('c', 'Cava'), app('b', 'brave'), app('a', 'Ark'), app('z', 'Zoom')];
  assert.deepStrictEqual(ids(apps, '', { z: 3, c: 1 }), ['z', 'c', 'a', 'b']);
  assert.deepStrictEqual(ids(apps, '   ', {}), ['a', 'b', 'c', 'z']);
  assert.deepStrictEqual(ids(apps, undefined), ['a', 'b', 'c', 'z']);
});
test('exacto > prefijo > inicio de palabra > subcadena > subsecuencia', () => {
  const apps = [
    app('sub', 'Coda Extra'), app('mid', 'Vscode'), app('word', 'Visual Code'),
    app('pre', 'Codeblocks'), app('exact', 'Code'), app('seq', 'Cool Demo Editor'),
  ];
  assert.deepStrictEqual(ids(apps, 'code'), ['exact', 'pre', 'word', 'mid', 'sub', 'seq']);
});
test('nombre antes que genericName/keywords/id; comment al final', () => {
  const apps = [
    app('com', 'A', { comment: 'un editor' }), app('gen', 'B', { genericName: 'Editor' }),
    app('key', 'C', { keywords: ['editor'] }), app('x.editor', 'D'), app('n', 'Super Editor'),
  ];
  assert.deepStrictEqual(ids(apps, 'editor'), ['n', 'gen', 'key', 'x.editor', 'com']);
});
test('el prefijo org./com./io./net. del id no cuenta', () => {
  const apps = [app('org.kde.ark', 'Ark'), app('com.microsoft.VSCode', 'Editor')];
  assert.deepStrictEqual(ids(apps, 'org'), []);
  assert.deepStrictEqual(ids(apps, 'com'), []);
  assert.deepStrictEqual(ids(apps, 'microsoft'), ['com.microsoft.VSCode']);
});
test('sin distinguir mayúsculas ni tildes, en ambos sentidos', () => {
  const apps = [app('a', 'Configuración'), app('b', 'Camara', { genericName: 'Cámara web' })];
  assert.deepStrictEqual(ids(apps, 'CONFIGURACION'), ['a']);
  assert.deepStrictEqual(ids(apps, 'cámara'), ['b']);
});
test('usos desempatan dentro de la clase, no entre clases', () => {
  const apps = [app('a', 'Steam'), app('b', 'Stremio'), app('c', 'Mistral')];
  assert.deepStrictEqual(ids(apps, 'st', { b: 5, c: 999 }), ['b', 'a', 'c']);
});
test('desempate alfabético estable, independiente del orden de entrada', () => {
  const apps = [app('k2', 'Kitty'), app('k1', 'Kitty'), app('ka', 'Kate')];
  assert.deepStrictEqual(ids(apps, 'k'), ['ka', 'k1', 'k2']);
  assert.deepStrictEqual(ids(apps.slice().reverse(), 'k'), ['ka', 'k1', 'k2']);
});
test('subsecuencia: abreviaturas y erratas en el nombre', () => {
  const apps = [app('f', 'Firefox'), app('v', 'Visual Studio Code'), app('w', 'LibreOffice Writer')];
  assert.deepStrictEqual(ids(apps, 'frfx'), ['f']);
  assert.deepStrictEqual(ids(apps, 'firfox'), ['f']);
  assert.deepStrictEqual(ids(apps, 'vsc'), ['v']);
  assert.deepStrictEqual(ids(apps, 'vs code'), ['v']);
  assert.deepStrictEqual(ids(apps, 'libre writer'), ['w']);
});
test('subsecuencia: sin basura', () => {
  const apps = [app('a', 'Advanced Network Configuration'), app('b', 'Qt V4L2 video capture utility')];
  assert.deepStrictEqual(ids(apps, 'discord'), []);
  assert.deepStrictEqual(ids(apps, 'dnet'), []); // no empieza en inicio de palabra
  assert.deepStrictEqual(ids(apps, 'anetcapture'), []);
  assert.deepStrictEqual(ids(apps, 'aaoi'), []); // demasiados saltos
});
test('subsecuencia solo en el nombre', () => {
  const apps = [app('a.firefox', 'X', { genericName: 'Firefox', keywords: ['firefox'], comment: 'firefox' })];
  assert.deepStrictEqual(ids(apps, 'frfx'), []);
});
test('campos ausentes, keywords tipo lista, sin mutar, mismos objetos', () => {
  const a = Object.freeze({ id: 'a', name: 'Ark', keywords: { length: 1, 0: 'zip' } });
  const b = Object.freeze({ id: 'b', name: undefined, genericName: undefined, comment: null });
  const apps = Object.freeze([b, a]);
  const r = rank(apps, 'zip', undefined);
  assert.notStrictEqual(r, apps);
  assert.strictEqual(r.length, 1);
  assert.strictEqual(r[0], a);
  assert.deepStrictEqual(rank(apps, ''), [b, a]);
  assert.deepStrictEqual(rank(undefined, 'x'), []);
});
test('parseWofiCache', () => {
  const txt = '19 /usr/share/applications/brave-browser.desktop\r\n3 /home/x/.local/share/applications/depth studio.desktop\n' +
    '2 /usr/share/applications/org.freedesktop.Piper.desktop\n1 /a/steam.desktop\n4 /b/steam.desktop\nbasura\n5 /bin/ls\n\n';
  assert.deepStrictEqual(parseWofiCache(txt), {
    'brave-browser': 19, 'depth studio': 3, 'org.freedesktop.Piper': 2, steam: 5,
  });
  assert.deepStrictEqual(parseWofiCache(''), {});
  assert.deepStrictEqual(parseWofiCache(undefined), {});
});

test('highlight: tramo, tildes, subsecuencia, escape y sin coincidencia', () => {
  const h = (n, q) => m.exports.highlight(n, q, 'g');
  assert.strictEqual(h('Spotify', 'spo'), '<font color="g">Spo</font>tify');
  assert.strictEqual(h('Cámara', 'cama'), '<font color="g">Cáma</font>ra');
  assert.strictEqual(h('Firefox', 'ff'), '<font color="g">F</font>ire<font color="g">f</font>ox');
  assert.strictEqual(h('A&B <x>', ''), 'A&amp;B &lt;x&gt;');
  assert.strictEqual(h('Steam', 'zzz'), 'Steam');
});
