// Provider interfaces (PRD §26). Phase 1 defines the seams and the fake implementations used by
// local tests; real implementations (LiveKit, Egress, R2, Razorpay, FCM) arrive in Phases 3–6.
// Every fake result carries `fake: true` so development UIs can label it.
import { type AppConfig, FAKE_ALLOWED, type ProviderArea } from '../config.ts';

export interface ProviderInfo {
  area: ProviderArea;
  kind: string;
  fake: boolean;
}

export interface RtcProvider extends ProviderInfo {
  area: 'rtc';
  issueToken(
    input: { room: string; identity: string; ttlSeconds: number },
  ): Promise<{ token: string; fake: boolean }>;
  deleteRoom(room: string): Promise<{ deleted: boolean; fake: boolean }>;
}
export interface RecordingProvider extends ProviderInfo {
  area: 'recording';
  start(input: { room: string; objectKey: string }): Promise<{ egressId: string; fake: boolean }>;
  stop(egressId: string): Promise<{ stopped: boolean; fake: boolean }>;
}
export interface StorageProvider extends ProviderInfo {
  area: 'storage';
  head(key: string): Promise<{ exists: boolean; size?: number; fake: boolean }>;
}
export interface PaymentsProvider extends ProviderInfo {
  area: 'payments';
  createOrder(input: { amountPaise: number; receipt: string }): Promise<{ orderId: string; fake: boolean }>;
}
export interface NotificationsProvider extends ProviderInfo {
  area: 'notifications';
  send(input: { token: string; type: string }): Promise<{ accepted: boolean; fake: boolean }>;
}

export interface Providers {
  rtc: RtcProvider;
  recording: RecordingProvider;
  storage: StorageProvider;
  payments: PaymentsProvider;
  notifications: NotificationsProvider;
}

export class ProviderNotImplemented extends Error {
  constructor(area: ProviderArea, kind: string) {
    super(`${area} provider '${kind}' is not implemented in this phase`);
  }
}

function assertFakeAllowed(config: AppConfig) {
  if (!FAKE_ALLOWED.has(config.appEnv)) {
    // Defence in depth: loadConfig() already refuses this.
    throw new Error(`fake providers are refused in ${config.appEnv}`);
  }
}

let fakeSeq = 0;
const fakeId = (prefix: string) => `FAKE-${prefix}-${++fakeSeq}`;

export function fakeProviders(config: AppConfig): Providers {
  assertFakeAllowed(config);
  return {
    rtc: {
      area: 'rtc',
      kind: 'fake',
      fake: true,
      issueToken: () => Promise.resolve({ token: fakeId('rtc-token'), fake: true }),
      deleteRoom: () => Promise.resolve({ deleted: true, fake: true }),
    },
    recording: {
      area: 'recording',
      kind: 'fake',
      fake: true,
      start: () => Promise.resolve({ egressId: fakeId('egress'), fake: true }),
      stop: () => Promise.resolve({ stopped: true, fake: true }),
    },
    storage: {
      area: 'storage',
      kind: 'fake',
      fake: true,
      head: () => Promise.resolve({ exists: false, fake: true }),
    },
    payments: {
      area: 'payments',
      kind: 'fake',
      fake: true,
      createOrder: () => Promise.resolve({ orderId: fakeId('order'), fake: true }),
    },
    notifications: {
      area: 'notifications',
      kind: 'fake',
      fake: true,
      send: () => Promise.resolve({ accepted: true, fake: true }),
    },
  };
}

export function createProviders(config: AppConfig): Providers {
  const fakes = Object.values(config.providers).some((k) => k === 'fake') ? fakeProviders(config) : undefined;
  const pick = <A extends ProviderArea>(area: A): Providers[A] => {
    const kind = config.providers[area];
    if (kind === 'fake') return fakes![area];
    throw new ProviderNotImplemented(area, kind);
  };
  return {
    rtc: pick('rtc'),
    recording: pick('recording'),
    storage: pick('storage'),
    payments: pick('payments'),
    notifications: pick('notifications'),
  };
}

export function describeProviders(config: AppConfig): ProviderInfo[] {
  return (Object.keys(config.providers) as ProviderArea[]).map((area) => ({
    area,
    kind: config.providers[area],
    fake: config.providers[area] === 'fake',
  }));
}
