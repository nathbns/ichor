// Ichor's site. The vials, the chart and the colours are those of the app, written again from
// app/vial.blood, app/letters.blood, app/curve.blood, app/liquid.blood and mac/icon.m.
"use strict";

const $ = (s) => document.querySelector(s);
const root = document.documentElement;
const light = matchMedia("(prefers-color-scheme: light)");
const calm = matchMedia("(prefers-reduced-motion: reduce)");
const clamp = (n, low, high) => Math.min(Math.max(n, low), high);

// --- Colours --------------------------------------------------------------------------------------

const TINTS = [
    ["potion", "Potion", 0x4fd12b],
    ["blood", "Blood", 0xdc1f3a],
    ["absinthe", "Absinthe", 0xb6dc1c],
    ["mint", "Mint", 0x2fd3a7],
    ["lagoon", "Lagoon", 0x2ba8f0],
    ["elixir", "Elixir", 0x9a5bf5],
    ["philtre", "Philtre", 0xf05bb5],
];
let tint = TINTS[0];

const parts = (rgb) => [(rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255];
const linear = (p) => (p / 255 <= 0.04045 ? p / 255 / 12.92 : ((p / 255 + 0.055) / 1.055) ** 2.4);
const partOf = (l) => Math.floor((clamp(l, 0, 1) <= 0.0031308 ? clamp(l, 0, 1) * 12.92 : 1.055 * clamp(l, 0, 1) ** (1 / 2.4) - 0.055) * 255 + 0.5);
const lightOf = (rgb) => { const [r, g, b] = parts(rgb).map(linear); return r * 0.2126 + g * 0.7152 + b * 0.0722; };
const vivid = (rgb) => lightOf(rgb) / Math.max(...parts(rgb).map(linear));
const css = (rgb) => "#" + rgb.toString(16).padStart(6, "0");
const mix = (a, b, k) => { const p = parts(a), q = parts(b); return p.reduce((all, n, i) => (all << 8) | Math.round(n + (q[i] - n) * k), 0); };

/** The same hue, exactly as bright as `goal`. */
function shade(rgb, goal) {
    const is = lightOf(rgb), all = parts(rgb).map(linear);
    const k = Math.min(goal / is, 1 / Math.max(...all));
    const white = is * k >= 0.9999 ? 0 : Math.max((goal - is * k) / (1 - is * k), 0);
    return all.reduce((sum, n) => (sum << 8) | partOf(n * k * (1 - white) + white), 0);
}

function liquidOf(rgb, dark) {
    const top = dark ? clamp(vivid(rgb), 0.3, 0.64) : clamp(vivid(rgb), 0.27, 0.52);
    return [shade(rgb, top * 0.4), shade(rgb, top)];
}

/** Top, bottom and surface of the liquid of the icon. `written` when a number is on it. */
function iconLiquid(rgb, dark, written) {
    const top = dark ? clamp(vivid(rgb), 0.27, 0.33) : clamp(vivid(rgb), 0.3, 0.62);
    const all = dark ? [top, top * 0.35, top * 1.88] : [top, top * 0.71, top * 0.45];
    return all.map((l) => css(shade(rgb, !written ? l : dark ? Math.min(l, 0.19) : Math.max(l, 0.23))));
}

/** What each matter of a drawing looks like, for a full vial, a low one and an empty one. */
let inks = [];
function mixInks() {
    const dark = !light.matches;
    const pairs = [liquidOf(tint[2], dark), dark ? [0xe57f1c, 0xffcb70] : [0xdb7410, 0xf8b34a], dark ? [0xdb3f46, 0xff8d84] : [0xcc2f37, 0xf26f68]];
    const ink = dark ? "243,246,245" : "16,26,24";
    inks = pairs.map(([deep, top]) => ({
        haze: `rgba(${ink},${dark ? 0.2 : 0.2})`, glass: `rgba(${ink},${dark ? 0.42 : 0.36})`, edge: `rgba(${ink},${dark ? 0.7 : 0.6})`,
        rubber: dark ? "#6b7476" : "#4a5456", steel: dark ? "#9aa4a5" : "#6d7879", shine: dark ? "#f2f7f6" : "#2a3334",
        mark: dark ? "#f3f6f5" : "#101a18", light: deep, top: css(top), line: css(dark ? top : mix(deep, top, 0.25)),
        deep: css(mix(deep, dark ? 0x0c1211 : 0xffffff, dark ? 0.3 : 0.25)), dim: css(dark ? mix(deep, top, 0.2) : deep),
        mid: css(mix(deep, top, dark ? 0.62 : 0.35)), bright: css(dark ? top : mix(deep, top, 0.55)), foam: css(dark ? mix(top, 0xffffff, 0.6) : deep),
    }));
    const [deep, top] = pairs[0];
    const icon = iconLiquid(tint[2], dark);
    const set = { "--word": css(dark ? top : shade(tint[2], 0.12)), "--deep": css(dark ? deep : shade(tint[2], 0.12)), "--icon-top": icon[0], "--icon-deep": icon[1], "--icon-line": icon[2], "--fill": css(shade(tint[2], 0.16)), "--on": css(mix(deep, top, dark ? 0.5 : 0.25)) };
    for (const k in set) root.style.setProperty(k, set[k]);
}
const inkFor = (left) => inks[left < 10 ? 2 : left < 25 ? 1 : 0];

// --- Characters -----------------------------------------------------------------------------------

const RAMP = ".:;=+*#%@";
const band = (u, at, wide) => 1 / (1 + ((u - at) / wide) ** 4);
/** How bright the glass is across, from -1 to 1: two tall lights stand beside it. */
const lit = (u) => 0.18 + 0.75 * band(u, -0.5, 0.2) + 0.45 * band(u, 0.58, 0.14);
const tone = (b) => (b < 0.33 ? "deep" : b < 0.5 ? "dim" : b < 0.68 ? "mid" : "bright");
const ramp = (b) => RAMP[Math.floor(clamp(b * 9, 0, 8))];

/** A sheet of characters on a canvas. `cell(x, y)` answers [character, matter], or nothing. */
function paint(canvas, wide, high, size, ink, cell, behind) {
    const step = size * 0.6, line = size * 1.02, k = Math.min(devicePixelRatio || 1, 3);
    const w = Math.ceil(step * wide), h = Math.ceil(line * high + size * 0.2);
    if (canvas.width !== Math.round(w * k) || canvas.height !== Math.round(h * k)) {
        canvas.width = Math.round(w * k); canvas.height = Math.round(h * k);
        canvas.style.width = w + "px"; canvas.style.height = h + "px";
    }
    const c = canvas.getContext("2d");
    c.setTransform(k, 0, 0, k, 0, 0);
    c.clearRect(0, 0, w, h);
    if (behind) behind(c, step, line);
    c.font = `400 ${size}px "OpenMono Wide", Menlo, monospace`;
    c.textBaseline = "alphabetic";
    for (let y = 0; y < high; y++) {
        // Neighbours of the same colour go in one piece.
        let run = "", from = 0, made = "";
        const flush = () => { if (run && made) { c.fillStyle = ink[made]; c.fillText(run, from * step, y * line + size * 0.84); } };
        for (let x = 0; x < wide; x++) {
            const [mark, m] = cell(x, y) || [" ", ""];
            if (m !== made) { flush(); run = ""; from = x; made = m; }
            run += mark;
        }
        flush();
    }
}

/** The light that comes through a liquid, behind its characters. */
function glow(c, ink, x, y, w, h, r) {
    if (h <= 0) return;
    const [red, green, blue] = parts(ink.light), g = c.createLinearGradient(0, y, 0, y + h), dark = !light.matches;
    g.addColorStop(0, `rgba(${red},${green},${blue},${dark ? 0.4 : 0.24})`);
    g.addColorStop(1, `rgba(${red},${green},${blue},${dark ? 0.72 : 0.44})`);
    c.fillStyle = g;
    c.beginPath();
    c.roundRect(x, y, w, h, [0, 0, r, r]);
    c.fill();
}

/** One place of a vial of the panel, as app/vial.blood draws it. */
function vialCell(wide, high, level, t, mark) {
    const last = wide - 1, rows = high - 7;
    return (x, y) => {
        if (x >= wide) return x === wide && mark >= 0 && y === mark + 6 ? ["<", "mark"] : null;
        const u = (x * 2) / last - 1, side = x === 0 || x === last;
        if (y < 2) {
            if (x < 2 || x > last - 2) return y === 1 && (x === 1 || x === last - 1) ? [x === 1 ? "(" : ")", "rubber"] : null;
            if (y === 0 && (x === 2 || x === last - 2)) return null;
            return [lit(u) > 0.6 ? "%" : "#", lit(u) > 0.75 ? "steel" : "rubber"];
        }
        if (y < 4) {
            if (side) return null;
            const b = lit(u);
            return [y === 3 ? ramp(b * 0.5 + 0.35) : ramp(b * 0.8 + 0.1), b > 0.6 ? "shine" : b > 0.3 ? "steel" : "rubber"];
        }
        if (y === 4) return x === 3 || x === last - 3 ? ["|", "edge"] : x === 4 ? [":", "haze"] : null;
        if (y === 5) return x === 1 || x === last - 1 ? [".", "edge"] : x === 2 || x === last - 2 ? [":", "edge"] : x === 3 || x === last - 3 ? ["'", "edge"] : null;
        const row = y - 6;
        if (row === rows) return side ? [x === 0 ? "`" : "'", "edge"] : [x === 1 || x === last - 1 ? "=" : ramp(lit(u) * 0.4 + 0.5), level <= 0 ? "glass" : lit(u) > 0.5 ? "bright" : "mid"];
        if (side) return ["|", lit(u) > 0.2 ? "edge" : "glass"];
        const wave = Math.sin(u * 3.2 + t * 0.16) * 0.22, deep = row + 1 - (1 - level) * rows;
        if (deep + (level < 0.985 ? wave : 0) <= 0 || level <= 0) {
            for (let k = 1; k < 4; k++) if (x === last - 1 && row + 1 === Math.floor((rows * k + 2) / 4)) return ["+", "glass"];
            return x === 2 && row > 0 ? [":", "haze"] : x === last - 3 && row % 3 === 1 ? [".", "haze"] : null;
        }
        if (deep <= 1 && level < 0.985) return ["~", "foam"];
        for (let k = 0; k < 3; k++) {
            const turn = t * (0.035 + k * 0.017) + k * 5.3, up = turn % rows, col = 3 + ((k * 5 + Math.floor(turn / rows) * 3) % (last - 5));
            if (x === col && row === Math.floor(rows - 1 - up) && deep > 1.4) return [up > rows * 0.4 ? "o" : ".", "foam"];
        }
        const flow = Math.sin(u * 2.6 + t * 0.05 + Math.sin(row * 0.8 - t * 0.09) * 1.7);
        const b = lit(u) * 0.58 + 0.29 + flow * 0.12 + band((row + 1) / rows, 1.06, 0.14) * 0.2;
        return [ramp(b), tone(b)];
    };
}

// --- The icon of the menu bar ---------------------------------------------------------------------

const GLASS = "M5.5 5.5C5.5 8 .5 6.4 .5 9V17.5A3 3 0 0 0 3.5 20.5H13.5A3 3 0 0 0 16.5 17.5V9C16.5 6.4 11.5 8 11.5 5.5Z";
const FLASK = "M5.6 5.5C5.6 7.45 .5 6.2 .5 8.25V15.7A2.8 2.8 0 0 0 3.3 18.5H13.7A2.8 2.8 0 0 0 16.5 15.7V8.25C16.5 6.2 11.4 7.45 11.4 5.5Z";
const WARN = { full: null, low: ["#ff9230", "#ff9f0a"], dry: ["#ff4245", "#ff453a"] };
let icons = 0;

function icon(svg, left, height = left / 100, said = String(Math.round(left))) {
    if (!svg.firstChild) {
        const id = "i" + icons++;
        svg.setAttribute("viewBox", "0 0 17 22");
        svg.innerHTML = `<defs><clipPath id="${id}c"><path d="${FLASK}"/></clipPath><linearGradient id="${id}g" x1="0" x2="0" y1="0" y2="1"><stop/><stop offset="1"/></linearGradient></defs>
            <g clip-path="url(#${id}c)"><rect class="in" x="-4" width="25" fill="url(#${id}g)"/><rect class="line" x="-4" width="25" height="1"/></g>
            <path d="${FLASK}" fill="none" stroke-linejoin="round"/><rect class="cork" x="4.5" y="2.5" width="8" height="2" rx=".8"/><text x="8.5" text-anchor="middle" fill="currentColor"/>`;
    }
    const kind = left >= 25 ? "full" : left >= 10 ? "low" : "dry", warn = WARN[kind], dark = !light.matches;
    const [top, deep, line] = iconLiquid(warn ? parseInt(warn[0].slice(1), 16) : tint[2], dark, said !== "");
    const y = Math.min(18 - 11.5 * height, 17), stops = svg.querySelectorAll("stop");
    stops[0].setAttribute("stop-color", top); stops[1].setAttribute("stop-color", deep);
    const body = svg.querySelector(".in"), edge = svg.querySelector(".line");
    body.setAttribute("y", y); body.setAttribute("height", height > 0 ? 18.5 - y : 0);
    edge.setAttribute("y", y); edge.setAttribute("fill", height > 0 && !said ? line : "none");
    const rim = warn ? warn[1] : "currentColor";
    svg.querySelectorAll("path")[1].setAttribute("stroke", rim); svg.querySelector(".cork").setAttribute("fill", rim);
    const text = svg.querySelector("text"), long = said.length > 2;
    text.setAttribute("y", long ? 16.3 : 16.8);
    text.setAttribute("style", long ? "font:700 10.15px 'OpenMono Thin'" : "font:800 11.6px OpenMono");
    // The dot in the zero would fill it at this size.
    text.textContent = said.replaceAll("0", "O");
}

// --- The big vial: what is left of this page --------------------------------------------------------

const WIDE = 41, HIGH = 50, TOP = 16, ROWS = HIGH - TOP - 1, SIDE = 9;
// Where the glass is on each row of the shoulder.
const WALL = [8, 12, 15, 17, 19];
const big = {
    canvas: $("#vial"), shown: 0, goal: 1, held: 0, t: 0, size: 12, scale: 1,
    high: new Float32Array(WIDE), speed: new Float32Array(WIDE), bubbles: [],
};

function bigCell(level, t) {
    const last = WIDE - 1, mid = last / 2, at = Math.round((1 - level) * ROWS);
    const spots = new Map(big.bubbles.map((b) => [Math.round(b.x) + ":" + Math.round(b.y), b.up > 14 ? "O" : b.up > 6 ? "o" : "."]));
    const tag = "< " + Math.round(big.shown * 100) + "%";
    return (x, y) => {
        const row = y - TOP;
        if (x >= WIDE) {
            // The scale, and how much is left. Too small to be read, its words are under it.
            if (big.scale < 0.8) return null;
            const mark = clamp(at, 0, ROWS - 1), k = x - WIDE;
            if (row === mark) return tag[k] ? [tag[k], "mark"] : null;
            for (const n of [75, 50, 25]) if (row === Math.round(ROWS * (1 - n / 100)) && Math.abs(row - mark) > 1) return ("  " + n)[k] ? [("  " + n)[k], "glass"] : null;
            return null;
        }
        const u = (x - mid) / mid, d = Math.abs(x - mid), left = x < mid, b = lit(u * 1.15);
        if (y === 0) return d < 8 ? [b > 0.6 ? "%" : "#", b > 0.75 ? "steel" : "rubber"] : null;
        if (y < 5) return d < 9 ? [b > 0.75 ? "@" : b > 0.45 ? "%" : "#", b > 0.75 ? "steel" : "rubber"] : d === 9 ? [left ? "(" : ")", "rubber"] : null;
        if (y < 8) return d < 11 ? [y === 7 ? ramp(b * 0.5 + 0.35) : ramp(b * 0.85 + 0.12), b > 0.6 ? "shine" : b > 0.3 ? "steel" : "rubber"] : d === 11 ? [left ? "(" : ")", "steel"] : null;
        if (y < 11) return d === 8 ? ["|", "edge"] : left && d === 6 ? [":", "haze"] : null;
        if (y < TOP) {
            const from = WALL[y - 11], to = WALL[y - 10] ?? mid;
            if (d === from) return ["'", "edge"];
            if (d === to && y < TOP - 1) return [".", "edge"];
            if (d > from && d < to) return [":", "edge"];
            return left && d === from - 3 ? [":", "haze"] : null;
        }
        if (row === ROWS) return d === mid ? [left ? "`" : "'", "edge"] : [d > mid - 3 ? "=" : ramp(b * 0.4 + 0.5), level <= 0 ? "glass" : b > 0.5 ? "bright" : "mid"];
        if (d === mid) return ["|", b > 0.2 ? "edge" : "glass"];
        const wave = Math.sin(u * 4.4 + t * 0.16) * 0.2 + big.high[x], deep = row + 1 - (1 - level) * ROWS + wave;
        if (deep <= 0 || level <= 0) {
            if (x === last - 1 || x === last - 2) for (let k = 1; k < 8; k++) if (row === Math.round((ROWS * k) / 8) && (k % 2 === 0 || x === last - 1)) return ["+", "glass"];
            return x === 3 && row % 7 !== 0 ? [":", "haze"] : x === last - 6 && row % 4 === 1 ? [".", "haze"] : null;
        }
        if (deep <= 1) return ["~", "foam"];
        const spot = spots.get(x + ":" + row);
        if (spot && deep > 1.5) return [spot, "foam"];
        const flow = Math.sin(u * 4.6 + t * 0.05 + Math.sin(row * 0.36 - t * 0.09) * 1.9) * 0.75 + Math.sin(u * 9 - t * 0.07 + row * 0.22) * 0.35;
        const c = b * 0.56 + 0.29 + flow * 0.13 + band((row + 1) / ROWS, 1.03, 0.09) * 0.2;
        return [ramp(c), tone(c)];
    };
}

/** Makes the surface move: a push at one place. */
function push(x, much) { for (let i = 1; i < WIDE - 1; i++) big.speed[i] += much * Math.exp(-(((i - x) / 3.5) ** 2)); }

function flowBig(dt) {
    big.t += dt * 9;
    big.shown += (big.goal - big.shown) * (1 - Math.exp(-dt * 5));
    if (Math.abs(big.goal - big.shown) < 0.002) big.shown = big.goal;
    const { high, speed } = big;
    for (let n = 0; n < 3; n++) {
        let sum = 0;
        for (let i = 1; i < WIDE - 1; i++) {
            const l = high[i > 1 ? i - 1 : i], r = high[i < WIDE - 2 ? i + 1 : i];
            speed[i] = (speed[i] + (l + r - 2 * high[i]) * 0.3 - high[i] * 0.012) * 0.985;
        }
        for (let i = 1; i < WIDE - 1; i++) { high[i] = clamp(high[i] + speed[i], -5, 5); sum += high[i]; }
        for (let i = 1; i < WIDE - 1; i++) high[i] -= sum / (WIDE - 2);
    }
    for (const b of big.bubbles) { b.y -= dt * b.pace; b.up += dt * b.pace; b.x += Math.sin(b.y * 0.7 + b.pace) * 0.08; }
    big.bubbles = big.bubbles.filter((b) => b.y > (1 - big.shown) * ROWS + 1);
    if (big.bubbles.length < 9 && Math.random() < dt * 4) big.bubbles.push({ x: 4 + Math.random() * (WIDE - 9), y: ROWS - 1, up: 0, pace: 3 + Math.random() * 5 });
}

function drawBig() {
    const left = big.shown * 100, ink = inkFor(big.shown > 0 ? left : 0);
    // Full, it still shows its surface.
    const level = big.shown * 0.97;
    paint(big.canvas, WIDE + SIDE, HIGH, big.size, ink, bigCell(level, big.t), (c, step, line) => {
        if (level > 0) glow(c, ink, step * 0.6, line * (TOP + (1 - level) * ROWS + 0.5), step * (WIDE - 1.2), line * (level * ROWS + 0.25), step * 2.4);
    });
}

function sizeBig() {
    const small = innerWidth <= 860, column = big.canvas.closest("aside").clientWidth || 400;
    const tall = small ? Math.min(innerHeight * 0.62, 460) : innerHeight - 72 - 130;
    big.size = clamp(Math.min(tall / (HIGH * 1.02), column / ((WIDE + SIDE) * 0.6)), 4, 17);
    drawBig(); shrink();
}

/** Past the first screen it leaves room for the rest. */
function shrink() {
    const k = innerWidth > 1240 ? clamp(scrollY / ($(".hero").offsetHeight * 0.8), 0, 1) : 0, ease = k * k * (3 - 2 * k);
    big.scale = 1 - 0.42 * ease;
    const w = big.canvas.offsetWidth, h = big.canvas.offsetHeight, glass = WIDE / (WIDE + SIDE) / 2;
    big.canvas.style.transform = big.scale < 1 ? `scale(${big.scale.toFixed(4)})` : "";
    // Its words stay under the middle of the glass.
    $("#left").style.transform = `translate(${((0.5 - (1 - glass) * big.scale) * w).toFixed(1)}px, ${((-h * (1 - big.scale)) / 2).toFixed(1)}px)`;
}

const VERDICTS = [
    [25, "{} of this page is left.", "It empties as you scroll."],
    [10, "Little is left, but it will last.", "{} of this page is left."],
    [0.5, "Almost empty.", "{} of this page is left."],
    [-1, "Empty.", "It starts again at the top."],
];
let told = "";
function tell() {
    const left = big.goal * 100, n = Math.round(left) + "%";
    const [low, title, under] = VERDICTS.find(([least]) => left >= least);
    const now = [title, under].map((s) => s.replace("{}", n));
    if (told === now.join()) return;
    told = now.join();
    $("#left b").textContent = now[0]; $("#left span").textContent = now[1];
    $("#left").classList.toggle("bad", low < 25);
}

function scrolled() {
    const all = root.scrollHeight - innerHeight, before = big.goal;
    shrink();
    if (big.held) return;
    big.goal = all > 0 ? clamp(1 - scrollY / all, 0, 1) : 1;
    if (big.goal < 0.004) big.goal = 0;
    const moved = clamp((before - big.goal) * 14, -1.2, 1.2);
    if (!calm.matches && Math.abs(moved) > 0.004) push(2 + Math.random() * (WIDE - 4), moved * 0.5);
    tell();
}

// --- What you can try --------------------------------------------------------------------------------

/** A row of words, one of them underlined. Answers what underlines another. */
function tabsIn(box, names, pick) {
    const all = names.map((name, i) => el("button", { type: "button", onclick: () => { mark(i); pick(i); } }, name));
    const mark = (at) => all.forEach((b, i) => b.setAttribute("aria-pressed", i === at));
    box.replaceChildren(...all); mark(0);
    return mark;
}

// The menu bar. It warns as the app does: once when little is left, then once it is back.
const desk = { left: 64, beside: 0, told: false, timer: 0 };
function drawDesk() {
    const { left, beside } = desk, box = $("#level");
    icon($("#bar-icon"), left, left / 100, [String(left), "2h", ""][beside]);
    box.style.setProperty("--at", left / 100); box.style.setProperty("--one", inkFor(left).line);
    box.setAttribute("aria-valuetext", left + "% left");
}
function notify(title, body) {
    const box = $("#banner");
    box.replaceChildren(el("img", { src: "icon.png", alt: "" }), el("span", {}, el("b", {}, title), body));
    box.classList.add("on"); clearTimeout(desk.timer);
    desk.timer = setTimeout(() => box.classList.remove("on"), 6000);
}
$("#level").oninput = (e) => {
    const left = (desk.left = Number(e.target.value));
    if (!desk.told && left <= 10) { desk.told = true; notify(left ? `Claude: ${left}% left` : "Claude is empty", "Session. Resets in 2h 34m"); }
    else if (desk.told && left > 50) { desk.told = false; notify("Claude is back", `Session: ${left}%`); }
    drawDesk();
};

// A week, and a dot to put anywhere in it.
const START = Date.UTC(2026, 11, 23, 12) / 1000, PACES = [[0.565, 39], [0.5, 50], [0.62, 80]];
const pace = { x: PACES[0][0], left: PACES[0][1], wide: 0 };
const HIGH_PLOT = 238;
/** What was left there: by day it goes down, by night it rests. */
function wasLeft(at) {
    const k = at / pace.x, turns = Math.max(Math.round(pace.x * 7), 1) * 2 * Math.PI;
    return 100 - (100 - pace.left) * (k - (Math.sin(k * turns) / turns) * 0.85);
}
function drawPace() {
    const box = $("#pace"), W = box.clientWidth - 44, H = HIGH_PLOT, now = START + pace.x * WEEK, ink = inkFor(pace.left);
    if (W <= 0) return;
    const l = { left: pace.left, resets: START + WEEK - now, long: WEEK }, dry = dryIn(l), used = 100 - pace.left;
    const x = (k) => (k * W).toFixed(1), y = (n) => (10 + (1 - n / 100) * H).toFixed(1), line = [];
    for (let i = 0; i <= 90; i++) line.push(`${x((i / 90) * pace.x)} ${y(wasLeft((i / 90) * pace.x))}`);
    const end = dry ? [pace.x + dry / WEEK, 0] : [1, Math.max(100 - used / pace.x, 0)], colour = dry ? "var(--alarm)" : ink.line;
    const at = pace.x * W, said = when(START + WEEK, now), svg = box.querySelector("svg");
    svg.setAttribute("viewBox", `0 0 ${W + 44} ${H + 40}`); svg.setAttribute("height", H + 40);
    svg.innerHTML = `${[100, 50, 0].map((n) => `<path class="grid" d="M0 ${y(n)}H${W}"/><text x="${W + 44}" y="${Number(y(n)) + 4}" text-anchor="end">${n}</text>`).join("")}
        <path class="even" d="M0 ${y(100)}L${W} ${y(0)}"/><path d="M${x(pace.x)} ${y(pace.left)}L${x(end[0])} ${y(end[1])}" stroke="${colour}" stroke-width="2.5" ${dry ? "" : 'opacity=".55"'}/>
        <path d="M${line.join("L")}" stroke="${ink.line}" stroke-width="3"/>${dry ? `<circle cx="${x(end[0])}" cy="${y(0)}" r="4.5" fill="var(--alarm)"/>` : ""}
        <text x="0" y="${H + 34}">Wed, Dec 23</text>${at > 130 && at < W - 120 ? `<text class="now" x="${x(pace.x)}" y="${H + 34}" text-anchor="middle">now</text>` : ""}<text x="${W}" y="${H + 34}" text-anchor="end">${said}</text>
        <g class="dot" tabindex="0" role="slider" aria-label="What is left, on a day of the week" aria-valuemin="1" aria-valuemax="100" aria-valuenow="${Math.round(pace.left)}" aria-valuetext="${Math.round(pace.left)}% left on ${when(now, 0)}"><circle class="halo" cx="${x(pace.x)}" cy="${y(pace.left)}" r="15"/><circle cx="${x(pace.x)}" cy="${y(pace.left)}" r="7" fill="var(--ink)"/></g>`;
    $("#says").replaceChildren(el("span", { class: "told" + (dry ? " bad" : "") }, dry ? `Empty ${when(now + dry, now)}` : "It will last"),
        dry ? `At this pace, that is ${lasting(l.resets - dry)} before it starts again.` : Math.round(end[1]) ? `At this pace, ${Math.round(end[1])}% would be left when it starts again.` : "At this pace, you use all of it, just in time.");
    paintPace();
}
/** The liquid under the line. */
function paintPace() {
    const box = $("#pace"), W = box.clientWidth - 44, rows = 25, size = HIGH_PLOT / rows / 1.02, step = size * 0.6, cols = Math.floor((pace.x * W) / step), t = panel.now;
    if (W <= 0) return;
    const level = (x) => (wasLeft(((x + 0.5) * step) / W) / 100) * rows;
    paint(box.querySelector("canvas"), Math.max(Math.ceil(W / step), 1), rows, size, inkFor(pace.left), (x, y) => {
        if (x >= cols) return null;
        const deep = level(x) - (rows - 1 - y);
        if (deep <= 1) return null;
        const flow = Math.sin(x * 0.19 + t * 0.07 + Math.sin(y * 0.5 + x * 0.05 - t * 0.05) * 1.9), b = 0.84 - 0.5 * Math.min(deep / rows, 1) + flow * 0.16;
        return [ramp(b), tone(b)];
    }, (c) => {
        const ink = inkFor(pace.left), [red, green, blue] = parts(ink.light), g = c.createLinearGradient(0, 0, 0, HIGH_PLOT), dark = !light.matches;
        g.addColorStop(0, `rgba(${red},${green},${blue},${dark ? 0.6 : 0.36})`); g.addColorStop(1, `rgba(${red},${green},${blue},${dark ? 0.24 : 0.14})`);
        c.fillStyle = g; c.beginPath(); c.moveTo(0, HIGH_PLOT);
        for (let i = 0; i <= 90; i++) { const k = (i / 90) * pace.x; c.lineTo(k * W, (1 - wasLeft(k) / 100) * HIGH_PLOT); }
        c.lineTo(pace.x * W, HIGH_PLOT); c.fill();
    });
}
function putDot(x, left) { pace.x = clamp(x, 0.03, 0.97); pace.left = clamp(left, 1, 99); drawPace(); }
{
    const box = $("#pace"), svg = box.querySelector("svg");
    const put = (e) => { const b = svg.getBoundingClientRect(); paceTabs(-1); putDot((e.clientX - b.left) / (b.width - 44), 100 - ((e.clientY - b.top - 10) / HIGH_PLOT) * 100); };
    svg.onpointerdown = (e) => { svg.setPointerCapture(e.pointerId); put(e); };
    svg.onpointermove = (e) => { if (svg.hasPointerCapture(e.pointerId)) put(e); };
    svg.onkeydown = (e) => {
        const move = { ArrowLeft: [-0.02, 0], ArrowRight: [0.02, 0], ArrowUp: [0, 2], ArrowDown: [0, -2] }[e.key];
        if (!move) return;
        e.preventDefault(); paceTabs(-1); putDot(pace.x + move[0], pace.left + move[1]); svg.querySelector(".dot").focus({ preventScroll: true });
    };
}

// What was spent, made up too. A line of each: its part, then its part of the tokens.
const BILLS = [
    { days: 7, name: "7 days", models: [0.74, 0.17, 0.09], folders: [0.58, 0.27, 0.15] },
    { days: 30, name: "30 days", models: [0.68, 0.21, 0.11], folders: [0.47, 0.31, 0.22] },
    { days: 90, name: "90 days", cost: 2874, models: [0.55, 0.31, 0.14], folders: [0.36, 0.38, 0.26] },
];
const MODELS = ["Opus 5.6", "Sonnet 5.6", "Haiku 5.5"], FOLDERS = ["website", "atlas", "notes"];
const many = (n) => (n >= 1000 ? (n / 1000).toFixed(1) + "B" : n >= 100 ? Math.floor(n) + "M" : n.toFixed(1) + "M");
let bill = BILLS[1];
function drawBill() {
    const cost = bill.cost ?? COSTS.slice(-bill.days).reduce((a, b) => a + b), rows = [];
    const part = (title, names, parts_) => {
        const most = Math.max(...parts_);
        return [el("thead", {}, el("tr", {}, el("th", { scope: "col" }, title), el("td"), el("td", { class: "tokens" }), el("td"))),
            el("tbody", {}, ...names.map((name, i) => [name, parts_[i]]).sort((a, b) => b[1] - a[1]).map(([name, k]) => {
                const canvas = el("canvas", { "aria-hidden": "true" }); rows.push([canvas, k / most]);
                return el("tr", {}, el("th", { scope: "row" }, name), el("td", { class: "fill" }, el("div", {}, canvas)), el("td", { class: "tokens" }, many(cost * k * 0.9)), el("td", { style: "padding-left:18px" }, money(Math.round(cost * k))));
            }))];
    };
    $("#bill").replaceChildren(el("p", { class: "total" }, el("b", {}, money(cost)), `${many(cost * 0.9)} tokens, ${money(Math.round(cost / bill.days))} a day`),
        el("table", { class: "bill" }, ...part("Models", MODELS, bill.models), ...part("Folders", FOLDERS, bill.folders)));
    bill.rows = rows; paintBill();
}
function paintBill() {
    const rise = calm.matches ? 1 : clamp((performance.now() - (bill.since ?? 0)) / 800, 0, 1), ease = 1 - (1 - rise) ** 3;
    for (const [canvas, k] of bill.rows) {
        const W = canvas.parentElement.clientWidth, size = 8, step = size * 0.6, cols = Math.max(Math.floor(W / step), 1), full = cols * k * ease;
        paint(canvas, cols, 2, size, inks[0], (x, y) => {
            if (x >= full) return null;
            const b = 0.72 + Math.sin(x * 0.23 + y * 1.4 + Math.sin(x * 0.07) * 2) * 0.24;
            return [ramp(b), tone(b)];
        }, (c, one, line) => glow(c, inks[0], 0, 0, Math.min(full, cols) * one, line * 2 + 2, 0));
    }
}

// The tools of the list, and those of this name.
$("#find").oninput = (e) => {
    const asked = e.target.value.trim().toLowerCase(), all = [...document.querySelectorAll("#tool-list li")];
    all.forEach((li) => { li.hidden = !li.textContent.toLowerCase().includes(asked); li.classList.toggle("told", Boolean(asked) && !li.hidden); });
    const n = all.filter((li) => !li.hidden).length;
    $("#found").textContent = !asked ? "" : n ? `${n} of ${all.length}` : "Not yet";
};

// The answers of the command, as app/command.blood writes them.
const pad = (s, n) => s.padEnd(n);
const SHELL = [
    ["status", () => TOOLS.slice(0, 3).map((t) => `<b>${t.name}</b> · ${t.plan}\n` + t.limits.map((l) => { const dry = dryIn(l); return `  ${pad(l.name, 20)}<b>${pad(l.left + "%", 8)}</b>Resets in ${lasting(l.resets)}${dry ? `, <i>Empty in ${lasting(dry)}</i>` : ""}\n`; }).join("")).join("")],
    ["costs", () => {
        const line = (name, cost) => `  ${pad(name, 20)}<b>${pad(cost < 100 ? "$" + cost.toFixed(2) : money(Math.round(cost)), 12)}</b>${many(cost * 0.9)}\n`, sum = (n) => COSTS.slice(-n).reduce((a, b) => a + b);
        return `<b>Claude</b>\n${line("Today", sum(1))}${line("7 days", sum(7))}${line("30 days", sum(30))}${MODELS.map((m, i) => line(m, sum(30) * BILLS[1].models[i])).join("")}`;
    }],
    ["status --json", () => `[\n  {"tool": "claude", "plan": "Max 5x", "error": "", "limits": [\n${TOOLS[0].limits.map((l) => `    {"span": "${l.name.toLowerCase()}", "about": "", <b>"left": ${l.left}</b>, "resets_at": ${NOW + l.resets - HOUR}, "empty_at": ${dryIn(l) ? Math.floor(NOW + dryIn(l) - HOUR) : 0}}`).join(",\n")}], "notes": {}}\n]`],
];
function drawShell(i) { $("#shell-out").innerHTML = `<i>$</i> <b>ichor ${SHELL[i][0]}</b>\n${SHELL[i][1]()}`; }

// Under the pointer, a word turns into characters: all of it first, from where it is touched, then waves of
// them pass through it, so that it can still be read. The word itself stays for those who listen to the page.
for (const link of document.querySelectorAll(".turn")) {
    const word = link.textContent, over = el("i", { "aria-hidden": "true" });
    let t = 0, from = 0, out = 0, timer = 0;
    const draw = () => {
        let left = false;
        over.replaceChildren(...[...word].map((letter, i) => {
            const far = Math.abs(i - from), b = 0.62 + Math.sin(i * 1.7 + t * 0.55) * 0.38;
            const turned = out ? t - out < far * 0.5 : t >= far * 0.5 && (t < far * 0.5 + 9 || Math.sin(i * 0.5 - t * 0.24) > 0.3);
            if (!turned) return letter;
            left = true;
            return el("span", { style: `color:${inks[0][tone(Math.max(b, 0.4))]}` }, ramp(b));
        }));
        t++;
        if (out && !left) { clearInterval(timer); timer = 0; over.remove(); link.classList.remove("on"); }
    };
    const start = (e) => {
        if (calm.matches) return;
        const box = link.getBoundingClientRect();
        from = e.clientX === undefined ? 0 : clamp(Math.floor(((e.clientX - box.left) / box.width) * word.length), 0, word.length - 1);
        t = out = 0; link.append(over); link.classList.add("on"); draw();
        timer ||= setInterval(draw, 55);
    };
    const stop = () => { if (timer && !out) out = t; };
    link.onpointerenter = start; link.onpointerleave = stop;
    link.onfocus = (e) => { if (link.matches(":focus-visible")) start(e); }; link.onblur = stop;
}

// What to paste, for each thing to do.
const LINE = '<span class="end">https://ichor.ben-soussan.com/install.sh</span>';
const COMMANDS = [
    ["Install", `curl -fsSL ${LINE} <span class="end">| sh</span>`, "Downloads 2 MB, checks it, puts it in Applications and opens it. No password."],
    ["Update", `curl -fsSL ${LINE} <span class="end">| sh</span>`, "Or click Update in the panel. Your settings stay."],
    ["Remove", `curl -fsSL ${LINE} <span class="end">| sh -s -- uninstall</span>`, "Takes the app away. Your settings stay in ~/.config/ichor."],
    ["Build", 'git clone <span class="end">https://github.com/nathbns/ichor</span> && cd ichor && <span class="end">blood run pack.main -- install</span>', "You need Blood, the language it is written in."],
];

// --- The panel ------------------------------------------------------------------------------------

const HOUR = 3600, DAY = 24 * HOUR, WEEK = 7 * DAY;
// Sunday 27 December 2026, 11:00.
const NOW = Date.UTC(2026, 11, 27, 11) / 1000;
/** A limit: its name, what is left, in how long it starts again, and how long it lasts. */
const limit = (name, left, resets, long) => ({ name, left, resets, long, even: (resets / long) * 100 });
const TOOLS = [
    { name: "Claude", plan: "Max 5x", web: "https://claude.ai/settings/usage", costs: true, limits: [limit("Session", 62, 9240, 5 * HOUR), limit("Week", 39, 3 * DAY + HOUR, WEEK)] },
    { name: "Codex", plan: "Plus", web: "https://chatgpt.com/codex/settings/usage", limits: [limit("Session", 19, 2 * HOUR, 5 * HOUR), limit("Week", 60, 2 * DAY, WEEK)] },
    { name: "Copilot", plan: "Pro", web: "https://github.com/settings/copilot", limits: [limit("Month", 78, 4 * DAY + 13 * HOUR, 31 * DAY)] },
    { name: "z.ai / GLM", plan: "Pro", web: "https://z.ai/manage-apikey/coding-plan/personal/my-plan", limits: [limit("Session", 5, 8640, 5 * HOUR), limit("Week", 30, 2 * DAY, WEEK), limit("MCP", 56, 12 * DAY, 30 * DAY)] },
    { name: "OpenRouter", plan: "", web: "https://openrouter.ai/activity", money: [["Balance", "$60.00"], ["Used", "$40.00"], ["Total added", "$100.00"], ["Today", "$1.27"]] },
];
// Thirty days of made-up spending.
const COSTS = [76, 5, 4, 18, 37, 41, 23, 30, 55, 24, 17, 10, 23, 50, 28, 58, 43, 49, 54, 51, 32, 55, 19, 52, 24, 61, 6, 13, 44, 19];
/** `page` is "board", "settings", or the number of a limit. */
let tabsReady = false;
const panel = { shown: 0, page: "board", day: -1, since: -1e9, now: 0 };
const switches = { back: true, health: true, costs: true, updates: true, login: false };

const money = (n) => "$" + n.toLocaleString("en");
const dayName = (at) => new Intl.DateTimeFormat("en", { weekday: "short", day: "numeric", month: "short", timeZone: "UTC" }).format(at * 1000);
const risen = () => { const k = calm.matches ? 1 : clamp((performance.now() - panel.since) / 1050, 0, 1); return 1 - (1 - k) ** 3; };

/** "2h 34m", "3d 1h", "12m". */
function lasting(seconds) {
    const m = Math.max(Math.floor(seconds / 60), 1), h = Math.floor(m / 60), d = Math.floor(h / 24);
    if (d > 0) return h % 24 ? `${d}d ${h % 24}h` : `${d}d`;
    return h > 0 ? `${h}h ${m % 60}m` : `${m}m`;
}

/** "13:24" today, "Wed 12:00" within the week, then the date. */
function when(at, now = NOW) {
    const day = Math.floor(at / DAY), today = Math.floor(now / DAY), clock = new Date(at * 1000).toISOString().slice(11, 16);
    if (day === today) return clock;
    return day > today && day - today < 7 ? new Intl.DateTimeFormat("en", { weekday: "short", timeZone: "UTC" }).format(at * 1000) + " " + clock : dayName(at);
}

/** In how long it runs out at this pace, or 0 when it lasts. */
function dryIn(l) {
    const gone = l.long - l.resets, used = 100 - l.left, more = (l.left * gone) / used;
    return gone < l.long / 10 || used < 3 || more >= l.resets - l.long / 20 ? 0 : more;
}

function verdict(all) {
    const dry = all.filter(dryIn).sort((a, b) => dryIn(a) - dryIn(b))[0], next = dry || [...all].sort((a, b) => a.resets - b.resets)[0];
    const at = when(NOW + next.resets), under = `${next.name}: resets in ${lasting(next.resets)}, ${at.length === 5 ? "at " : ""}${at}`;
    return dry ? [`At this pace, empty in ${lasting(dryIn(dry))}`, under, true] : ["It will last", under, false];
}

function el(tag, more = {}, ...inside) {
    const e = document.createElement(tag);
    for (const k in more) if (k.startsWith("on")) e[k] = more[k]; else e.setAttribute(k, more[k]);
    e.append(...inside.filter((x) => x != null));
    return e;
}

const unit = () => $("#panel").clientWidth / 338;
const draw = (html) => { const t = document.createElement("template"); t.innerHTML = html; return t.content.firstElementChild; };
const chevron = (way) => draw(`<svg class="chevron" viewBox="0 0 10 10" aria-hidden="true"><path d="${{ left: "M6.6 1.6 3.2 5 6.6 8.4", down: "M1.6 3.4 5 6.8 8.4 3.4" }[way]}"/></svg>`);

/** The vial of the menu bar, without its number. */
function smallVial(left) {
    const y = 20.5 - Math.max(left * 0.13, 2), ink = inkFor(left);
    return draw(`<svg class="small" viewBox="0 0 17 22" aria-hidden="true"><clipPath id="glass"><path d="${GLASS}"/></clipPath><rect x="0" y="${y}" width="17" height="${20.5 - y}" fill="${ink.top}" clip-path="url(#glass)"/><path class="rim" d="${GLASS}"/><rect class="cork" x="4" y="1.4" width="9" height="2.7" rx=".9"/></svg>`);
}

function drawChart() {
    const canvas = $("#chart");
    if (!canvas) return;
    const rows = 11, most = Math.max(...COSTS), chosen = panel.day < 0 ? 29 : panel.day, rise = risen();
    const level = (i) => (COSTS[i] / most) * rows * rise;
    paint(canvas, 90, rows, (338 * unit() - 16) / 54, inks[0], (x, y) => {
        const i = Math.floor(x / 3), k = x % 3;
        if (k === 2) return null;
        const deep = level(i) - (rows - 1 - y), u = k - 0.5;
        if (deep <= 0 || level(i) < 1) return null;
        if (deep < 1) return ["~", i === chosen ? "foam" : "mid"];
        const b = 0.84 + Math.sin(u * 2.6 + i * 1.9 + Math.sin(y * 0.8) * 1.7) * 0.12;
        return [ramp(b), i === chosen ? "bright" : u <= 0 ? "mid" : "dim"];
    }, (c, step, line) => {
        for (let i = 0; i < 30; i++) glow(c, inks[0], i * 3 * step, (rows - level(i)) * line, step * 2, level(i) * line, 0);
    });
    $("#spent-when").textContent = panel.day < 0 ? "30 days, at API prices" : dayName(NOW - (29 - panel.day) * DAY);
    $("#spent-much").textContent = money(panel.day < 0 ? COSTS.reduce((a, b) => a + b) : COSTS[panel.day]);
}

function drawVials() {
    const all = TOOLS[panel.shown].limits;
    if (panel.page !== "board" || !all) return;
    const many = all.length > 2, high = many ? 21 : 22, rows = high - 7;
    document.querySelectorAll("#panel .vials canvas").forEach((canvas, i) => {
        const { left, even } = all[i], ink = inkFor(left), level = (left / 100) * risen();
        paint(canvas, 15, high, (many ? 5.7 : 6.6) * unit(), ink, vialCell(13, high, level, panel.now, Math.min(Math.floor((1 - even / 100) * rows), rows - 1)), (c, step, line) => {
            glow(c, ink, step * 0.7, line * (6 + (1 - level) * rows + 0.6), step * 11.6, level > 0 ? line * (level * rows + 0.1) : 0, step * 1.2);
        });
    });
}

function pour() { panel.since = performance.now(); drawVials(); drawChart(); }
function goTo(page) { panel.page = page; show(); }

function boardOf(tool) {
    const out = [el("div", { class: "top" }, el("b", {}, tool.name), tool.plan)];
    if (tool.money) {
        const [first, ...rest] = tool.money;
        out.push(el("div", { class: "money" }, el("b", {}, first[1]), first[0], ...rest.map(([k, v]) => el("div", {}, k, el("b", {}, v)))));
        return out;
    }
    out.push(el("div", { class: "vials" + (tool.limits.length > 2 ? " many" : "") }, ...tool.limits.map((l, i) =>
        el("button", { type: "button", onclick: () => goTo(i) }, el("canvas", { "aria-hidden": "true" }), el("span", { class: "words" }, el("span", {}, l.name), " ", el("b", {}, l.left + "%"), " ", el("i", {}, lasting(l.resets)))))));
    const [title, under, bad] = verdict(tool.limits);
    out.push(el("div", { class: "verdict" + (bad ? " bad" : "") }, el("b", {}, title), under));
    if (tool.costs) {
        out.push(el("div", { class: "spent" }, el("span", { id: "spent-when" }), el("b", { id: "spent-much" })));
        const at = (e) => { const r = e.currentTarget.getBoundingClientRect(); panel.day = clamp(Math.floor(((e.clientX - r.left) / r.width) * 30), 0, 29); drawChart(); };
        out.push(el("canvas", { id: "chart", role: "img", "aria-label": "Spending of the last 30 days", onpointermove: at, onpointerdown: at, onpointerleave: () => { panel.day = -1; drawChart(); } }));
    }
    return out;
}

const backTo = (title, back = () => goTo("board")) => el("div", { class: "title" }, el("button", { type: "button", class: "key back", "aria-label": "Back", onclick: back }, chevron("left")), el("b", {}, title));

/** One limit: how it went down since it started, and where this pace leads. */
function limitOf(tool, l) {
    const W = 268, H = 132, x = (k) => (k * W).toFixed(1), y = (n) => (7 + (1 - n / 100) * H).toFixed(1);
    const here = 1 - l.resets / l.long, used = 100 - l.left, dry = dryIn(l), ink = inkFor(l.left);
    // Made up: by day it goes down, by night it rests.
    const turns = l.long > DAY ? Math.max(Math.round((here * l.long) / DAY), 1) : 3, line = [];
    for (let i = 0; i <= 80; i++) { const k = i / 80; line.push(`${x(k * here)} ${y(100 - used * (k - (Math.sin(k * turns * 2 * Math.PI) / (turns * 2 * Math.PI)) * 0.9))}`); }
    const end = dry ? [here + dry / l.long, 0] : [1, Math.max(100 - used / here, 0)];
    const now = `cx="${x(here)}" cy="${y(l.left)}"`, first = when(NOW + l.resets - l.long), last = when(NOW + l.resets);
    const pace = dry ? "var(--alarm)" : ink.line + "80", nowAt = here * W, fits = nowAt > first.length * 6 + 24 && nowAt < W - last.length * 6 - 24;
    const plot = draw(`<svg class="plot" viewBox="0 0 304 166" role="img" aria-label="${l.left}% left, ${dry ? "empty in " + lasting(dry) : "it will last"}">
        <defs><linearGradient id="pour" x1="0" x2="0" y1="0" y2="1"><stop stop-color="${ink.mid}" stop-opacity=".62"/><stop offset="1" stop-color="${css(ink.light)}" stop-opacity=".3"/></linearGradient></defs>
        ${[100, 50, 0].map((n) => `<path class="grid" d="M0 ${y(n)}H${W}"/><text x="304" y="${Number(y(n)) + 4}" text-anchor="end">${n}</text>`).join("")}
        <path d="M${line.join("L")}V${y(0)}H0Z" fill="url(#pour)"/><path class="even" d="M0 ${y(100)}L${W} ${y(0)}"/>
        <path d="M${x(here)} ${y(l.left)}L${x(end[0])} ${y(end[1])}" stroke="${pace}" stroke-width="2"/><path d="M${line.join("L")}" stroke="${ink.line}" stroke-width="2.4" fill="none"/>
        ${dry ? `<circle cx="${x(end[0])}" cy="${y(0)}" r="3.5" fill="${pace}"/>` : ""}<circle ${now} r="5.5" fill="var(--panel)"/><circle ${now} r="3.5" fill="var(--ink)"/>
        <text x="0" y="161">${first}</text>${fits ? `<text class="now" x="${x(here)}" y="161" text-anchor="middle">now</text>` : ""}<text x="${W}" y="161" text-anchor="end">${last}</text></svg>`);
    const ahead = Math.round(l.left - l.even), fact = (name, value, bad) => el("div", bad ? { class: "bad" } : {}, el("dt", {}, name), el("dd", {}, value));
    const key = (colour, word) => el("span", { style: `--one:${colour}` }, word);
    return [backTo(`${tool.name} · ${l.name}`), el("div", { class: "limit" },
        el("p", { class: "much" }, el("b", {}, l.left + "%"), " left"),
        el("p", { class: "said" + (dry ? " bad" : "") }, dry ? `Empty in ${lasting(dry)}` : `Resets in ${lasting(l.resets)}`),
        plot, el("div", { class: "legend" }, key(ink.line, "What is left"), key(pace, "At this pace"), key("var(--faint)", "Steady pace")),
        el("dl", {}, fact("At this pace", dry ? "empty " + when(NOW + dry) : "it will last", dry), fact("Resets", last), fact("Used", used + "%"),
            fact("Against a steady pace", ahead === 0 ? "right on it" : `${Math.abs(ahead)}% ${ahead > 0 ? "ahead" : "behind"}`)))];
}

function settingsOf() {
    const line = (name, right, act) => el("button", { type: "button", onclick: () => { act(); show(true); } }, name, right);
    const next = () => choose(TINTS[(TINTS.indexOf(tint) + 1) % TINTS.length]);
    const turn = (k, name) => { const b = line(name, el("i", { class: "switch" }), () => { switches[k] = !switches[k]; }); b.setAttribute("role", "switch"); b.setAttribute("aria-checked", switches[k]); return b; };
    return [backTo("Settings"), el("div", { class: "settings" },
        line("Colour of the liquid", el("em", {}, el("i", { class: "drop" }), tint[1], chevron("down")), next),
        turn("back", "Tell when a limit starts again"),
        turn("health", "Tell when a service is down"),
        turn("costs", "Work out the spending"),
        turn("updates", "Look for updates"),
        turn("login", "Open at login"))];
}

/** Writes the panel again. `still` keeps the liquid where it is, and the keyboard on its button. */
function show(still) {
    const box = $("#panel"), tool = TOOLS[panel.shown], buttons = () => [...box.querySelectorAll("button, a")];
    const focus = buttons().indexOf(document.activeElement);
    const tiles = () => el("div", { class: "tiles" }, ...TOOLS.map((one, i) => {
        const lowest = one.limits ? Math.min(...one.limits.map((l) => l.left)) : 0;
        return el("button", { type: "button", class: "tile", "aria-pressed": i === panel.shown, onclick: () => { panel.shown = i; goTo("board"); } },
            one.limits ? smallVial(lowest) : el("i", { class: "coin", "aria-hidden": "true" }, "$"), el("span", {}, el("span", {}, one.name), " ", el("b", {}, one.limits ? lowest + "%" : one.money[0][1])));
    }));
    const foot = () => el("div", { class: "foot" }, el("span", {}, "Read 2m ago"),
        el("a", { class: "key", href: tool.web, rel: "noopener" }, "Web"),
        el("button", { type: "button", class: "key", onclick: () => show() }, "Refresh"),
        el("button", { type: "button", class: "key", onclick: () => goTo("settings") }, "Settings"));
    if (tabsReady) panelTabs(panel.page === "board" ? 0 : panel.page === "settings" ? 2 : 1);
    if (panel.page === "board") box.replaceChildren(tiles(), ...boardOf(tool), foot());
    else box.replaceChildren(...(panel.page === "settings" ? settingsOf() : limitOf(tool, tool.limits[panel.page])));
    // Another page: its first button, which goes back.
    if (focus >= 0) (still ? buttons()[focus] : panel.page === "board" ? buttons()[panel.shown] : buttons()[0])?.focus({ preventScroll: true });
    if (still) { drawVials(); drawChart(); } else pour();
}

// --- Several accounts -----------------------------------------------------------------------------

const NEXT = [["home", 91], ["shop", 47], ["lab", 18], ["club", 73]];
const STEPS = ["Your browser opens a private window", "Sign in with the other account", "Allow it: the account comes here"];
const accounts = { all: [["Claude", 62], ["Claude work", 39], ["Codex", 81]], adding: false };

function addAccount() {
    const claudes = accounts.all.length - 1, [name, left] = NEXT[claudes - 2] ?? [claudes + 1, 100];
    const added = `Claude ${name}`;
    accounts.all.splice(claudes, 0, [added, left]);
    turnTo(false, added);
    $("#said").textContent = `${added} added`;
}

function turnTo(adding, added) {
    accounts.adding = adding;
    drawAccounts(added);
    $("#accounts-panel .key.main").focus({ preventScroll: true });
}

function drawAccounts(added) {
    const act = (word, onclick) => el("div", { class: "act" }, el("button", { type: "button", class: "key main", onclick }, word));
    const tile = ([name, left]) => el("div", { class: name === added ? "tile new" : "tile" }, smallVial(left), el("span", {}, el("span", {}, name), " ", el("b", {}, left + "%")));
    $("#accounts-panel").replaceChildren(...(accounts.adding
        ? [backTo("Another Claude account", () => turnTo(false)), el("ol", { class: "steps" }, ...STEPS.map((step) => el("li", {}, step))), act("Sign in", addAccount)]
        : [el("div", { class: "tiles" }, ...accounts.all.map(tile)), act("Add an account", () => turnTo(true))]));
    $("#accounts-commands").replaceChildren(...accounts.all.map(([name]) => el("li", {}, name.toLowerCase().replace(" ", "-"))));
}

// --- The rest -------------------------------------------------------------------------------------

function colourList() {
    $("#colours").replaceChildren(...TINTS.map((one) => el("li", {}, el("button", { type: "button", "aria-pressed": one === tint, style: `--one:${css(light.matches ? shade(one[2], 0.14) : liquidOf(one[2], true)[1])}`, onclick: () => choose(one) }, one[1]))));
}

function recolour() { mixInks(); colourList(); drawBig(); show(true); drawAccounts(); drawDesk(); drawPace(); paintBill(); }
function choose(one) { tint = one; recolour(); if (!calm.matches) push(WIDE / 2, 1.1); }

document.querySelectorAll("[data-copy]").forEach((button) => {
    button.onclick = async () => {
        const code = document.getElementById(button.dataset.copy);
        try { await navigator.clipboard.writeText(code.textContent.trim()); } catch {
            // Not allowed here: select it, to be copied by hand.
            getSelection().selectAllChildren(code);
            return;
        }
        $("#said").textContent = "Copied. Paste it in Terminal.";
        button.textContent = "Copied";
        // A command copied fills the page up again, for a while.
        clearTimeout(big.held); big.goal = 1; tell();
        if (!calm.matches) push(WIDE / 2, -1.6); else { big.shown = 1; drawBig(); }
        big.held = setTimeout(() => { big.held = 0; scrolled(); button.textContent = "Copy"; if (calm.matches) { big.shown = big.goal; drawBig(); } }, 3200);
    };
});

let across = null;
big.canvas.addEventListener("pointermove", (e) => {
    const r = big.canvas.getBoundingClientRect(), x = ((e.clientX - r.left) / r.width) * (WIDE + SIDE);
    if (across !== null && !calm.matches) push(x, clamp((x - across) * 0.09, -0.6, 0.6));
    across = x;
});
big.canvas.addEventListener("pointerleave", () => { across = null; });

// Twenty pictures a second for the big vial, nine for the panel as in the app, and none out of sight.
const seen = new Map();
const watch = new IntersectionObserver((all) => all.forEach((e) => {
    // The bill is poured the first time it is seen.
    if (e.target.id === "bill" && e.isIntersecting && !seen.get(e.target)) bill.since = performance.now();
    seen.set(e.target, e.isIntersecting);
}));
[big.canvas, $("#panel"), $("#pace"), $("#bill")].forEach((e) => watch.observe(e));
let lastBig = 0, lastPanel = 0, lastLeft = -1;
function frame(now) {
    requestAnimationFrame(frame);
    if (now - lastBig >= 48) {
        flowBig(Math.min((now - lastBig) / 1000, 0.1)); lastBig = now;
        if (seen.get(big.canvas)) drawBig();
        const left = Math.round(big.shown * 200);
        if (left !== lastLeft) { lastLeft = left; $("#poured").style.setProperty("--full", left / 2); $("#light").style.opacity = 0.35 + big.shown * 0.65; }
    }
    const rising = now - panel.since < 1200;
    if (now - lastPanel >= (rising ? 40 : 110)) {
        lastPanel = now; panel.now = now / 110;
        if (seen.get($("#panel"))) { drawVials(); if (rising) drawChart(); }
        if (seen.get($("#pace"))) paintPace();
    }
    if (now - (bill.since ?? 0) < 900) paintBill();
}

addEventListener("scroll", () => { scrolled(); if (calm.matches) { big.shown = big.goal; drawBig(); } }, { passive: true });
addEventListener("resize", () => { sizeBig(); scrolled(); show(true); drawPace(); paintBill(); });
light.addEventListener("change", recolour);

mixInks(); colourList();

const panelTabs = tabsIn($("#panel-tabs"), ["Board", "One limit", "Settings"], (i) => { if (i === 1 && !TOOLS[panel.shown].limits) panel.shown = 0; goTo(i === 0 ? "board" : i === 1 ? TOOLS[panel.shown].limits.length > 1 ? 1 : 0 : "settings"); });
const paceTabs = tabsIn($("#pace-tabs"), ["Too fast", "Steady", "Slow"], (i) => putDot(...PACES[i]));
tabsIn($("#bar-tabs"), ["What is left", "Time to the reset", "Nothing"], (i) => { desk.beside = i; drawDesk(); });
tabsIn($("#spent-tabs"), BILLS.map((b) => b.name), (i) => { bill = BILLS[i]; bill.since = performance.now(); drawBill(); })(BILLS.indexOf(bill));
tabsIn($("#shell-tabs"), ["Status", "Costs", "JSON"], drawShell);
tabsIn($("#command-tabs"), COMMANDS.map((c) => c[0]), (i) => { $("#cmd").innerHTML = COMMANDS[i][1]; $("#cmd-note").textContent = COMMANDS[i][2]; });
tabsReady = true; show(true); drawAccounts(); drawDesk(); drawPace(); drawBill(); drawShell(0); scrolled();
if (calm.matches) big.shown = big.goal;
sizeBig();
if (!calm.matches) { lastBig = performance.now(); requestAnimationFrame(frame); }
// The letters of the canvases come with the fonts.
Promise.all(['400 12px "OpenMono Wide"', "800 12px OpenMono", '700 12px "OpenMono Thin"'].map((f) => document.fonts.load(f))).then(() => { drawBig(); shrink(); show(true); drawDesk(); paintPace(); paintBill(); });
