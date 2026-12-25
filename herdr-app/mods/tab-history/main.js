import { View, div } from 'gpui-kit';
import { checking, focused, nextCommand, openOverlay, spaces } from 'herdr';

export default class TabHistory extends View {
  init(_, cx) {
    this.visits = [];
    if (checking()) return;
    this.visits = JSON.parse(localStorage.getItem('visits') || '[]');
    cx.spawn(async () => {
      for (;;) {
        const command = await nextCommand();
        const count = spaces().reduce((sum, s) => sum + s.tabs.length, 0);
        openOverlay({ mod: 'space-switcher', kind: 'dialog', width: 1080, height: 84 + Math.min(12, Math.max(8, count)) * 44,
          props: { visits: this.visits, reverse: command === 'prev' } });
      }
    });
  }

  render() {
    const f = focused(), last = this.visits[0];
    if (f?.tab && (last?.tab !== f.tab || last.pane !== f.pane)) {
      const live = new Set(spaces().flatMap(s => s.tabs.map(t => t.id)));
      this.visits = this.visits.filter(v => v.tab !== f.tab && live.has(v.tab));
      this.visits.unshift({ tab: f.tab, pane: f.pane });
      if (!checking()) localStorage.setItem('visits', JSON.stringify(this.visits));
    }
    return div();
  }
}
