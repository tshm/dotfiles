import assert from 'node:assert/strict';
import { Selection } from './overrides/space-switcher/selection.js';

const cards = [
  { tab: 1, rank: 0, local: true, host: 'local', folder: '/home/me' },
  { tab: 2, rank: 1, host: 'remote', folder: '/work' },
];
const panes = () => [
  { tab: 1, pane: 10, title: 'Shell' },
  { tab: 2, pane: 20, title: 'Editor' },
  { tab: 2, pane: 21, title: 'Log', cwd: 'C:\\Projects\\Build' },
];

function open() {
  const actions = [];
  const selection = new Selection(cards, false, card => actions.push(card?.pane ?? card?.tab ?? 'cancel'));
  let requested = false;
  const key = key => selection.key({ key, modifiers: {} }, panes, () => { requested = true; });
  const hostname = name => {
    assert.ok(requested);
    selection.setHostname(name);
  };
  return { selection, actions, key, hostname };
}

{
  const { selection, actions } = open();
  selection.releaseCtrl();
  selection.releaseCtrl();
  assert.deepEqual(actions, [2]);
}
for (const first of ['down', 'backspace', 'B']) {
  const { selection, actions, key } = open();
  key(first);
  selection.releaseCtrl();
  assert.deepEqual(actions, []);
  key('enter');
  assert.deepEqual(actions, [{ down: 20, backspace: 10, B: 21 }[first]]);
}
{
  const { actions, key, hostname } = open();
  key('r');
  key('tab');
  hostname('runner'); // A new earlier match must not steal selection.
  key('enter');
  assert.deepEqual(actions, [21]);
}
{
  const { actions, key, hostname } = open();
  key('z');
  key('enter');
  assert.deepEqual(actions, []);
  hostname('Zen');
  key('enter');
  assert.deepEqual(actions, [10]);
}
{
  const { actions, key, hostname } = open();
  key('z');
  key('escape');
  hostname('Zen');
  key('enter');
  assert.deepEqual(actions, ['cancel']);
}
