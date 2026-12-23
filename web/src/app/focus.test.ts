import { describe, expect, it } from 'vitest';
import { focusLostWithPage, whenHeading, type HeadingHost } from './focus';

function fake() {
  let heading: string | null = null;
  let notify = () => {};
  let timer: (() => void) | null = null;
  let watching = 0;
  const host: HeadingHost<string> = {
    find: () => heading,
    watch: (cb) => {
      notify = cb;
      watching++;
      return () => watching--;
    },
    later: (fn) => {
      timer = fn;
      return () => (timer = null);
    },
  };
  return {
    host,
    render(text: string) {
      heading = text;
      notify();
    },
    expire: () => timer?.(),
    get watching() {
      return watching;
    },
  };
}

describe('whenHeading', () => {
  it('resolves at once when the heading already exists', async () => {
    const f = fake();
    f.render('Atelier SQL');
    expect(await whenHeading(f.host).promise).toBe('Atelier SQL');
    expect(f.watching).toBe(0);
  });

  it('waits for a heading rendered after the route is ready, such as behind the snapshot gate', async () => {
    const f = fake();
    const wait = whenHeading(f.host);
    expect(f.watching).toBe(1);
    f.render('Atelier SQL');
    expect(await wait.promise).toBe('Atelier SQL');
    expect(f.watching).toBe(0);
  });

  it('gives up on timeout and on cancel without leaking the observer', async () => {
    const a = fake();
    const waitA = whenHeading(a.host);
    a.expire();
    expect(await waitA.promise).toBeNull();
    expect(a.watching).toBe(0);
    const b = fake();
    const waitB = whenHeading(b.host);
    waitB.cancel();
    expect(await waitB.promise).toBeNull();
    expect(b.watching).toBe(0);
  });
});

describe('focusLostWithPage', () => {
  const node = (isConnected = true) => ({ isConnected });
  const body = node();

  it('takes focus when nothing, the body or a removed element holds it', () => {
    expect(focusLostWithPage(null, body, () => false)).toBe(true);
    expect(focusLostWithPage(body, body, () => false)).toBe(true);
    expect(focusLostWithPage(node(false), body, () => false)).toBe(true);
  });

  it('takes focus from the replaced page content', () => {
    expect(focusLostWithPage(node(), body, () => true)).toBe(true);
  });

  it('leaves focus in persistent chrome such as the sidebar, the dock popover or a dialog', () => {
    expect(focusLostWithPage(node(), body, () => false)).toBe(false);
  });
});
