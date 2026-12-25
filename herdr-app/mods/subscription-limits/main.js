import { View, div, svg } from 'gpui-kit';
import { h_flex, v_flex } from 'gpui-base';
import { checking, exec, layout, theme, window } from 'herdr';

// Keep credentials inside the helper, never in command arguments or mod state.
const query = `
import http.client, json, os
from pathlib import Path

home = Path(os.environ.get("CODEX_HOME") or Path.home() / ".codex")
tokens = json.loads((home / "auth.json").read_bytes())["tokens"]
headers = {"Authorization": "Bearer " + tokens["access_token"]}
if tokens.get("account_id"):
    headers["ChatGPT-Account-Id"] = tokens["account_id"]
conn = http.client.HTTPSConnection("chatgpt.com", timeout=12)
conn.request("GET", "/backend-api/wham/usage", headers=headers)
response = conn.getresponse()
if response.status != 200:
    raise SystemExit(1)
print(json.dumps(json.load(response)["rate_limit"]))
`;

async function limits() {
  const args = ['-lc', 'exec python3 -c "$1"', 'usage', query];
  const result = window()?.platform === 'windows'
    ? await exec('wsl.exe', ['-e', 'sh', ...args])
    : await exec('sh', args);
  if (result.code !== 0) throw new Error('Codex usage failed');
  const { primary_window, secondary_window } = JSON.parse(result.stdout);
  const rows = [];
  for (const w of [primary_window, secondary_window]) {
    if (!Number.isFinite(w?.used_percent)) continue;
    const hours = w.limit_window_seconds / 3600;
    const period = hours % 24 === 0 ? `${hours / 24}d` : `${hours}h`;
    rows.push({
      label: hours > 0 ? period : '',
      used: Math.max(0, Math.min(100, w.used_percent)),
      reset: w.reset_at * 1000,
    });
  }
  return rows;
}

function resetIn(reset) {
  const minutes = Math.ceil((reset - Date.now()) / 60000);
  if (!(minutes > 0)) return '';
  const hours = Math.floor(minutes / 60);
  if (hours >= 24) return `${Math.floor(hours / 24)}d ${hours % 24}h`;
  return hours ? `${hours}h ${minutes % 60}m` : `${minutes}m`;
}

function limitDetails(label, used, reset, time) {
  const title = label ? `Codex · ${label}` : 'Codex';
  const quota = `${Math.round(100 - used)}% remaining · ${Math.round(used)}% used`;
  const timing = time ? `\nReset in ${time} · ${new Date(reset).toLocaleString()}` : '';
  return `${title}\n${quota}${timing}`;
}

export default class SubscriptionLimits extends View {
  init(_, cx) {
    this.rows = [];
    this.message = 'Loading…';
    if (checking()) return;
    cx.spawn(async cx => {
      for (;;) {
        try {
          this.rows = await limits();
          this.message = 'No limits reported';
        } catch {
          this.rows = [];
          this.message = 'Codex usage unavailable';
        }
        cx.notify();
        await cx.sleep(300000);
      }
    });
  }

  render() {
    const sidebar = layout()?.children?.find(node => node.id === 'sidebar');
    const compact = sidebar?.size?.px < 160;
    const t = theme();
    const list = compact
      ? v_flex().items_center().gap(4)
      : v_flex().id('limits').flex_1().min_h(0).overflow_y_scrollbar().mode('hover');
    if (!this.rows.length) list.child(div().tooltip(this.message).child(compact ? '…' : this.message));
    const details = [];
    for (const { label, used, reset } of this.rows) {
      const color = used >= 90 ? t.ansi1 : used >= 75 ? t.ansi3 : t.accent;
      const time = resetIn(reset);
      const tip = limitDetails(label, used, reset, time);
      details.push(tip);
      const row = v_flex().tooltip(tip).accessibility_label(tip);
      if (compact) {
        list.child(row.text_color(color).child('○◔◑◕●'[Math.round((100 - used) / 25)]));
        continue;
      }
      list.child(row.h(36).flex_none().gap(4)
        .child(h_flex().items_center().gap(8)
          .child(div().flex_1().min_w(0).truncate().text_color(t.foreground).child(label))
          .child(div().child(time))
          .child(div().font_semibold().text_color(color).child(`${Math.round(used)}%`)))
        .child(div().h(4).rounded(2).bg(t.border)
          .child(div().h(4).rounded(2).w(`${used}%`).bg(color))));
    }
    const header = h_flex().items_center().tooltip(details.join('\n\n') || this.message)
      .accessibility_label('Codex')
      .child(svg('mods/subscription-limits/codex.svg').size(12).text_color(t.foreground));
    const panel = v_flex().size_full().gap(4).text_size(12).text_color(t.muted);
    if (compact) return panel.items_center().justify_center().child(header).child(list);
    return panel.px(12)
      .child(header.h(22).gap(4)
        .child(div().flex_1().truncate().font_semibold().child('Subscription limits'))
        .child(div().child('Reset · Used')))
      .child(list);
  }
}
