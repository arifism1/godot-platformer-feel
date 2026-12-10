// Reads results/raw/*.json (written by bench/bench.gd) and writes
// results/summary.json, results/tables.md and SVG charts. Every number in the
// outputs comes from the raw files; nothing is typed in by hand.
//   node tools/summarize.mjs [--raw results/raw] [--out results]
import { readFileSync, writeFileSync, readdirSync, mkdirSync, existsSync } from 'node:fs';
import { join } from 'node:path';
import { bootstrapCI, fmtCI, mdTable, mean } from './stats.mjs';
import { heatmap, lineChart, groupedBars, barChart } from './svgchart.mjs';

const args = process.argv.slice(2);
const arg = (name, def) => (args.includes(name) ? args[args.indexOf(name) + 1] : def);
const RAW = arg('--raw', 'results/raw');
const OUT = arg('--out', 'results');
const TUNING = [1, 2, 3];
const HELD_OUT = [101, 102, 103];
const KNEE_PP = 0.02; // a window pair is "as good as the best" within 2 percentage points
const TICK_MS = 1000 / 60;

mkdirSync(OUT, { recursive: true });
const files = existsSync(RAW) ? readdirSync(RAW).filter((f) => f.endsWith('.json')) : [];
const load = (prefix) => files.filter((f) => f.startsWith(prefix)).map((f) => JSON.parse(readFileSync(join(RAW, f), 'utf8')));
const exp1 = load('exp1_').sort((a, b) => a.seed - b.seed);
const exp2 = load('exp2_').sort((a, b) => a.seed - b.seed);
const exp3 = load('exp3_').sort((a, b) => a.seed - b.seed);
if (!exp1.length && !exp2.length && !exp3.length) {
  console.error(`no raw results in ${RAW}`);
  process.exit(1);
}

const pct = (v, d = 1) => (Number.isFinite(v) ? `${(v * 100).toFixed(d)}%` : 'n/a');
const ciPct = (s) => (s && s.n ? (s.n < 2 ? pct(s.mean) : `${pct(s.mean)} [${pct(s.lo)}, ${pct(s.hi)}]`) : 'n/a');
const ci = (xs, digits = 2) => (xs.length ? fmtCI(bootstrapCI(xs), digits) : 'n/a');
const ms = (ticks) => Math.round(ticks * TICK_MS);
const seedsOf = (runs, set) => runs.filter((r) => set.includes(r.seed));

const headline = [];
const tables = [];
const charts = [];
const decisions = [];
const svg = (file, title, content) => {
  writeFileSync(join(OUT, file), content);
  charts.push({ file, title });
};

// ------------------------------------------------------------ experiment 1
if (exp1.length) {
  const W = exp1[0].windows;
  const cellKey = (c, b) => `${c}_${b}`;
  const perSeed = (runs, c, b) => runs.map((r) => r.cells.find((x) => x.coyote === c && x.buffer === b).success);
  const tune = seedsOf(exp1, TUNING);
  const held = seedsOf(exp1, HELD_OUT);
  const tuneRuns = tune.length ? tune : exp1; // --quick output has seed 1 only
  const stat = {};
  for (const c of W) for (const b of W) {
    stat[cellKey(c, b)] = {
      c, b,
      tune: bootstrapCI(perSeed(tuneRuns, c, b)),
      held: held.length ? bootstrapCI(perSeed(held, c, b)) : null,
    };
  }
  const cells = Object.values(stat);
  // Knee rule, tuning seeds only: smallest total window within KNEE_PP of the best cell;
  // ties go to the smaller coyote window (it is the one that extends reach).
  const best = cells.reduce((a, x) => (x.tune.mean > a.tune.mean ? x : a));
  const chosen = cells
    .filter((x) => x.tune.mean >= best.tune.mean - KNEE_PP)
    .sort((x, y) => x.c + x.b - (y.c + y.b) || x.c - y.c || x.b - y.b)[0];
  const none = stat[cellKey(0, 0)];
  const reach = exp1[0].reach;
  const bcost = exp1[0].buffer_cost;
  const reachOf = (c) => reach.find((r) => r.coyote === c).extra_reach_px;
  const lossOf = (b) => bcost.find((r) => r.buffer === b).apex_loss_px;
  let heldBest = null;
  let agree = null;
  if (held.length) {
    heldBest = cells.reduce((a, x) => (x.held.mean > a.held.mean ? x : a));
    agree = chosen.held.mean >= heldBest.held.mean - KNEE_PP;
  }
  const evalSet = held.length ? 'held' : 'tune';
  const evalName = held.length ? 'held-out seeds' : 'tuning seeds';

  headline.push({
    label: 'Chosen jump windows',
    value: `coyote ${chosen.c} / buffer ${chosen.b} ticks`,
    detail: `${ms(chosen.c)} ms / ${ms(chosen.b)} ms at 60 Hz; knee of the sweep on tuning seeds, ${held.length ? (agree ? 'confirmed' : 'not confirmed') + ' on held-out seeds' : 'held-out seeds pending'}`,
  });
  headline.push({
    label: 'Hard-jump success',
    value: `${pct(none[evalSet].mean)} → ${pct(chosen[evalSet].mean)}`,
    detail: `no windows vs chosen windows, ${evalName}, ${exp1[0].attempts_per_jump} bot attempts per hard jump per seed, σ = ${exp1[0].bot.sigma_ms} ms`,
  });

  tables.push({
    title: `Hard-jump success rate by coyote (rows) × buffer (columns), ticks, mean of tuning seeds ${tuneRuns.map((r) => r.seed).join(', ')}`,
    columns: ['coyote \\ buffer', ...W.map(String)],
    rows: W.map((c) => [String(c), ...W.map((b) => pct(stat[cellKey(c, b)].tune.mean))]),
  });
  const showCells = [none, chosen, best, stat[cellKey(W.at(-1), W.at(-1))]].filter((x, i, a) => a.indexOf(x) === i);
  tables.push({
    title: 'Window pairs compared (mean [95% bootstrap CI] over seeds)',
    columns: ['Coyote / buffer (ticks)', 'Success, tuning seeds', 'Success, held-out seeds', 'Extra ledge reach (px)', 'Buffered jump apex loss (px)'],
    rows: showCells.map((x) => [
      `${x.c} / ${x.b}${x === chosen ? ' (chosen)' : x === best ? ' (best)' : ''}`,
      ciPct(x.tune), x.held ? ciPct(x.held) : 'n/a', reachOf(x.c).toFixed(1), lossOf(x.b).toFixed(1),
    ]),
  });
  const jumps = exp1[0].hard_jumps;
  const runsFor = held.length ? held : tuneRuns;
  const perJump = (x, i) => mean(runsFor.map((r) => r.cells.find((q) => q.coyote === x.c && q.buffer === x.b).per_jump[i]));
  tables.push({
    title: `Success per hard jump, ${evalName}`,
    columns: ['Hard jump', 'Jumps (kind)', 'No windows', `Chosen ${chosen.c}/${chosen.b}`],
    rows: jumps.map((j, i) => [j.id, j.kinds.join(' → '), pct(perJump(none, i)), pct(perJump(chosen, i))]),
  });
  tables.push({
    title: 'What large windows cost (deterministic, same for every seed)',
    columns: ['Window (ticks)', 'Coyote: extra ledge reach (px)', 'Buffer: apex loss of a buffered press (px)'],
    rows: W.map((w) => [String(w), reachOf(w).toFixed(1), lossOf(w).toFixed(1)]),
  });

  svg('success_heatmap.svg', 'Hard-jump success by coyote × buffer window', heatmap({
    title: 'Hard-jump success rate',
    subtitle: `Mean over tuning seeds; outlined: chosen knee (coyote ${chosen.c}, buffer ${chosen.b})`,
    xLabel: 'jump buffer (ticks @ 60 Hz)', yLabel: 'coyote time (ticks)',
    xs: W, ys: W, values: W.map((c) => W.map((b) => stat[cellKey(c, b)].tune.mean)),
    fmt: (v) => `${Math.round(v * 100)}`, min: 0, max: 1,
    highlight: { xi: W.indexOf(chosen.b), yi: W.indexOf(chosen.c) },
  }));
  const allRuns = exp1;
  const line = (fn) => W.map((w) => { const s = bootstrapCI(allRuns.map((r) => fn(r, w))); return { x: w, y: s.mean * 100, lo: s.lo * 100, hi: s.hi * 100 }; });
  const cellOf = (r, c, b) => r.cells.find((x) => x.coyote === c && x.buffer === b).success;
  svg('success_vs_window.svg', 'Success vs window size', lineChart({
    title: 'Hard-jump success vs window size',
    subtitle: `All ${allRuns.length} seed(s), mean with 95% bootstrap CI`,
    xLabel: 'window (ticks @ 60 Hz)', yLabel: 'success %',
    series: [
      { name: 'coyote only', points: line((r, w) => cellOf(r, w, 0)) },
      { name: 'buffer only', points: line((r, w) => cellOf(r, 0, w)) },
      { name: 'both = w', points: line((r, w) => cellOf(r, w, w)) },
    ],
    yMin: 0, xTicks: W,
  }));
  svg('window_cost.svg', 'What large windows cost', lineChart({
    title: 'Cost of large windows',
    subtitle: 'Extra ledge reach from late coyote jumps; apex lost by buffered presses',
    xLabel: 'window (ticks @ 60 Hz)', yLabel: 'px',
    series: [
      { name: 'coyote: extra reach', points: W.map((w) => ({ x: w, y: reachOf(w) })) },
      { name: 'buffer: apex loss', points: W.map((w) => ({ x: w, y: lossOf(w) })) },
    ],
    yMin: 0, xTicks: W,
  }));

  decisions.push({
    title: 'Coyote time and jump buffer',
    choice: `coyote ${chosen.c} ticks (${ms(chosen.c)} ms), buffer ${chosen.b} ticks (${ms(chosen.b)} ms)`,
    evidence: [
      `Knee rule on tuning seeds: smallest total window within ${KNEE_PP * 100} pp of the best cell (coyote ${best.c} / buffer ${best.b}: ${ciPct(best.tune)}).`,
      `Chosen cell: ${ciPct(chosen.tune)} vs ${ciPct(none.tune)} with no windows.`,
      held.length
        ? `Held-out seeds: ${ciPct(chosen.held)} vs held-out best ${ciPct(heldBest.held)} (coyote ${heldBest.c} / buffer ${heldBest.b}); ${agree ? 'the held-out seeds agree' : 'the held-out seeds do not agree'}.`
        : 'Held-out seeds not run yet.',
      `Cost: +${reachOf(chosen.c).toFixed(1)} px of ledge reach${chosen.c < W.at(-1) ? ` (vs +${reachOf(W.at(-1)).toFixed(1)} px at ${W.at(-1)} ticks)` : ''}, ${lossOf(chosen.b).toFixed(1)} px lower apex for a buffered press${chosen.b < W.at(-1) ? ` (vs ${lossOf(W.at(-1)).toFixed(1)} px at ${W.at(-1)} ticks)` : ''}.`,
    ].join(' '),
  });
}

// ------------------------------------------------------------ experiment 2
if (exp2.length) {
  const modes = exp2[0].modes;
  const fpsList = exp2[0].fps;
  const label = { fixed_interp: 'fixed 60 Hz + interpolation', fixed: 'fixed 60 Hz, no interpolation', variable: 'variable dt' };
  const pick = (r, list, mode, fps) => list.find((x) => x.mode === mode && x.fps === fps);
  const vals = (mode, fps, key) => exp2.map((r) => pick(r, r.runs, mode, fps)[key]);
  const rvals = (mode, fps, key) => exp2.map((r) => pick(r, r.replay.runs, mode, fps)[key]);
  const rows = [];
  for (const mode of modes) for (const fps of fpsList) {
    const matches = rvals(mode, fps, 'hash_match_rate');
    rows.push([
      label[mode], String(fps), ci(vals(mode, fps, 'vel_sd')), ci(vals(mode, fps, 'apex_mean')), ci(vals(mode, fps, 'apex_sd'), 3),
      pct(mean(matches), 0), ci(rvals(mode, fps, 'divergence_px_mean'), 3),
    ]);
  }
  tables.push({
    title: `Game loop modes with jittered frame times (mean [95% CI] over ${exp2.length} seed(s), ${exp2[0].runs[0].reps} runs each)`,
    columns: ['Loop', 'Render fps', 'On-screen speed SD (px/s)', 'Jump apex (px)', 'Apex SD within fps (px)', 'Replay hash match', 'Replay divergence (px)'],
    rows,
  });
  const allMatch = (mode) => fpsList.every((f) => rvals(mode, f, 'hash_match_rate').every((v) => v === 1));
  tables.push({
    title: `Replay determinism: one ${exp2[0].replay.ticks}-tick recording (${exp2[0].replay.reference}) played back at each fps; reference hash per seed`,
    columns: ['Seed', 'Reference hash', ...modes.flatMap((m) => fpsList.map((f) => `${label[m]} @ ${f}`))],
    rows: exp2.map((r) => [String(r.seed), r.replay.reference_hash, ...modes.flatMap((m) => fpsList.map((f) => {
      const x = pick(r, r.replay.runs, m, f);
      return x.hash_match_rate === 1 ? 'match' : `differs (${x.divergence_px_max.toFixed(2)} px max)`;
    }))]),
  });

  svg('jitter_by_mode.svg', 'On-screen speed jitter by loop mode and fps', groupedBars({
    title: 'On-screen speed jitter while running at constant speed',
    subtitle: `Std dev of displayed speed (px/s), frame-time jitter ${exp2[0].frame_jitter_sd * 100}% SD, mean over seeds`,
    categories: fpsList.map((f) => `${f} fps`),
    series: modes.map((m) => ({ name: label[m], values: fpsList.map((f) => mean(vals(m, f, 'vel_sd'))) })),
    yLabel: 'px/s',
  }));
  svg('apex_by_fps.svg', 'Jump apex height by loop mode and fps', groupedBars({
    title: 'Same jump, different frame rates: apex height',
    subtitle: 'Mean apex (px) over seeds; fixed step is identical at every fps',
    categories: fpsList.map((f) => `${f} fps`),
    series: modes.filter((m) => m !== 'fixed').map((m) => ({ name: label[m], values: fpsList.map((f) => mean(vals(m, f, 'apex_mean'))) })),
    yLabel: 'px',
  }));

  // Choice: among modes whose replays always match, the one with the least on-screen jitter at the highest fps.
  const topFps = fpsList.at(-1);
  const deterministic = modes.filter(allMatch);
  const jitterAt = (m) => mean(vals(m, topFps, 'vel_sd'));
  const pickMode = (deterministic.length ? deterministic : modes).sort((a, b) => jitterAt(a) - jitterAt(b))[0];
  const varApex = fpsList.map((f) => mean(vals('variable', f, 'apex_mean')));
  const fixApex = fpsList.map((f) => mean(vals('fixed_interp', f, 'apex_mean')));
  const nRuns = exp2.length * fpsList.length;
  const matchCount = (m) => fpsList.reduce((a, f) => a + rvals(m, f, 'hash_match_rate').filter((v) => v === 1).length, 0);
  const maxDiv = Math.max(...fpsList.flatMap((f) => exp2.map((r) => pick(r, r.replay.runs, 'variable', f).divergence_px_max)));
  headline.push({
    label: 'Replay determinism',
    value: `${matchCount('fixed_interp')}/${nRuns} fixed-step replays match`,
    detail: `same end-state hash at ${fpsList.join('/')} fps with jittered frames; variable dt matched ${matchCount('variable')}/${nRuns} (up to ${maxDiv.toFixed(2)} px off)`,
  });
  decisions.push({
    title: 'Game loop',
    choice: label[pickMode],
    evidence: [
      `Rule: among loops whose replays reproduce the recorded hash at every fps, pick the least on-screen speed jitter at ${topFps} fps.`,
      `Speed SD at ${topFps} fps: interpolated ${ci(vals('fixed_interp', topFps, 'vel_sd'))} px/s, no interpolation ${ci(vals('fixed', topFps, 'vel_sd'))} px/s, variable dt ${ci(vals('variable', topFps, 'vel_sd'))} px/s.`,
      `Replay hash matches: fixed step ${matchCount('fixed_interp')}/${nRuns}, variable dt ${matchCount('variable')}/${nRuns} (max divergence ${maxDiv.toFixed(2)} px).`,
      `Variable-dt apex ranges ${Math.min(...varApex).toFixed(2)}–${Math.max(...varApex).toFixed(2)} px across ${fpsList.join('/')} fps; fixed step ${Math.min(...fixApex).toFixed(2)}–${Math.max(...fixApex).toFixed(2)} px.`,
    ].join(' '),
  });
}

// ------------------------------------------------------------ experiment 3
if (exp3.length) {
  const tune3 = seedsOf(exp3, TUNING).length ? seedsOf(exp3, TUNING) : exp3;
  const held3 = seedsOf(exp3, HELD_OUT);
  const lv = exp3[0].levels;
  const rate = (runs, i) => runs.map((r) => r.levels[i].clear_rate);
  const hardest = (runs, i) => runs.map((r) => Math.min(...r.levels[i].jumps.map((j) => j.clear_rate).filter(Number.isFinite)));
  const sec = (t) => (t / 60).toFixed(2);
  tables.push({
    title: `Level difficulty: seeded bot replays each level's solver plan with σ = ${exp3[0].bot.sigma_ms} ms press error, no deaths allowed (${exp3[0].levels[0].attempts} attempts per level per seed)`,
    columns: ['Level', 'Theme', 'Clear rate, tuning seeds', 'Clear rate, held-out seeds', 'Hardest jump clear rate', 'Solver time (s)', 'Gold / silver / bronze (s)'],
    rows: lv.map((l, i) => [l.name, l.theme, ciPct(bootstrapCI(rate(tune3, i))), held3.length ? ciPct(bootstrapCI(rate(held3, i))) : 'n/a',
      ciPct(bootstrapCI(hardest(exp3, i))), sec(l.par_ticks), l.medal_seconds.join(' / ')]),
  });
  svg('level_difficulty.svg', 'Level clear rate (difficulty curve)', barChart({
    title: 'Difficulty curve: bot clear rate per level',
    subtitle: `All ${exp3.length} seed(s), mean with 95% bootstrap CI; play order top to bottom`,
    unit: 'clear rate %',
    bars: lv.map((l, i) => { const c = bootstrapCI(rate(exp3, i)); return { label: l.name, mean: c.mean * 100, lo: c.lo * 100, hi: c.hi * 100 }; }),
  }));
  // Order check, tuning seeds only. Within each world, after its intro level, each level should be
  // no easier than the one before it. Adjacent levels whose 95% CIs overlap, or whose paired
  // per-seed difference has a CI that includes 0, are a statistical tie: the shipped order (the
  // order in which mechanics are introduced) is kept. Only a clear difference counts as out of order.
  const worlds = [...new Set(lv.map((l) => l.theme))];
  const pairNotes = [];
  let consistent = true;
  for (const w of worlds) {
    const idx = lv.map((l, i) => i).filter((i) => lv[i].theme === w).slice(1);
    for (let k = 1; k < idx.length; k++) {
      const a = idx[k - 1];
      const b = idx[k];
      const ca = bootstrapCI(rate(tune3, a));
      const cb = bootstrapCI(rate(tune3, b));
      const diff = bootstrapCI(tune3.map((r) => r.levels[b].clear_rate - r.levels[a].clear_rate));
      const overlap = ca.lo <= cb.hi && cb.lo <= ca.hi;
      const tied = overlap || (diff.lo <= 0 && diff.hi >= 0);
      const inOrder = ca.mean >= cb.mean;
      const verdict = inOrder ? 'in order' : tied ? 'tied (CIs overlap), mechanic-introduction order kept' : 'out of order';
      if (!inOrder && !tied) consistent = false;
      pairNotes.push(`${lv[a].name} ${ciPct(ca)} then ${lv[b].name} ${ciPct(cb)}: ${verdict}`);
    }
  }
  decisions.push({
    title: 'Level order',
    choice: 'each world opens with its intro level, then easiest first by measured bot clear rate; statistical ties keep the mechanic-introduction order',
    evidence: `Tuning seeds, adjacent levels after each world's intro: ${pairNotes.join('; ')}. Shipped order ${consistent ? 'is consistent with the measurements' : 'has a clear out-of-order pair'}.` + (held3.length ? ' Held-out clear rates are reported alongside in the table.' : ''),
  });
  decisions.push({
    title: 'Medal thresholds',
    choice: `solver time × ${exp3[0].levels[0].medal_factors.join(' / ')} (gold / silver / bronze), rounded up to 0.5 s`,
    evidence: lv.map((l) => `${l.name}: solver ${sec(l.par_ticks)} s → ${l.medal_seconds.join(' / ')} s`).join('; ') + '.',
  });
}

const meta = exp1[0] ?? exp2[0] ?? exp3[0];
const summary = {
  project: 'godot-platformer-feel',
  generatedAt: new Date().toISOString(),
  seeds: { tuning: TUNING, heldOut: HELD_OUT },
  headline,
  tables,
  charts,
  decisions,
  environment: { godot: meta.godot, os: meta.os, cpu: meta.cpu, gitSha: meta.git_sha, quick: [...exp1, ...exp2, ...exp3].some((r) => r.quick) },
};
writeFileSync(join(OUT, 'summary.json'), JSON.stringify(summary, null, 2) + '\n');
const md = tables.map((t) => `### ${t.title}\n\n${mdTable(t.rows.map((r) => Object.fromEntries(t.columns.map((c, i) => [c, r[i]]))), t.columns)}\n`).join('\n');
writeFileSync(join(OUT, 'tables.md'), md);
console.log(`summary: ${headline.length} headline, ${tables.length} tables, ${charts.length} charts, ${decisions.length} decisions → ${OUT}`);
