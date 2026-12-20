// Controller mapping check: deadzone, trigger hysteresis, standard and unmapped Sony layouts.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const { stick, readPad } = await import('data:text/javascript,' + encodeURIComponent(readFileSync(new URL('../js/gamepad.js', import.meta.url), 'utf8')));
const near = (a, b) => assert.ok(Math.abs(a - b) < 1e-6, `${a} != ${b}`);
near(stick(.1, .1).x, 0); near(stick(1, 0).x, 1); near(stick(NaN, 0).x, 0);
const dg = stick(1, 1); near(Math.hypot(dg.x, dg.y), 1); near(dg.x, dg.y);
const btn = (n, on = {}) => Array.from({ length: n }, (_, i) => ({ pressed: (on[i] || 0) > .1, value: on[i] || 0 }));
const std = on => ({ id: 'DualSense Wireless Controller (STANDARD GAMEPAD Vendor: 054c Product: 0ce6)', mapping: 'standard', axes: [0, -1, 1, 0], buttons: btn(18, on) });
['cross', 'circle', 'square', 'triangle', 'l1', 'r1', 'l2', 'r2', 'create', 'options', 'l3', 'r3', 'up', 'down', 'left', 'right', 'ps', 'touchpad']
  .forEach((n, i) => { const d = readPad(std({ [i]: 1 })).down; assert.deepEqual(Object.keys(d).filter(k => d[k]), [n]); });
assert.equal(readPad(std({ 7: .3 })).down.r2, false); assert.equal(readPad(std({ 7: .3 }), { r2: true }).down.r2, true); assert.equal(readPad(std({ 7: .2 }), { r2: true }).down.r2, false);
near(readPad(std()).left.y, -1); near(readPad(std()).right.x, 1);
const raw = (on, hat) => ({ id: '54c-ce6-DualSense Wireless Controller 054c', mapping: '', axes: [0, 0, 1, -1, -1, 0, 0, 0, 0, hat], buttons: btn(14, on) });
assert.equal(readPad(raw({ 1: 1 }, 3.29)).down.cross, true); assert.equal(readPad(raw({}, 3.29)).down.up, undefined);
assert.equal(readPad(raw({}, -1)).down.up, true); assert.equal(readPad(raw({}, 1 / 7)).down.down, true); near(readPad(raw({}, 3.29)).right.x, 1);
console.log('controller mapping: all checks passed');
