// Controller input. Turns whatever the browser reports into two sticks and a set of named buttons.
// Nothing here knows about the game: main.js decides what each button does.

// Browser "standard" layout, named for a PlayStation pad.
const STANDARD = ['cross', 'circle', 'square', 'triangle', 'l1', 'r1', 'l2', 'r2', 'create', 'options', 'l3', 'r3', 'up', 'down', 'left', 'right', 'ps', 'touchpad'];
// Some browsers hand over a Sony pad unmapped: different button order, right stick on axes 2 and 5, d-pad as a hat on axis 9.
const RAW_SONY = ['square', 'cross', 'circle', 'triangle', 'l1', 'r1', 'l2', 'r2', 'create', 'options', 'l3', 'r3', 'ps', 'touchpad'];

// Radial deadzone, rescaled so movement ramps from zero at its edge, then a curve for fine aim near the centre.
export function stick(x, y, dead = .15, curve = 1) {
  x = Number.isFinite(x) ? x : 0; y = Number.isFinite(y) ? y : 0;
  const m = Math.hypot(x, y); if (m <= dead) return { x: 0, y: 0 };
  const k = Math.pow(Math.min(1, (m - dead) / (1 - dead)), curve) / m;
  return { x: x * k, y: y * k };
}

export function readPad(gp, prev = {}) {
  const raw = gp.mapping !== 'standard' && /054c|sony|dualsense|dualshock|wireless controller/i.test(gp.id || '') && gp.axes.length >= 6;
  const names = raw ? RAW_SONY : STANDARD, down = {};
  names.forEach((n, i) => {
    const b = gp.buttons[i]; if (!b) return;
    // triggers are analogue: press past 40%, let go below 25%, so a resting finger does not bite
    down[n] = n === 'l2' || n === 'r2' ? b.value > (prev[n] ? .25 : .4) : !!b.pressed;
  });
  if (raw && gp.axes.length > 9 && Math.abs(gp.axes[9]) <= 1.01) { // hat: -1 is up, then clockwise in steps of 2/7
    const h = Math.round((gp.axes[9] + 1) * 3.5);
    down.up = h === 7 || h === 0 || h === 1; down.right = h >= 1 && h <= 3; down.down = h >= 3 && h <= 5; down.left = h >= 5 && h <= 7;
  }
  return { down, left: stick(gp.axes[0], gp.axes[1], .15, 1.2), right: raw ? stick(gp.axes[2], gp.axes[5], .12, 1.7) : stick(gp.axes[2], gp.axes[3], .12, 1.7) };
}

// All connected pads, or { blocked: true } when the page around the game does not allow controllers.
export function listPads() {
  try {
    if (!navigator.getGamepads) return { blocked: true, pads: [] };
    const pol = document.permissionsPolicy || document.featurePolicy;
    if (pol && pol.allowsFeature && pol.features && pol.features().includes('gamepad') && !pol.allowsFeature('gamepad')) return { blocked: true, pads: [] };
    return { blocked: false, pads: [...navigator.getGamepads()].filter(g => g && g.connected) };
  } catch (_) { return { blocked: true, pads: [] }; }
}
