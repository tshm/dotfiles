import { Selection } from './selection.js';
import { View, div } from 'gpui-kit';
import { h_flex, v_flex, ScrollHandle } from 'gpui-base';
import { checking, closeOverlay, exec, focused, layoutOptions, nextCommand, panes, props, run, settings, shared, spaces, terminalRows, theme } from 'herdr';

// Match sheet-side's stronger swatches when space marks use letters.
const strong = { ansi6: '#1b8a7e', ansi3: '#c8653a', ansi4: '#3f74d9', ansi5: '#7461e0', ansi2: '#2f8f55', ansi1: '#c24f84' };

function preview(pane, t) {
  const box = v_flex().flex_1().min_w(0).h_full().overflow_hidden().rounded(8).bg(t.background).p(10);
  const terminal = pane?.shown || pane?.terminal;
  const scroll = pane?.scroll;
  const end = scroll ? scroll.offset + scroll.len : terminal && terminalRows(terminal, 0, 0)?.total;
  const count = Math.min(25, scroll?.len ?? end);
  const rows = end != null && terminalRows(terminal, end - count, count)?.rows;
  if (!rows) return box.text_color(t.muted).child('Preview unavailable');
  box.font_family(settings().font_family || 'monospace').text_size(10);
  for (const row of rows) {
    const text = row.cells.map(cell => cell.text || ' ').join('').trimEnd();
    box.child(div().flex_none().h(13).truncate().child(text));
  }
  return box;
}

export default class Switcher extends View {
  init(_, cx) {
    const p = props() || {};
    this.overlay = p.overlay;
    const history = new Map((p.visits || []).map((v, i) => [v.tab, { ...v, rank: i }]));
    const current = focused()?.tab;
    const cards = spaces().flatMap(s => s.tabs.map(t => ({ space: s.id, name: s.name, tab: t.id,
      host: s.machine || 'local', local: !s.machine, folder: s.folder,
      label: t.named ? t.name : `Tab ${t.index}`, pane: history.get(t.id)?.pane,
      rank: t.id === current ? -1 : history.get(t.id)?.rank ?? history.size })));
    cards.sort((a, b) => a.rank - b.rank);
    this.selection = new Selection(cards, p.reverse, card => this.finish(card));
    this.scroll = ScrollHandle.new();
    if (this.selection.selected) this.scroll.scroll_to_item(this.selection.at);
    this.handle = cx.focus_handle();
    if (checking()) return;
    this.handle.focus();
    cx.spawn(async cx => {
      for (;;) {
        const command = await nextCommand();
        if (this.selection.closed) return;
        this.selection.move(command === 'prev' ? -1 : 1);
        this.refresh(cx);
      }
    });
  }

  refresh(cx) {
    if (this.selection.selected) this.scroll.scroll_to_item(this.selection.at);
    cx.notify();
  }

  requestHostname(cx) {
    cx.spawn(async cx => {
      const result = await exec('hostname').catch(() => null);
      if (this.selection.closed || !result || result.code !== 0) return;
      this.selection.setHostname(result.stdout.trim());
      this.refresh(cx);
    });
  }

  finish(card) {
    closeOverlay(this.overlay);
    if (!card || !spaces().some(s => s.id === card.space && s.tabs.some(t => t.id === card.tab))) return;
    if (focused()?.space !== card.space) run('space.select', { id: card.space });
    run('tab.select', { id: card.tab });
    if (card.pane && panes().some(p => p.tab === card.tab && p.pane === card.pane))
      run('pane.focus', { pane: card.pane });
  }

  render() {
    const s = this.selection;
    const t = theme(), n = s.cards.length;
    const colors = shared('space.colors') ?? {};
    const letters = layoutOptions().space_marks === 'letter';
    const status = new Map(spaces().flatMap(s => s.tabs.map(tab => [tab.id, tab.status])));
    const byId = new Map(), first = new Map();
    for (const p of panes()) {
      byId.set(p.pane, p);
      if (!first.has(p.tab)) first.set(p.tab, p);
    }
    const list = v_flex().id('switch-list').w(440).h_full().min_h(0).overflow_y_scrollbar().mode('hover').track_scroll(this.scroll);
    let selectedPane;
    for (const c of s.cards) {
      const selected = c === s.selected, state = status.get(c.tab);
      const pane = byId.get(c.pane) ?? first.get(c.tab);
      if (selected) selectedPane = pane;
      const program = pane?.name || pane?.program?.name || pane?.mod || '';
      const key = colors[c.space] ?? 'ansi6';
      const color = key.startsWith('#') ? key : (letters && strong[key]) || t[key] || t.ansi6;
      list.child(h_flex().id(s.searching ? c.pane : c.tab).h(44).flex_none().items_center().gap(12).px(12).rounded(8).border_1()
        .border_color(selected ? t.accent : t.popover).bg(selected ? t.hover : t.popover)
        .cursor_pointer().on_click(() => s.finish(c))
        .child(div().w(6).h(26).rounded(3).flex_none().bg(color))
        .child(v_flex().w(120).flex_none()
          .child(div().truncate().font_semibold().child(c.name))
          .child(div().truncate().text_size(12).text_color(t.muted).child(c.host)))
        .child(v_flex().flex_1().min_w(0)
          .child(div().truncate().text_color(selected ? t.accent : t.foreground).child(c.label))
          .child(div().truncate().text_size(12).text_color(t.muted).child(s.searching ? c.folder : program)))
        .child(div().w(90).text_size(12).text_color(t[state] || t.muted).child(state === 'blocked' ? 'Needs you' : state || 'Terminal'))
        .child(div().w(12).text_color(t.accent).child(selected ? '›' : '')));
    }
    return v_flex().size_full().track_focus(this.handle).p(14).gap(8).bg(t.popover).text_size(13).text_color(t.foreground)
      .on_modifiers_changed(e => { if (!e.modifiers.control) s.releaseCtrl(); })
      .on_key_down((e, cx) => {
        s.key(e, panes, () => this.requestHostname(cx));
        if (!s.closed) this.refresh(cx);
        cx.stop_propagation();
      })
      .child(h_flex().h(20).flex_none().px(12).items_center()
        .child(div().flex_1().truncate().font_semibold().child(s.searching ? `Filter panes: ${s.query}│` : 'Switch tabs'))
        .child(div().text_color(t.muted).child(`${n ? s.at + 1 : 0} / ${n}`)))
      .child(h_flex().flex_1().min_h(0).gap(12).child(list).child(preview(selectedPane, t)))
      .child(div().h(20).flex_none().px(12).text_size(12).text_color(t.muted).child(s.searching
        ? 'Host, pane title or folder     Tab / ↑ ↓  Navigate     Enter  Select     Esc  Cancel'
        : 'Type to filter panes     Release Ctrl or Enter  Select     Esc  Cancel'));
  }
}
