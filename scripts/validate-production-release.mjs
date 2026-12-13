import { isIP } from 'node:net';
import { appendFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

export function canonicalApiBaseUrl(raw) {
  if (typeof raw !== 'string' || !raw.trim() || raw.length > 2048) {
    throw new Error('API_BASE_URL must be provided explicitly and be at most 2048 characters');
  }
  let url;
  try {
    url = new URL(raw.trim());
  } catch {
    throw new Error('API_BASE_URL must be an absolute URL');
  }
  if (url.protocol !== 'https:') throw new Error('Production API_BASE_URL must use HTTPS');
  if (url.username || url.password || url.search || url.hash) {
    throw new Error('Production API_BASE_URL must not contain credentials, query or fragment');
  }
  const hostname = url.hostname.toLowerCase().replace(/^\[|\]$/g, '').replace(/\.$/, '');
  if (!hostname || isIP(hostname) || hostname === 'localhost' || hostname.endsWith('.localhost') || hostname.endsWith('.local')) {
    throw new Error('Production API_BASE_URL must use an approved public hostname, not localhost or an IP address');
  }
  const pathname = url.pathname.replace(/\/+$/, '');
  if (!pathname || pathname === '/') throw new Error('Production API_BASE_URL must include the approved API path');
  return `${url.origin}${pathname}`;
}

export function validateProductionReleaseConfig({ apiBaseUrl, approvedApiUrls, releaseEnabled, signing }) {
  if (releaseEnabled !== 'true') throw new Error('ALABER_PRODUCTION_RELEASE_ENABLED must be true in the protected production environment');
  const selected = canonicalApiBaseUrl(apiBaseUrl);
  if (typeof approvedApiUrls !== 'string' || !approvedApiUrls.trim()) {
    throw new Error('ALABER_PRODUCTION_API_URLS must be configured in the protected production environment');
  }
  const approved = approvedApiUrls.split(',').map((value) => canonicalApiBaseUrl(value.trim()));
  if (!approved.includes(selected)) throw new Error('API_BASE_URL is not an exact approved production URL');

  const keystore = signing?.keystoreBase64?.trim() ?? '';
  const storePassword = signing?.storePassword?.trim() ?? '';
  const keyAlias = signing?.keyAlias?.trim() ?? '';
  const keyPassword = signing?.keyPassword?.trim() ?? '';
  const keystoreBytes = Buffer.from(keystore, 'base64');
  const canonicalBase64 = keystoreBytes.toString('base64').replace(/=+$/, '');
  if (!/^[A-Za-z0-9+/]+={0,2}$/.test(keystore) || keystoreBytes.length === 0
    || canonicalBase64 !== keystore.replace(/=+$/, '')
    || !storePassword || !keyAlias || !keyPassword) {
    throw new Error('Protected Android signing keystore and all signing values are required');
  }
  return { apiBaseUrl: selected, signingConfigured: true };
}

if (process.argv[1] && pathToFileURL(resolve(process.argv[1])).href === import.meta.url) {
  try {
    const result = validateProductionReleaseConfig({
      apiBaseUrl: process.env.API_BASE_URL,
      approvedApiUrls: process.env.ALABER_PRODUCTION_API_URLS,
      releaseEnabled: process.env.ALABER_PRODUCTION_RELEASE_ENABLED,
      signing: {
        keystoreBase64: process.env.ALABER_ANDROID_KEYSTORE_BASE64,
        storePassword: process.env.ALABER_ANDROID_KEYSTORE_PASSWORD,
        keyAlias: process.env.ALABER_ANDROID_KEY_ALIAS,
        keyPassword: process.env.ALABER_ANDROID_KEY_PASSWORD,
      },
    });
    if (process.env.GITHUB_ENV) {
      appendFileSync(process.env.GITHUB_ENV, `ALABER_VALIDATED_API_BASE_URL=${result.apiBaseUrl}\n`);
    }
    console.log('Production release configuration validated.');
  } catch (error) {
    console.error(error instanceof Error ? error.message : 'Production release configuration is invalid.');
    process.exitCode = 1;
  }
}
