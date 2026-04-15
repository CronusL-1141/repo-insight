import DOMPurify from 'dompurify';

const ALLOWED_TAGS = [
  'a', 'b', 'blockquote', 'br', 'code', 'div', 'em', 'h1', 'h2', 'h3',
  'h4', 'h5', 'h6', 'hr', 'i', 'img', 'li', 'ol', 'p', 'pre', 'span',
  'strong', 'table', 'tbody', 'td', 'th', 'thead', 'tr', 'ul', 'section',
  'article', 'header', 'footer', 'figure', 'figcaption',
];

const ALLOWED_ATTR = [
  'href', 'title', 'alt', 'src', 'class', 'id',
  'data-echarts-config', 'data-file', 'data-line', 'data-risk-level',
];

let hookInstalled = false;

function ensureHook(): void {
  if (hookInstalled) return;
  DOMPurify.addHook('afterSanitizeAttributes', (node) => {
    if (node.tagName === 'A') {
      node.setAttribute('rel', 'noopener noreferrer');
      node.setAttribute('target', '_blank');
    }
    if (node.tagName === 'IMG') {
      const src = node.getAttribute('src') ?? '';
      if (!/^https?:\/\//i.test(src) && !src.startsWith('data:image/')) {
        node.removeAttribute('src');
      }
    }
  });
  DOMPurify.addHook('uponSanitizeAttribute', (_node, data) => {
    if (data.attrName === 'data-echarts-config') {
      try {
        if (data.attrValue.length > 8192) {
          data.keepAttr = false;
          return;
        }
        JSON.parse(data.attrValue);
        data.keepAttr = true;
      } catch {
        data.keepAttr = false;
      }
    }
  });
  hookInstalled = true;
}

export function sanitizeReport(html: string): string {
  ensureHook();
  return DOMPurify.sanitize(html, {
    ALLOWED_TAGS,
    ALLOWED_ATTR,
    ADD_ATTR: ['data-echarts-config', 'data-file', 'data-line', 'data-risk-level'],
    ALLOW_DATA_ATTR: true,
    FORBID_TAGS: ['script', 'style', 'iframe', 'object', 'embed'],
    FORBID_ATTR: ['onerror', 'onclick', 'onload', 'onmouseover', 'onfocus'],
  });
}
