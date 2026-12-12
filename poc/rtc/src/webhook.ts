/**
 * Phase 0 POC — LiveKit webhook receiver.
 * Verifies the signed JWT (sha256 of body) and de-duplicates by event id.
 * Production equivalent: supabase/functions/rtc-webhook (Phase 3).
 */
import { createServer, type Server } from 'node:http';
import { WebhookReceiver, type WebhookEvent } from 'livekit-server-sdk';

export interface ReceivedEvent {
  id: string;
  event: string;
  room?: string;
  identity?: string;
  createdAt: number; // provider timestamp (unix seconds)
  receivedAt: number; // our clock (ms)
}

export class WebhookSink {
  readonly events: ReceivedEvent[] = [];
  readonly rejected: string[] = [];
  duplicates = 0;
  private seen = new Set<string>();
  private server?: Server;
  private listeners: Array<(e: ReceivedEvent) => void> = [];

  constructor(private apiKey: string, private apiSecret: string, private port = 8787) {}

  onEvent(fn: (e: ReceivedEvent) => void) {
    this.listeners.push(fn);
  }

  async start(): Promise<void> {
    const receiver = new WebhookReceiver(this.apiKey, this.apiSecret);
    this.server = createServer(async (req, res) => {
      const chunks: Buffer[] = [];
      for await (const c of req) chunks.push(c as Buffer);
      const body = Buffer.concat(chunks).toString('utf8');
      let ev: WebhookEvent;
      try {
        ev = await receiver.receive(body, req.headers.authorization);
      } catch (e) {
        this.rejected.push(String(e));
        res.writeHead(401).end();
        return;
      }
      res.writeHead(200).end();
      if (this.seen.has(ev.id)) {
        this.duplicates++;
        return;
      }
      this.seen.add(ev.id);
      const r: ReceivedEvent = {
        id: ev.id,
        event: ev.event,
        room: ev.room?.name,
        identity: ev.participant?.identity,
        createdAt: Number(ev.createdAt),
        receivedAt: Date.now(),
      };
      this.events.push(r);
      for (const l of this.listeners) l(r);
    });
    await new Promise<void>((r) => this.server!.listen(this.port, '127.0.0.1', r));
  }

  forRoom(room: string) {
    return this.events.filter((e) => e.room === room);
  }

  async stop(): Promise<void> {
    await new Promise<void>((r) => (this.server ? this.server.close(() => r()) : r()));
  }
}
