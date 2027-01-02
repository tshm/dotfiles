export class Selection {
  constructor(cards, reverse, onFinish) {
    this.cards = cards;
    this.onFinish = onFinish;
    this.at = 0;
    this.move(reverse ? -1 : 1);
  }

  get selected() { return this.cards[this.at]; }
  get searching() { return this.targets !== undefined; }

  move(delta) {
    const n = this.cards.length;
    if (n) this.at = (this.at + n + delta) % n;
  }

  startFilter(panes, requestHostname) {
    this.query = '';
    const tabs = new Map(this.cards.map(c => [c.tab, c]));
    this.targets = [];
    for (const p of panes) {
      const tab = tabs.get(p.tab);
      if (!tab) continue;
      const folder = (p.cwd || tab.folder).replace(/[\\/]+$/, '').split(/[\\/]/).pop();
      const title = p.name || p.title || tab.label;
      this.targets.push({ ...tab, pane: p.pane, label: title, folder,
        search: [tab.host, p.name, p.title, folder].join('\n').toLowerCase() });
    }
    this.targets.sort((a, b) => a.rank - b.rank);
    this.cards = this.targets;
    this.at = 0;
    if (this.targets.some(c => c.local)) requestHostname();
  }

  setHostname(host) {
    if (this.closed) return;
    for (const c of this.targets) {
      if (!c.local) continue;
      c.host = host;
      c.search += '\n' + host.toLowerCase();
    }
    this.filter();
  }

  filter() {
    const query = this.query.toLowerCase();
    const selected = this.selected;
    this.cards = this.targets.filter(c => c.search.includes(query));
    this.at = Math.max(0, this.cards.indexOf(selected));
  }

  key(e, panes, requestHostname) {
    if (this.closed) return;
    if (e.key === 'escape') return this.finish();
    if (e.key === 'enter') {
      if (this.selected) this.finish(this.selected);
      return;
    }
    if (e.key === 'tab') {
      if (!this.searching || !e.is_held) this.move(e.modifiers.shift ? -1 : 1);
      return;
    }
    if (!this.searching) this.startFilter(panes(), requestHostname);
    if (['up', 'down', 'left', 'right'].includes(e.key)) {
      this.move(e.key === 'up' || e.key === 'left' ? -1 : 1);
      return;
    }
    if (e.key === 'backspace') this.query = Array.from(this.query).slice(0, -1).join('');
    else {
      const char = e.key_char && e.key_char >= ' ' ? e.key_char : e.key === 'space' ? ' ' : e.key;
      if (Array.from(char).length === 1) this.query += char;
    }
    this.filter();
  }

  releaseCtrl() {
    if (!this.searching) this.finish(this.selected);
  }

  finish(card) {
    if (this.closed) return;
    this.closed = true;
    this.onFinish(card);
  }
}
