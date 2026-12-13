// ALABER · PH-5 · T-5-06
// security-headers.ts — الترقية من 3 رؤوس إلى 7 + CSP قابل للتدرّج
//
// الحالة: جاهز للتطبيق · غير مُختبَر في هذه الجلسة → CODED حتى EV-5-06.
// المسار: server/src/http/security-headers.ts (استبدال كامل)
//
// ملاحظة مهمة: Web مبني على Flutter يحتاج 'wasm-unsafe-eval' لتشغيل SQLite WASM.
// ابدأ بـ CSP_REPORT_ONLY=true أسبوعاً، راجع التقارير، ثم افرض.

import type { FastifyInstance } from 'fastify';

const BASE_HEADERS = {
  'X-Content-Type-Options': 'nosniff',
  'X-Frame-Options': 'DENY',
  'Referrer-Policy': 'no-referrer',
  'Strict-Transport-Security': 'max-age=31536000; includeSubDomains',
  'Cross-Origin-Opener-Policy': 'same-origin',
  'Cross-Origin-Resource-Policy': 'same-origin',
  'Permissions-Policy': 'geolocation=(), camera=(), microphone=(), payment=(), usb=(), interest-cohort=()',
} as const;

// CSP لواجهة API (JSON فقط) — الأشدّ، لأنها لا تُحمّل أي مورد.
const API_CSP = [
  "default-src 'none'",
  "frame-ancestors 'none'",
  "base-uri 'none'",
  "form-action 'none'",
].join('; ');

// CSP لتطبيق Flutter Web — يُطبَّق على مسار الويب فقط، لا على /v1.
function webCsp(appOrigin: string): string {
  return [
    "default-src 'self'",
    `connect-src 'self' ${appOrigin}`,
    "script-src 'self' 'wasm-unsafe-eval'",
    "style-src 'self' 'unsafe-inline'",
    "img-src 'self' data: blob:",
    "font-src 'self' data:",
    "media-src 'self' blob:",
    "worker-src 'self' blob:",
    "frame-ancestors 'none'",
    "base-uri 'self'",
    "form-action 'self'",
    "object-src 'none'",
  ].join('; ');
}

export type SecurityHeaderOptions = {
  /** أصل تطبيق الويب المسموح بالاتصال به، مثل https://app.example.com */
  webOrigin?: string;
  /** true = Content-Security-Policy-Report-Only (مرحلة التدرّج) */
  reportOnly?: boolean;
  /** مسار الـAPI — يُستثنى من CSP الويب */
  apiPrefix?: string;
};

export function installJsonApiSecurityHeaders(
  fastify: FastifyInstance,
  options: SecurityHeaderOptions = {},
): void {
  const { webOrigin, reportOnly = false, apiPrefix = '/v1' } = options;
  const cspHeader = reportOnly
    ? 'Content-Security-Policy-Report-Only'
    : 'Content-Security-Policy';

  fastify.addHook('onSend', async (request, reply, payload) => {
    for (const [name, value] of Object.entries(BASE_HEADERS)) {
      reply.header(name, value);
    }

    const isApi = request.url.startsWith(apiPrefix);
    const csp = isApi || !webOrigin ? API_CSP : webCsp(webOrigin);
    reply.header(cspHeader, csp);
    if (reportOnly && !isApi) reply.header(cspHeader, webCsp(webOrigin));

    // لا كاش لاستجابات API تحمل بيانات مستخدم.
    if (isApi) reply.header('Cache-Control', 'no-store');
    return payload;
  });
}
