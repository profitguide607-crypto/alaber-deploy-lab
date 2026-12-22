import { isIP } from 'node:net';

function normalizePeer(value: string): string {
  return value.toLowerCase().replace(/^::ffff:(?=\d)/, '');
}

export function pairingProxyPeers(value: string | undefined): ReadonlySet<string> {
  if (!value?.trim()) return new Set();
  const peers = value.split(',').map((peer) => normalizePeer(peer.trim()));
  if (peers.some((peer) => !isIP(peer) || peer === '0.0.0.0' || peer === '::' || peer.includes('%'))) {
    throw new Error('PAIRING_HTTPS_PROXY_PEERS requires exact IP addresses');
  }
  return new Set(peers);
}

// Only configure peers on a private origin whose ingress overwrites this header.
// Do not use request.ip here: it may itself be derived from forwarded headers.
export function hasTrustedPairingHttps(
  socket: {encrypted?: boolean; remoteAddress?: string} | undefined,
  forwardedProto: unknown,
  peers: ReadonlySet<string>,
): boolean {
  return socket?.encrypted === true ||
    (typeof socket?.remoteAddress === 'string' &&
      peers.has(normalizePeer(socket.remoteAddress)) && forwardedProto === 'https');
}
