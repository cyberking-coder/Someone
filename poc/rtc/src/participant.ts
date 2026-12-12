/**
 * Phase 0 POC — a headless synthetic participant.
 *
 * Publishes a generated sine tone as its "microphone" so that real WebRTC
 * media flows through the SFU (and later Egress). Uses synthetic audio only:
 * no real conversations are ever used in tests (PRD §26).
 */
import {
  AudioFrame,
  AudioSource,
  LocalAudioTrack,
  LocalVideoTrack,
  Room,
  RoomEvent,
  TrackPublishOptions,
  TrackSource,
  VideoBufferType,
  VideoFrame,
  VideoSource,
} from '@livekit/rtc-node';

const SAMPLE_RATE = 48000;
const FRAME_MS = 10;

export class SyntheticParticipant {
  readonly room = new Room();
  private source?: AudioSource;
  private pumping = false;
  disconnectedAt?: number;
  disconnectReason?: unknown;
  dataReceived = 0;

  constructor(readonly label: string, readonly toneHz = 440) {
    this.room.on(RoomEvent.Disconnected, (reason: unknown) => {
      this.disconnectedAt = Date.now();
      this.disconnectReason = reason;
    });
    this.room.on(RoomEvent.DataReceived, () => {
      this.dataReceived++;
    });
  }

  async connect(url: string, token: string): Promise<void> {
    await this.room.connect(url, token, { autoSubscribe: true, dynacast: false });
  }

  /** Publish a microphone-sourced audio track fed by a sine generator. */
  async publishTone(): Promise<void> {
    this.source = new AudioSource(SAMPLE_RATE, 1);
    const track = LocalAudioTrack.createAudioTrack('mic', this.source);
    const opts = new TrackPublishOptions();
    opts.source = TrackSource.SOURCE_MICROPHONE;
    await this.room.localParticipant!.publishTrack(track, opts);
    this.pumping = true;
    void this.pump();
  }

  private async pump(): Promise<void> {
    const spf = (SAMPLE_RATE * FRAME_MS) / 1000;
    let phase = 0;
    while (this.pumping && this.source) {
      const data = new Int16Array(spf);
      for (let i = 0; i < spf; i++) {
        data[i] = Math.round(Math.sin(phase) * 8000);
        phase += (2 * Math.PI * this.toneHz) / SAMPLE_RATE;
      }
      try {
        await this.source.captureFrame(new AudioFrame(data, SAMPLE_RATE, 1, spf));
      } catch {
        return; // source closed / room gone
      }
    }
  }

  /** Attempt to publish a camera track — the token policy must reject this. */
  async tryPublishVideo(): Promise<void> {
    const vs = new VideoSource(64, 64);
    const track = LocalVideoTrack.createVideoTrack('cam', vs);
    const opts = new TrackPublishOptions();
    opts.source = TrackSource.SOURCE_CAMERA;
    const publishing = this.room.localParticipant!.publishTrack(track, opts);
    vs.captureFrame(new VideoFrame(new Uint8Array(64 * 64 * 4), 64, 64, VideoBufferType.RGBA));
    await publishing;
  }

  /** Attempt to send a data-channel message — the token policy must reject this. */
  async tryPublishData(): Promise<void> {
    await this.room.localParticipant!.publishData(new TextEncoder().encode('x'), { reliable: true });
  }

  remoteIdentities(): string[] {
    return [...this.room.remoteParticipants.values()].map((p) => p.identity);
  }

  subscribedRemoteAudioCount(): number {
    let n = 0;
    for (const p of this.room.remoteParticipants.values()) {
      for (const pub of p.trackPublications.values()) if (pub.subscribed && pub.track) n++;
    }
    return n;
  }

  async disconnect(): Promise<void> {
    this.pumping = false;
    try {
      await this.room.disconnect();
    } catch {
      /* already gone */
    }
    await this.source?.close().catch(() => {});
  }
}

export async function waitFor(
  cond: () => boolean,
  timeoutMs: number,
  label: string,
  intervalMs = 50,
): Promise<void> {
  const start = Date.now();
  while (!cond()) {
    if (Date.now() - start > timeoutMs) throw new Error(`timeout waiting for: ${label}`);
    await new Promise((r) => setTimeout(r, intervalMs));
  }
}
