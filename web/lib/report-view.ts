// Draws a day's analysis into the report page. Plain DOM and SVG on purpose: it is the same drawing code as before the
// move to Next.js, so the report looks the same; React owns only the controls around it.
import { BANDS, BAND_NAMES, DAY, DIMENSIONS, HOUR, LATE_END, LATE_START, MIN, bandOf, dayStartOf, fmtDay, fmtHour, fmtMin, fmtT, levelAt, r1, signed, sum } from "./report.ts";
import type { Analysis, Comparison, Report } from "./report.ts";

type Attrs = Record<string, string | number | null | undefined>;
const $ = (id: string) => document.getElementById(id)!;
function el(tag: string, attrs: Attrs = {}, text?: string | number | null) {
  const e = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) if (v != null) e.setAttribute(k, String(v));
  if (text != null) e.textContent = String(text); // data (app names, labels) only ever goes in as text
  return e;
}
const SVGNS = "http://www.w3.org/2000/svg";
function sv(tag: string, attrs: Attrs = {}, text?: string) {
  const e = document.createElementNS(SVGNS, tag);
  for (const [k, v] of Object.entries(attrs)) if (v != null) e.setAttribute(k, String(v));
  if (text != null) e.textContent = text;
  return e;
}

// ---------- tooltip ----------
const tip = () => $("tip");
function showTip(evt: PointerEvent, build: (box: HTMLElement) => void) {
  const t = tip(); t.replaceChildren(); build(t); t.hidden = false;
  const x = evt.clientX, y = evt.clientY, w = t.offsetWidth, h = t.offsetHeight;
  t.style.left = Math.max(6, Math.min(innerWidth - w - 6, x + 14)) + "px";
  t.style.top = Math.max(6, y - h - 12 < 6 ? y + 16 : y - h - 12) + "px";
}
const hideTip = () => { tip().hidden = true; };
function tipLine(parent: HTMLElement, value: string, label: string, color?: string) {
  const d = el("div");
  if (color) { const k = el("span", { class: "key" }); k.style.background = color; d.append(k, " "); }
  d.append(el("span", { class: "big" }, value), " ", el("span", { class: "t" }, label));
  parent.append(d);
}

// ---------- render ----------
function bandColor(b: any) { return `var(--${b})`; }
function markerPath(kind: any, x: any, y: any, r = 5) {
  if (kind > 0) return `M${x},${y - r} L${x + r},${y + r * 0.8} L${x - r},${y + r * 0.8} Z`; // up: stimulating
  if (kind < 0) return `M${x},${y + r} L${x + r},${y - r * 0.8} L${x - r},${y - r * 0.8} Z`; // down: calming
  return `M${x},${y - r} L${x + r},${y} L${x},${y + r} L${x - r},${y} Z`; // diamond: neutral / log
}
const kindColor = (w: any) => (w > 0 ? "var(--added)" : w < 0 ? "var(--removed)" : "var(--neutral)");

function renderTiles(rep: Report, a: Analysis, cmp: Comparison | null) {
  const s = a.summary, c = cmp && cmp.summary, box = $("tiles");
  box.replaceChildren();
  const tile = (k: string, v: string | number, d = "", cv?: number | null, fmt: (x: number) => string | number = r1) => {
    const t = el("div", { class: "tile" });
    t.append(el("div", { class: "k" }, k), el("div", { class: "v" }, v));
    if (d) t.append(el("div", { class: "d" }, d));
    if (cv != null && cmp) t.append(el("div", { class: "d" }, `${cmp.short}: ${fmt(cv)}`));
    box.append(t);
  };
  tile("Launches", s.launches, s.backToWork ? `+${s.backToWork} Back to work (not counted)` : "", c && c.launches);
  tile("Net launch points", s.net, `${s.added} added · ${Math.abs(s.removed)} removed`, c && c.net);
  tile("After glance refunds", s.effective, `${s.glance} refunded`, c && c.effective);
  tile("Peak level", s.peak ? s.peak.level : "–", s.peak ? `${fmtT(s.peak.t)} · ${bandOf(s.peak.level)}` : "", c && c.peakLevel);
  const v4 = a.version >= "4"; // older saves don't have these; redo the day to see them
  tile("Time in apps", fmtMin(s.timeInApps), !v4 ? "Redo analysis: counted Back to work and assumed time"
    : s.timeInAppsAssumed ? `measured · + ${fmtMin(s.timeInAppsAssumed)} assumed (${s.assumedSessions} session${s.assumedSessions > 1 ? "s" : ""} whose end wasn't seen)` : "measured", c && c.timeInApps, fmtMin);
  const w = s.work;
  tile("Office work", w ? fmtMin(w.minutes) : "–", !v4 ? "Redo analysis to see" : w ? `${w.blocks.length} Back to work block${w.blocks.length > 1 ? "s" : ""}${w.assumed ? ` · ${fmtMin(w.assumed)} assumed` : ""}` : "No Back to work logged", c && c.officeMin, fmtMin);
  const q = rep.quad2Of(a), qTotal = q.measured + q.assumed;
  tile("Quad 2 time", qTotal ? fmtMin(qTotal) : "–",
    q.launches ? `${q.launches} launch${q.launches > 1 ? "es" : ""} in quad 2 mode${q.assumed ? ` · ${fmtMin(q.assumed)} assumed` : ""}${q.apps.length ? ` · most: ${q.apps.slice(0, 3).map((x) => `${x.app} ${fmtMin(x.measured + x.assumed)}`).join(", ")}` : ""}` : "none launched in quad 2 mode",
    c && c.quad2Min, fmtMin);
  tile("Work started", w ? fmtT(w.start) : "–", w ? "first Back to work" : "");
  tile("Work ended", w ? fmtT(w.end) : "–", w ? (w.blocks[w.blocks.length - 1].kind === "ongoing" ? "still at work" : "end of the last Back to work") : "");
  tile("Frayed launches", s.bands.frayed, `${s.bands.loaded} loaded · ${s.bands.steady} steady · ${s.bands.calm} calm`, c && c.frayed);
  tile("Idle breaks", s.idleBreaks, `${s.idleCapped} hit the 30-min cap · ${s.manualBreaks} manual`, c && c.idleBreaks);
  tile("Check-ins", s.checkins, s.checkinGap != null ? `mean gap ${s.checkinGap} points` : "none today", c && c.checkins);
  tile("Nudges followed", `${s.nudgesFollowed}/${s.nudges}`, s.nudgesOpen ? `${s.nudgesOpen} still open` : "");
  tile("Dimensions", `${s.dimsDone}/${DIMENSIONS.length}`, "", c && c.dimsDone);
}

export function renderTimeline(rep: Report, a: Analysis, cmp: Comparison | null) {
  const wrap = $("tlWrap"), full = ($("fullDay") as HTMLInputElement).checked;
  wrap.replaceChildren();
  const x0 = full ? a.start : Math.max(a.start, a.summary.firstUse - 15 * MIN);
  const x1 = full ? a.end : Math.min(a.end, Math.max(a.summary.lastUse + 15 * MIN, x0 + 2 * HOUR));
  const hours = (x1 - x0) / HOUR;
  const W = Math.max(wrap.clientWidth || 340, Math.round(hours * 45)), M = { l: 30, r: 58, t: 8, b: 22 };
  const PH = 230, LANE = 14, LANES = 3, H = M.t + PH + 8 + LANE * LANES + 10 + M.b;
  const X = (t: any) => M.l + ((t - x0) / (x1 - x0)) * (W - M.l - M.r), Y = (v: any) => M.t + PH - (v / 100) * PH;
  const svg = sv("svg", { width: W, height: H, viewBox: `0 0 ${W} ${H}`, role: "img", "aria-label": "Overstimulation level over the day" });
  const defs = sv("defs"); svg.append(defs);
  // late-night shading
  for (let d = a.start - DAY; d < a.end + DAY; d += DAY) {
    const s0 = new Date(d); s0.setHours(LATE_START, 0, 0, 0); const n0 = s0.getTime(), n1 = n0 + (24 - LATE_START + LATE_END) * HOUR;
    const lo = Math.max(n0, x0), hi = Math.min(n1, x1);
    if (hi > lo) svg.append(sv("rect", { x: X(lo), y: M.t, width: X(hi) - X(lo), height: PH, fill: "var(--night)" }));
  }
  // band guides (solid hairlines) and labels on the right
  for (const [v, name] of [[0, null], [25, "calm"], [50, "steady"], [75, "loaded"], [100, "frayed"]]) {
    svg.append(sv("line", { x1: M.l, x2: W - M.r, y1: Y(v), y2: Y(v), stroke: v ? "var(--grid)" : "var(--axis)", "stroke-width": 1 }));
    svg.append(sv("text", { x: M.l - 6, y: Y(v) + 4, "text-anchor": "end" }, String(v)));
  }
  BANDS.forEach(([hi], i) => {
    const lo = i ? BANDS[i - 1][0] : 0, name = BANDS[i][1];
    svg.append(sv("rect", { x: W - M.r + 6, y: Y(hi) + 2, width: 4, height: Y(lo) - Y(hi) - 4, rx: 2, fill: bandColor(name) }));
    svg.append(sv("text", { x: W - M.r + 14, y: (Y(hi) + Y(lo)) / 2 + 4, class: "lbl" }, name));
  });
  // hour ticks
  for (let t = Math.ceil(x0 / HOUR) * HOUR; t <= x1; t += HOUR) {
    const step = hours > 14 ? 2 : 1;
    if (new Date(t).getHours() % step) continue;
    svg.append(sv("text", { x: X(t), y: H - 6, "text-anchor": "middle" }, fmtHour(t)));
    svg.append(sv("line", { x1: X(t), x2: X(t), y1: M.t + PH, y2: M.t + PH + 4, stroke: "var(--axis)" }));
  }
  // the level: area colored by band (one copy per band, clipped to its strip), then a thin line
  const pts = a.curve.filter(([t]: any) => t >= x0 - HOUR && t <= x1 + HOUR);
  if (pts.length) {
    const line = pts.map(([t, v]: any, i: any) => `${i ? "L" : "M"}${X(t).toFixed(1)},${Y(v).toFixed(1)}`).join(" ");
    const area = `${line} L${X(pts[pts.length - 1][0]).toFixed(1)},${Y(0)} L${X(pts[0][0]).toFixed(1)},${Y(0)} Z`;
    const plot = sv("clipPath", { id: "plotClip" }); plot.append(sv("rect", { x: M.l, y: M.t, width: W - M.l - M.r, height: PH })); defs.append(plot);
    BANDS.forEach(([hi], i) => {
      const lo = i ? BANDS[i - 1][0] : 0, id = `band${i}`;
      const cp = sv("clipPath", { id }); cp.append(sv("rect", { x: M.l, y: Y(hi), width: W - M.l - M.r, height: Y(lo) - Y(hi) + (i ? 0 : 1) })); defs.append(cp);
      const g = sv("g", { "clip-path": "url(#plotClip)" });
      g.append(sv("path", { d: area, fill: bandColor(BANDS[i][1]), "fill-opacity": 0.42, "clip-path": `url(#${id})` }));
      svg.append(g);
    });
    const g = sv("g", { "clip-path": "url(#plotClip)" });
    g.append(sv("path", { d: line, fill: "none", stroke: "var(--ink)", "stroke-width": 1.6, "stroke-linejoin": "round" }));
    svg.append(g);
  }
  // comparison curve, aligned by clock time from 4 AM
  let cmpPts: [number, number][] | null = null;
  if (cmp && cmp.curveOffsets && cmp.curveOffsets.length) {
    cmpPts = cmp.curveOffsets.map(([off, v]): [number, number] => [a.start + off, v]).filter(([t]) => t >= x0 && t <= x1);
    if (cmpPts.length > 1) svg.append(sv("path", { d: cmpPts.map(([t, v], i) => `${i ? "L" : "M"}${X(t).toFixed(1)},${Y(v).toFixed(1)}`).join(" "),
      fill: "none", stroke: "var(--ink-2)", "stroke-width": 1.5, "stroke-dasharray": "5 4", opacity: 0.85 }));
  }
  // launch markers, including weight-0 logs (diamonds)
  for (const o of a.launches) if (o.t >= x0 && o.t <= x1 && o.after != null)
    svg.append(sv("path", { d: markerPath(o.weight, X(o.t), Y(o.after)), fill: kindColor(o.weight), stroke: "var(--surface)", "stroke-width": 2 }));
  // lanes: sessions and rests
  const laneY = M.t + PH + 8;
  svg.append(sv("text", { x: M.l - 4, y: laneY + 10, "text-anchor": "end" }, "app"));
  svg.append(sv("text", { x: M.l - 4, y: laneY + LANE + 12, "text-anchor": "end" }, "rest"));
  svg.append(sv("text", { x: M.l - 4, y: laneY + LANE * 2 + 12, "text-anchor": "end" }, "work"));
  const { isApp } = rep;
  for (const s of a.sessions) {
    if (s.end < x0 || s.start > x1 || !isApp(s.app)) continue;
    svg.append(sv("rect", { x: X(Math.max(s.start, x0)), y: laneY, width: Math.max(2, X(Math.min(s.end, x1)) - X(Math.max(s.start, x0))),
      height: LANE - 3, rx: 2, fill: kindColor(s.weight), "fill-opacity": 0.85 }));
  }
  for (const r of a.rests) {
    const r0 = r.t - r.minutes * MIN, rc = r0 + (r.credited != null ? r.credited : r.minutes) * MIN;
    if (r.t < x0 || r0 > x1) continue;
    const y = laneY + LANE + 1, xa = X(Math.max(r0, x0));
    svg.append(sv("rect", { x: xa, y, width: Math.max(2, X(Math.min(r.t, x1)) - xa), height: LANE - 3, rx: 2, fill: "var(--calm)", "fill-opacity": 0.25 }));
    svg.append(sv("rect", { x: xa, y, width: Math.max(2, X(Math.min(rc, x1)) - xa), height: LANE - 3, rx: 2, fill: "var(--calm)", "fill-opacity": 0.8 }));
  }
  const work = a.summary.work ? a.summary.work.blocks : [];
  for (const b of work) {
    if (b.end < x0 || b.start > x1) continue;
    const xa = X(Math.max(b.start, x0));
    svg.append(sv("rect", { x: xa, y: laneY + LANE * 2 + 1, width: Math.max(2, X(Math.min(b.end, x1)) - xa), height: LANE - 3, rx: 2,
      fill: "var(--work)", "fill-opacity": b.kind === "assumed" ? 0.35 : 0.85 }));
  }
  // hover layer: crosshair + one tooltip
  const cross = sv("line", { y1: M.t, y2: laneY + LANE * LANES, stroke: "var(--ink-2)", "stroke-width": 1, visibility: "hidden" });
  svg.append(cross);
  const hit = sv("rect", { x: M.l, y: M.t, width: W - M.l - M.r, height: laneY + LANE * LANES - M.t, fill: "transparent" });
  svg.append(hit);
  const onMove = (e: any) => {
    const r = svg.getBoundingClientRect(), px = e.clientX - r.left, py = e.clientY - r.top;
    const t = x0 + ((px - M.l) / (W - M.l - M.r)) * (x1 - x0);
    cross.setAttribute("x1", String(px)); cross.setAttribute("x2", String(px)); cross.setAttribute("visibility", "visible");
    const near = a.launches.filter((o: any) => Math.abs(X(o.t) - px) <= 12);
    const inLanes = py > laneY - 2;
    showTip(e, (box) => {
      box.append(el("div", { class: "t" }, fmtT(t)));
      const lv = levelAt(a.curve, t);
      if (lv != null) tipLine(box, `${Math.round(lv)}`, `level · ${bandOf(lv)}`, "var(--ink)");
      if (cmpPts) { const cv = levelAt(cmpPts, t); if (cv != null) tipLine(box, `${Math.round(cv)}`, `level · ${cmp!.short}`, "var(--ink-2)"); }
      if (inLanes) {
        const s = a.sessions.find((x: any) => isApp(x.app) && t >= x.start - MIN && t <= x.end + MIN);
        const wb = work.find((x: any) => t >= x.start && t <= x.end);
        if (wb) { const d = el("div", { class: "ln" }); d.append(el("div", { class: "big" }, `Office work · ${fmtMin(wb.minutes)}`), el("div", { class: "t" }, `${fmtT(wb.start)}–${fmtT(wb.end)} · ${wb.kind}`)); box.append(d); }
        if (s) { const d = el("div", { class: "ln" }); d.append(el("div", { class: "big" }, `${s.app} · ${fmtMin(s.minutes)}`), el("div", { class: "t" }, `${fmtT(s.start)}–${fmtT(s.end)} · ${s.endedBy === "default" ? "assumed length (the end wasn't seen)" : `ended by ${s.endedBy}`}${s.refund ? ` · glance refund ${s.refund}` : ""}`)); box.append(d); }
        const rr = a.rests.find((x: any) => t >= x.t - x.minutes * MIN && t <= x.t);
        if (rr) { const d = el("div", { class: "ln" }); d.append(el("div", { class: "big" }, `${rr.kind === "auto_break" ? "Idle break" : rr.kind === "wake" ? "Sleep" : "Break"} · ${fmtMin(rr.minutes)}`), el("div", { class: "t" }, `${rr.credited != null ? `${fmtMin(rr.credited)} credited${rr.capped ? " (capped)" : ""} · ` : ""}level ${rr.before} → ${rr.after}`)); box.append(d); }
      }
      for (const o of near.slice(0, 6)) {
        const d = el("div", { class: "ln" });
        d.append(el("div", { class: "big" }, `${o.app} · ${o.mode === "default" ? "default" : `mode ${o.mode}`}`));
        d.append(el("div", { class: "t" }, `${fmtT(o.t)} · ${o.label}`));
        d.append(el("div", {}, `${signed(o.points)} points (weight ${o.weight}) · level ${o.before} → ${o.after}${o.sw ? ` · switching +${o.sw}` : ""}${o.ck ? ` · checking loop +${o.ck}` : ""}`));
        if (o.session) d.append(el("div", { class: "t" }, `in app ${fmtMin(o.session.minutes)} (${o.session.endedBy})${o.session.refund ? ` · glance refund ${o.session.refund}` : ""}`));
        box.append(d);
      }
      if (near.length > 6) box.append(el("div", { class: "t" }, `+${near.length - 6} more launches here`));
    });
  };
  hit.addEventListener("pointermove", onMove); hit.addEventListener("pointerdown", onMove);
  hit.addEventListener("pointerleave", () => { cross.setAttribute("visibility", "hidden"); hideTip(); });
  wrap.append(svg);
  // legend
  const lg = $("tlLegend"); lg.replaceChildren();
  for (const b of BAND_NAMES) { const c = el("span", { class: "chip" }); const sw = el("span", { class: "sw" }); sw.style.background = bandColor(b); c.append(sw, b); lg.append(c); }
  const mk = (w: any, txt: any) => { const c = el("span", { class: "chip" }); const s = sv("svg", { width: 12, height: 12 }); s.append(sv("path", { d: markerPath(w, 6, 6, 5), fill: kindColor(w) })); c.append(s, txt); lg.append(c); };
  mk(1, "stimulating launch"); mk(-1, "calming"); mk(0, "neutral / log");
  if (cmpPts) { const c = el("span", { class: "chip" }); const k = el("span", { class: "key" }); k.style.borderTop = "2px dashed var(--ink-2)"; k.style.height = "0"; c.append(k, cmp!.short); lg.append(c); }
  { const c = el("span", { class: "chip" }); const s2 = el("span", { class: "sw" }); s2.style.background = "var(--work)"; c.append(s2, "office work (Back to work)"); lg.append(c); }
  const n = el("span", { class: "chip" }); const ns = el("span", { class: "sw" }); ns.style.background = "var(--night)"; ns.style.outline = "1px solid var(--ring)"; n.append(ns, "late night ×1.5"); lg.append(n);
  // table view of every launch
  const tb = el("table"); const hd = el("tr");
  for (const h of ["Time", "App", "Mode", "Points", "Level", "In app"]) hd.append(el("th", h === "Points" || h === "Level" ? { class: "n" } : {}, h));
  tb.append(hd);
  for (const o of a.launches) {
    const tr = el("tr");
    tr.append(el("td", {}, fmtT(o.t)), el("td", {}, o.app), el("td", {}, o.mode === "default" ? o.label : `${o.mode} · ${o.label}`),
      el("td", { class: "n" }, signed(o.points)), el("td", { class: "n" }, `${o.before} → ${o.after}`), el("td", {}, o.session ? fmtMin(o.session.minutes) : "–"));
    tb.append(tr);
  }
  $("launchTable").replaceChildren(tb);
}

function renderBandBars(rep: Report, a: Analysis, cmp: Comparison | null) {
  const box = $("bandBars"); box.replaceChildren();
  const rowsData = [{ name: "This day", m: a.bandMinutes }];
  if (cmp && cmp.summary) rowsData.push({ name: cmp.short, m: { calm: cmp.summary.calmMin, steady: cmp.summary.steadyMin, loaded: cmp.summary.loadedMin, frayed: cmp.summary.frayedMin } });
  for (const r of rowsData) {
    const total = sum(BAND_NAMES, (b) => r.m[b] || 0) || 1;
    box.append(el("div", { class: "muted" }, `${r.name} · ${fmtMin(total)} between first and last use`));
    const bar = el("div"); bar.style.cssText = "display:flex;gap:2px;height:22px;margin:4px 0 10px";
    for (const b of BAND_NAMES) {
      const v = r.m[b] || 0; if (!v) continue;
      const seg = el("div", { tabindex: "0" }); seg.style.cssText = `flex:${v};background:${bandColor(b)};border-radius:4px;min-width:3px`;
      const tipFor = (e: any) => showTip(e, (t) => { t.append(el("div", { class: "t" }, r.name)); tipLine(t, fmtMin(v), `${b} · ${Math.round((100 * v) / total)}%`, bandColor(b)); });
      seg.addEventListener("pointermove", tipFor); seg.addEventListener("pointerleave", hideTip);
      bar.append(seg);
    }
    box.append(bar);
  }
  const tb = el("table"), hd = el("tr"); hd.append(el("th", {}, "Band"));
  for (const r of rowsData) hd.append(el("th", { class: "n" }, r.name));
  tb.append(hd);
  for (const b of BAND_NAMES) {
    const tr = el("tr"); const td = el("td"); const sw = el("span", { class: "sw" }); sw.style.background = bandColor(b); td.append(sw, " ", b); tr.append(td);
    for (const r of rowsData) tr.append(el("td", { class: "n" }, fmtMin(r.m[b] || 0)));
    tb.append(tr);
  }
  box.append(tb);
}

function renderHours(rep: Report, a: Analysis, cmp: Comparison | null) {
  const box = $("hourChart"); box.replaceChildren();
  const H = a.byHour, W = Math.max(box.clientWidth || 340, 24 * 30), M = { l: 34, r: 8, t: 10, b: 22 }, PH = 170, Ht = M.t + PH + M.b;
  const maxUp = Math.max(10, ...H.map((h: any) => h.added), ...(cmp && cmp.hours ? cmp.hours.map((v) => Math.max(0, v || 0)) : []));
  const maxDn = Math.max(5, ...H.map((h: any) => -h.removed), ...(cmp && cmp.hours ? cmp.hours.map((v) => Math.max(0, -(v || 0))) : []));
  const Y = (v: any) => M.t + (maxUp / (maxUp + maxDn)) * PH - (v / (maxUp + maxDn)) * PH;
  const bw = (W - M.l - M.r) / 24, svg = sv("svg", { width: W, height: Ht, viewBox: `0 0 ${W} ${Ht}`, role: "img", "aria-label": "Launch points by hour" });
  for (const v of [maxUp, Math.round(maxUp / 2), 0, -maxDn]) {
    svg.append(sv("line", { x1: M.l, x2: W - M.r, y1: Y(v), y2: Y(v), stroke: v ? "var(--grid)" : "var(--axis)" }));
    svg.append(sv("text", { x: M.l - 5, y: Y(v) + 4, "text-anchor": "end" }, String(Math.round(v))));
  }
  H.forEach((h: any, i: any) => {
    const x = M.l + i * bw + 2, w = Math.max(2, bw - 4);
    if (h.added) svg.append(sv("path", { d: roundTop(x, Y(h.added), w, Y(0) - Y(h.added)), fill: "var(--added)" }));
    if (h.removed) svg.append(sv("path", { d: roundBottom(x, Y(0), w, Y(h.removed) - Y(0)), fill: "var(--removed)" }));
    if (cmp && cmp.hours && cmp.hours[i]) svg.append(sv("line", { x1: x - 1, x2: x + w + 1, y1: Y(cmp.hours[i]), y2: Y(cmp.hours[i]), stroke: "var(--ink-2)", "stroke-width": 2 }));
    if (i % 2 === 0) svg.append(sv("text", { x: x + w / 2, y: Ht - 6, "text-anchor": "middle" }, fmtHour(h.t)));
    const hitR = sv("rect", { x: M.l + i * bw, y: M.t, width: bw, height: PH, fill: "transparent", tabindex: "0" });
    const tipFor = (e: any) => showTip(e, (t) => {
      t.append(el("div", { class: "t" }, `${fmtT(h.t)}–${fmtT(h.t + HOUR)}`));
      tipLine(t, signed(h.net), "net points", "var(--ink)");
      if (h.added) tipLine(t, signed(h.added), "added", "var(--added)");
      if (h.removed) tipLine(t, signed(h.removed), "removed", "var(--removed)");
      if (cmp && cmp.hours) tipLine(t, signed(cmp.hours[i] || 0), `net · ${cmp.short}`, "var(--ink-2)");
      t.append(el("div", { class: "t" }, `${h.launches} launches · peak ${h.peak ?? "–"} · ${fmtMin(h.minutes)} in apps`));
    });
    hitR.addEventListener("pointermove", tipFor); hitR.addEventListener("pointerdown", tipFor); hitR.addEventListener("pointerleave", hideTip);
    svg.append(hitR);
  });
  box.append(svg);
  const tb = el("table"), hd = el("tr");
  for (const h of ["Hour", "Launches", "Net", "Peak", "In apps"].concat(cmp && cmp.hours ? [`Net · ${cmp.short}`] : [])) hd.append(el("th", h === "Hour" ? {} : { class: "n" }, h));
  tb.append(hd);
  H.forEach((h: any, i: any) => {
    if (!h.launches && !h.minutes && h.peak == null && !(cmp && cmp.hours && cmp.hours[i])) return;
    const tr = el("tr");
    tr.append(el("td", {}, fmtT(h.t)), el("td", { class: "n" }, String(h.launches)), el("td", { class: "n" }, signed(h.net)),
      el("td", { class: "n" }, h.peak == null ? "–" : String(h.peak)), el("td", { class: "n" }, h.minutes ? fmtMin(h.minutes) : "–"));
    if (cmp && cmp.hours) tr.append(el("td", { class: "n" }, signed(cmp.hours[i] || 0)));
    tb.append(tr);
  });
  $("hourTable").replaceChildren(tb);
  const lg = $("hourLegend"); lg.replaceChildren();
  for (const [c, txt] of [["var(--added)", "points added"], ["var(--removed)", "points removed (calming)"]]) { const ch = el("span", { class: "chip" }); const s = el("span", { class: "sw" }); s.style.background = c; ch.append(s, txt); lg.append(ch); }
  if (cmp && cmp.hours) { const ch = el("span", { class: "chip" }); const k = el("span", { class: "key" }); k.style.background = "var(--ink-2)"; ch.append(k, `net · ${cmp.short}`); lg.append(ch); }
}
function roundTop(x: any, y: any, w: any, h: any) { const r = Math.min(4, w / 2, h); return `M${x},${y + h} L${x},${y + r} Q${x},${y} ${x + r},${y} L${x + w - r},${y} Q${x + w},${y} ${x + w},${y + r} L${x + w},${y + h} Z`; }
function roundBottom(x: any, y: any, w: any, h: any) { const r = Math.min(4, w / 2, h); return `M${x},${y} L${x + w},${y} L${x + w},${y + h - r} Q${x + w},${y + h} ${x + w - r},${y + h} L${x + r},${y + h} Q${x},${y + h} ${x},${y + h - r} Z`; }

function renderApps(a: Analysis) {
  const box = $("apps"); box.replaceChildren();
  const max = Math.max(1, ...a.byApp.map((x: any) => Math.abs(x.net)));
  const tb = el("table"), hd = el("tr");
  for (const h of ["App", "", "Net", "Launches", "Time"]) hd.append(el("th", h === "App" || h === "" ? {} : { class: "n" }, h));
  tb.append(hd);
  for (const x of a.byApp) {
    const tr = el("tr"), bar = el("div"); const tdBar = el("td"); tdBar.style.width = "40%";
    bar.style.cssText = `height:10px;border-radius:0 4px 4px 0;width:${Math.max(2, (100 * Math.abs(x.net)) / max)}%;background:${x.net > 0 ? "var(--added)" : x.net < 0 ? "var(--removed)" : "var(--neutral)"}`;
    tdBar.append(bar);
    tr.append(el("td", {}, x.app), tdBar, el("td", { class: "n" }, signed(x.net)), el("td", { class: "n" }, String(x.launches)),
      el("td", { class: "n" }, (x.minutes ? fmtMin(x.minutes) : x.assumed ? "" : x.noSession ? "not logged" : "~0")
        + (x.assumed ? `${x.minutes ? " + " : ""}${fmtMin(x.assumed)} assumed` : "")));
    tb.append(tr);
  }
  box.append(tb);
}

function renderFeels(a: Analysis) {
  const box = $("feels"); box.replaceChildren();
  if (!a.feels.length) { box.append(el("div", { class: "muted" }, "No check-ins this day.")); return; }
  const S = 220, M = 28, svg = sv("svg", { width: S + M + 10, height: S + M + 10, role: "img", "aria-label": "Check-ins: tracker against felt" });
  const X = (v: any) => M + (v / 100) * S, Y = (v: any) => S - (v / 100) * S + 6;
  for (const v of [0, 25, 50, 75, 100]) {
    svg.append(sv("line", { x1: X(0), x2: X(100), y1: Y(v), y2: Y(v), stroke: v ? "var(--grid)" : "var(--axis)" }));
    svg.append(sv("text", { x: M - 5, y: Y(v) + 4, "text-anchor": "end" }, String(v)));
    svg.append(sv("text", { x: X(v), y: S + 22, "text-anchor": "middle" }, String(v)));
  }
  svg.append(sv("line", { x1: X(0), y1: Y(0), x2: X(100), y2: Y(100), stroke: "var(--axis)" }));
  svg.append(sv("text", { x: X(100), y: S + 34, "text-anchor": "end" }, "tracker →"));
  svg.append(sv("text", { x: X(0) + 4, y: Y(100) + 10 }, "felt ↑"));
  for (const f of a.feels) {
    svg.append(sv("circle", { cx: X(f.computed), cy: Y(f.felt), r: 5, fill: "var(--ink)", stroke: "var(--surface)", "stroke-width": 2 }));
    const hitC = sv("circle", { cx: X(f.computed), cy: Y(f.felt), r: 12, fill: "transparent", tabindex: "0" });
    const tipFor = (e: any) => showTip(e, (t) => { t.append(el("div", { class: "t" }, `${fmtT(f.t)} · ${f.source}`)); tipLine(t, String(f.felt), "felt"); tipLine(t, String(f.computed), "tracker"); tipLine(t, signed(f.gap, 0), "gap"); });
    hitC.addEventListener("pointermove", tipFor); hitC.addEventListener("pointerdown", tipFor); hitC.addEventListener("pointerleave", hideTip);
    svg.append(hitC);
  }
  box.append(svg, el("div", { class: "muted" }, "Dots above the line: you felt more than the tracker said; below: less."));
  const tb = el("table"), hd = el("tr");
  for (const h of ["Time", "Felt", "Tracker", "Gap", "Source"]) hd.append(el("th", h === "Time" || h === "Source" ? {} : { class: "n" }, h));
  tb.append(hd);
  for (const f of a.feels) { const tr = el("tr"); tr.append(el("td", {}, fmtT(f.t)), el("td", { class: "n" }, String(f.felt)), el("td", { class: "n" }, String(f.computed)), el("td", { class: "n" }, signed(f.gap, 0)), el("td", {}, f.source)); tb.append(tr); }
  box.append(tb);
}

function renderDims(rep: Report, a: Analysis, day: string) {
  const box = $("dims"); box.replaceChildren();
  for (const d of a.dims) {
    const row = el("div", { class: "check" });
    row.append(el("span", { class: "box" + (d.done ? " on" : ""), "aria-label": d.done ? "done" : "not done" }, d.done ? "✓" : ""));
    const txt = el("div"); txt.append(el("div", { class: "big" }, `${d.name} dimension${d.done ? " done" : ""}`),
      el("div", { class: "muted" }, `${d.what}${d.need > 1 ? ` · ${d.count} of ${d.need}${d.key === "social" ? " messages" : ""}${d.calls ? ` · ${d.calls} call${d.calls > 1 ? "s" : ""}` : ""}` : d.count ? ` · ${d.count}×` : ""}`));
    row.append(txt); box.append(row);
  }
  // last 7 days grid
  const days = [...rep.days.keys()].filter((k) => k <= day).sort().slice(-7);
  const g = el("div", { class: "grid7", style: `grid-template-columns:auto repeat(${days.length}, 1fr)` });
  g.append(el("div"));
  for (const k of days) g.append(el("div", { class: "muted", style: "text-align:center" }, new Date(dayStartOf(k)).toLocaleDateString("en-US", { weekday: "narrow" })));
  for (const d of DIMENSIONS) {
    g.append(el("div", { class: "muted" }, d.name));
    for (const k of days) { const done = rep.analysisFor(k).dims.find((x: any) => x.key === d.key).done; g.append(el("div", { class: "c" + (done ? " on" : ""), title: `${fmtDay(k)}: ${done ? "done" : "not done"}` }, done ? "✓" : "")); }
  }
  $("dims7").replaceChildren(g);
}

function renderNudges(a: Analysis) {
  const box = $("nudges"); box.replaceChildren();
  if (!a.nudges.length) { box.append(el("div", { class: "muted" }, "No nudges this day.")); return; }
  const tb = el("table"), hd = el("tr");
  for (const h of ["Time", "Reason", "Outcome"]) hd.append(el("th", {}, h));
  tb.append(hd);
  for (const n of a.nudges) {
    const tr = el("tr"), oc = el("td"), followed = ["break", "calming", "roulette"].includes(n.outcome);
    oc.append(el("span", { class: "chip" }, `${followed ? "✓ followed: " : ""}${n.outcome}${n.responseMin != null ? ` · ${n.responseMin} min` : ""}`));
    tr.append(el("td", {}, fmtT(n.t)), el("td", {}, n.reason.replace(/_/g, " ")), oc); tb.append(tr);
  }
  box.append(tb);
}

function renderCompare(rep: Report, a: Analysis, cmp: Comparison | null) {
  const box = $("compareTable"); box.replaceChildren();
  $("compareSection").hidden = !cmp;
  if (!cmp) return;
  const s = rep.numbers(a), c = cmp.summary;
  const rows = [["Launches", "launches"], ["Net launch points", "net"], ["Points added", "added"], ["Points removed", "removed"], ["Glance refunds", "glance"],
    ["After refunds", "effective"], ["Peak level", "peakLevel"], ["Time in apps (min)", "timeInApps"], ["Office work (min)", "officeMin"], ["Quad 2 time (min)", "quad2Min"], ["Frayed launches", "frayed"],
    ["Minutes frayed", "frayedMin"], ["Minutes loaded", "loadedMin"], ["Idle breaks", "idleBreaks"], ["Manual breaks", "manualBreaks"], ["Check-ins", "checkins"], ["Dimensions done", "dimsDone"]];
  const tb = el("table"), hd = el("tr");
  for (const h of ["", fmtDay(a.day), cmp.short, "Difference"]) hd.append(el("th", h ? { class: "n" } : {}, h));
  tb.append(hd);
  for (const [name, k] of rows) {
    const v = s[k], cv = c[k], tr = el("tr");
    tr.append(el("td", {}, name), el("td", { class: "n" }, v == null ? "–" : String(r1(v))), el("td", { class: "n" }, cv == null ? "–" : String(r1(cv))),
      el("td", { class: "n" }, v == null || cv == null ? "–" : signed(v - cv)));
    tb.append(tr);
  }
  box.append(tb);
}

/** Draw a whole day. The page (app/(report)/report/page.tsx) holds the empty boxes with these ids. */
export function drawReport(rep: Report, a: Analysis, cmp: Comparison | null) {
  a.dims = rep.dimsOf(a.launches); a.summary.dimsDone = a.dims.filter((d: any) => d.done).length; // current rules, even for an older save
  renderTiles(rep, a, cmp); renderTimeline(rep, a, cmp); renderBandBars(rep, a, cmp); renderDims(rep, a, a.day); renderHours(rep, a, cmp);
  renderApps(a); renderFeels(a); renderNudges(a); renderCompare(rep, a, cmp);
  const moments = rep.keyMoments(a);
  $("moments").replaceChildren(...moments.map((m) => { const li = el("li"); li.append(el("span", { class: "tm" }, fmtT(m.t)), m.text); return li; }));
  if (!moments.length) $("moments").append(el("li", { class: "muted" }, "Nothing stood out."));
  const list = (id: string, items: string[]) => $(id).replaceChildren(...items.map((t) => el("li", {}, t)));
  list("takeaways", rep.takeaways(a, cmp)); // a comparison line is added only when a comparison is picked
  list("problems", a.problems);
}
