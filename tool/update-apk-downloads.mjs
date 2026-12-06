import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname } from 'node:path';

const dataFile = 'docs/metrics/apk-downloads.json';
const chartFile = 'docs/media/apk-downloads.svg';
const dayMs = 86_400_000;
const dateString = (time) => new Date(time).toISOString().slice(0, 10);
const formatNumber = new Intl.NumberFormat('en-US').format;
const formatDay = new Intl.DateTimeFormat('en-GB', {
  day: 'numeric',
  month: 'short',
  timeZone: 'UTC',
}).format;

function loadHistory() {
  try {
    return JSON.parse(readFileSync(dataFile, 'utf8'));
  } catch (error) {
    if (error.code !== 'ENOENT') throw error;
    return { assets: {}, snapshots: [] };
  }
}

function takeSnapshot(pages, history, date) {
  if (!Array.isArray(pages) || !pages.every(Array.isArray)) {
    throw new Error('Expected paginated GitHub releases.');
  }
  const assets = { ...history.assets };
  for (const release of pages.flat()) {
    if (release.draft) continue;
    if (!Array.isArray(release.assets)) {
      throw new Error('A release has no asset list.');
    }
    for (const asset of release.assets) {
      if (asset.state !== 'uploaded' || !/\.apk$/i.test(asset.name)) continue;
      if (!Number.isSafeInteger(asset.id) ||
          !Number.isSafeInteger(asset.download_count) || asset.download_count < 0) {
        throw new Error('An APK asset has an invalid download counter.');
      }
      assets[asset.id] = Math.max(assets[asset.id] ?? 0, asset.download_count);
    }
  }
  const total = Object.values(assets).reduce((sum, count) => sum + count, 0);
  const snapshots = history.snapshots.filter((sample) => sample.date !== date);
  snapshots.push({ date, total });
  snapshots.sort((a, b) => a.date.localeCompare(b.date));
  return { assets, snapshots };
}

function recentDays(snapshots) {
  const counts = new Map(snapshots.map(({ date, total }) => [date, total]));
  const first = Date.parse(snapshots[0].date);
  const last = Date.parse(snapshots.at(-1).date);
  const start = Math.max(first, last - 29 * dayMs);
  return Array.from({ length: (last - start) / dayMs + 1 }, (_, index) => {
    const time = start + index * dayMs;
    const date = dateString(time);
    const count = counts.get(date);
    const before = counts.get(dateString(time - dayMs));
    return {
      date,
      label: formatDay(time),
      downloads: count == null || before == null ? null : count - before,
    };
  });
}

function renderChart(snapshots) {
  const latest = snapshots.at(-1);
  const days = recentDays(snapshots);
  const observed = days.filter(({ downloads }) => downloads != null);
  const firstDay = formatDay(Date.parse(snapshots[0].date));
  const latestDay = formatDay(Date.parse(latest.date));
  const left = 66;
  const right = 860;
  const top = 120;
  const bottom = 236;
  const step = (right - left) / days.length;
  const x = (index) => (left + step * (index + 0.5)).toFixed(2);
  const peak = Math.max(1, ...observed.map(({ downloads }) => downloads));
  const y = (value) => (bottom - value * (bottom - top) / peak).toFixed(2);
  const barWidth = Math.min(24, step * 0.62);
  const ticks = [...new Set([0, Math.ceil(peak / 2), peak])];
  const dateTicks = [...new Set([0, Math.floor((days.length - 1) / 2), days.length - 1])];
  const description = observed.length
    ? 'Daily increases between consecutive snapshots. Unobserved days have gaps.'
    : 'Baseline recorded; daily counts appear after consecutive snapshots.';
  const plot = observed.length
    ? ticks.map((value) => [
      '<path d="M ' + left + ' ' + y(value) + ' H ' + right + '" stroke="#413852"/>',
      '<text x="54" y="' + y(value) + '" dy=".34em" text-anchor="end" class="muted axis">' +
        formatNumber(value) + '</text>',
    ].join('\n')).join('\n') + '\n' +
      days.map(({ date, downloads }, index) => {
        if (downloads == null) return '';
        const barX = (Number(x(index)) - barWidth / 2).toFixed(2);
        const barY = downloads === 0 ? bottom - 2 : y(downloads);
        const height = Math.max(2, bottom - Number(barY)).toFixed(2);
        return '<rect x="' + barX + '" y="' + barY + '" width="' + barWidth.toFixed(2) +
          '" height="' + height + '" rx="2" fill="#b9a4ff"><title>' + date +
          ': ' + formatNumber(downloads) + ' APK downloads</title></rect>';
      }).join('\n') + '\n' +
      dateTicks.map((index) => '<text x="' + x(index) + '" y="261" text-anchor="middle" class="muted axis">' +
        days[index].label + '</text>').join('\n')
    : '<rect x="41" y="111" width="826" height="140" rx="12" fill="#211b2c" stroke="#403650"/>' +
      '<text x="454" y="173" text-anchor="middle" class="fg" font-size="19">Daily history starts with the next snapshot</text>' +
      '<text x="454" y="201" text-anchor="middle" class="muted" font-size="14">Baseline recorded on ' + firstDay + '</text>';

  return '<svg xmlns="http://www.w3.org/2000/svg" width="908" height="313" viewBox="0 0 908 313" role="img" aria-labelledby="title description">\n' +
    '<title id="title">Daily Scribefold APK downloads</title>\n' +
    '<desc id="description">' + description + ' Total downloads recorded: ' + formatNumber(latest.total) + '.</desc>\n' +
    '<style>text{font-family:system-ui,-apple-system,sans-serif}.fg{fill:#f4efff}.muted{fill:#bdb0cc}.axis{font-size:12px}</style>\n' +
    '<rect width="908" height="313" rx="20" fill="#171421"/>\n' +
    '<text x="40" y="57" class="fg" font-weight="650" font-size="27">Daily APK downloads</text>\n' +
    '<text x="41" y="83" class="muted" font-size="14">GitHub releases • Last 30 days</text>\n' +
    '<text x="867" y="58" text-anchor="end" fill="#c8b3ff" font-weight="700" font-size="36">' +
      formatNumber(latest.total) + '</text>\n' +
    '<text x="867" y="82" text-anchor="end" class="muted" font-size="13">Total APK downloads</text>\n' +
    plot + '\n' +
    '<text x="41" y="291" class="muted" font-size="12">Snapshotted ' + latestDay +
      ' (IST)</text>\n</svg>\n';
}

const history = loadHistory();
const pages = JSON.parse(readFileSync(0, 'utf8'));
// India Standard Time has a fixed UTC+05:30 offset.
const date = dateString(Date.now() + 330 * 60_000);
const updated = takeSnapshot(pages, history, date);
mkdirSync(dirname(dataFile), { recursive: true });
mkdirSync(dirname(chartFile), { recursive: true });
writeFileSync(dataFile, JSON.stringify(updated, null, 2) + '\n');
writeFileSync(chartFile, renderChart(updated.snapshots));
console.log(date + ': ' + updated.snapshots.at(-1).total + ' cumulative APK downloads');
