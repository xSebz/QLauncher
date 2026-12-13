const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const path = require('node:path');
const src = fs.readFileSync(path.join(__dirname, '..', 'tile.js'), 'utf8').replace(/^\.pragma.*$/m, '');
const m = { exports: {} };
new Function('module', src)(m);
const { predict } = m.exports;

const mon = { name: 'A', x: 0, y: 0, width: 1920, height: 1080, scale: 1, transform: 0, reserved: [0, 58, 0, 0], activeWorkspace: { id: 1 } };
const win = (at, size, o) => Object.assign({ at, size, workspace: { id: 1 }, floating: false, focusHistoryID: 0 }, o);

test('escritorio vacio: toda el area util, con reserva y gaps de la regla', () => {
  const r = predict({ m: [mon], c: [], r: [{ workspaceString: 'm[A]', gapsOut: [7, 7, 89, 7] }] }, 'A');
  assert.deepStrictEqual(r, { x: 7, y: 65, w: 1906, h: 926 });
});
test('ventana ancha: se parte de lado, segun el cursor', () => {
  const c = [win([7, 65], [1906, 926])];
  assert.strictEqual(predict({ m: [mon], c, p: { x: 1500, y: 300 } }, 'A').x, 967);
  assert.strictEqual(predict({ m: [mon], c, p: { x: 100, y: 300 } }, 'A').x, 7);
});
test('monitor girado y ventana alta: se parte arriba/abajo; ignora flotantes', () => {
  const v = Object.assign({}, mon, { x: 1920, transform: 3, reserved: [0, 0, 0, 0] });
  const c = [win([1929, 9], [1062, 1902]), win([0, 0], [50, 50], { floating: true, focusHistoryID: -1 })];
  assert.deepStrictEqual(predict({ m: [v], c, p: { x: 2000, y: 1500 } }, 'A'), { x: 1929, y: 967, w: 1062, h: 944 });
});
test('monitor desconocido', () => assert.strictEqual(predict({ m: [] }, 'A'), null));
