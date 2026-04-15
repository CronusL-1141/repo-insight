import { describe, expect, it } from 'vitest';
import { sanitizeReport } from '../sanitize';
import { buildWsUrl } from '../api';

describe('sanitizeReport', () => {
  it('strips <script> tags entirely', () => {
    const dirty = '<div>ok</div><script>alert("xss")</script>';
    const clean = sanitizeReport(dirty);
    expect(clean).not.toMatch(/<script>/i);
    expect(clean).not.toMatch(/alert/);
    expect(clean).toContain('<div>ok</div>');
  });

  it('removes inline event handlers like onclick/onerror', () => {
    const dirty = '<a href="https://ok.test" onclick="evil()">x</a>';
    const clean = sanitizeReport(dirty);
    expect(clean).not.toMatch(/onclick/i);
    expect(clean).toContain('href="https://ok.test"');
  });

  it('preserves data-echarts-config when the value is valid JSON', () => {
    const config = JSON.stringify({ type: 'heatmap', data: [[0, 0, 1]] });
    const dirty = `<div data-echarts-config='${config}'>chart</div>`;
    const clean = sanitizeReport(dirty);
    expect(clean).toContain('data-echarts-config');
    expect(clean).toContain('heatmap');
  });

  it('drops data-echarts-config when the value is not valid JSON', () => {
    const dirty = `<div data-echarts-config="not-json">chart</div>`;
    const clean = sanitizeReport(dirty);
    expect(clean).not.toContain('data-echarts-config');
  });

  it('forbids iframe/object/embed tags', () => {
    const dirty = '<iframe src="x"></iframe><object></object><embed />';
    const clean = sanitizeReport(dirty);
    expect(clean).not.toMatch(/<(iframe|object|embed)/i);
  });
});

describe('buildWsUrl', () => {
  it('returns absolute ws:// URL as-is', () => {
    expect(buildWsUrl('ws://example.test/ws/progress/abc')).toBe(
      'ws://example.test/ws/progress/abc',
    );
  });

  it('returns absolute wss:// URL as-is', () => {
    expect(buildWsUrl('wss://example.test/ws/progress/abc')).toBe(
      'wss://example.test/ws/progress/abc',
    );
  });

  it('prefixes a relative path with ws:// + window.location.host', () => {
    // jsdom default location: http://localhost/
    const out = buildWsUrl('/ws/progress/xyz');
    expect(out).toMatch(/^ws:\/\//);
    expect(out).toContain('/ws/progress/xyz');
  });

  it('inserts a leading slash when the input path lacks one', () => {
    const out = buildWsUrl('ws/progress/xyz');
    expect(out).toMatch(/\/ws\/progress\/xyz$/);
  });
});
