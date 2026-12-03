import { FrameDecoder, bytesToHex, makePacket, parsePacket, wrapPacket } from './protocol.js';

export class SerialHeadsetTransport {
  constructor({ profile, onStatus, onPacket, onLog }) {
    if (profile.transport.kind !== 'bluetooth-spp' || profile.transport.frame !== 'oppo-v1') {
      throw new Error(`Unsupported transport for ${profile.name}`);
    }
    this.profile = profile;
    this.onStatus = onStatus;
    this.onPacket = onPacket;
    this.onLog = onLog;
    this.transfer = 0;
    this.port = null;
    this.reader = null;
    this.writer = null;
    this.writeQueue = Promise.resolve();
    this.lastWriteAt = 0;
    this.decoder = new FrameDecoder((frame, header) => this.handleFrame(frame, header));
  }

  get connected() { return Boolean(this.port && this.writer); }

  async connect() {
    if (!('serial' in navigator)) throw new Error('Web Serial is unavailable. Use desktop Chrome 117+ over HTTPS or localhost.');
    this.onStatus('connecting');
    let port;
    try {
      // The standardized Bluetooth SPP service is included in the unfiltered chooser.
      port = await navigator.serial.requestPort();
      const info = port.getInfo();
      const service = String(info.bluetoothServiceClassId ?? '').toLowerCase();
      const expected = this.profile.transport.serviceUuid.toLowerCase();
      if (![expected, '0x1101', '1101', '4353'].includes(service)) {
        throw new Error('Selected port is not a Bluetooth SPP port.');
      }
      await port.open({ baudRate: this.profile.transport.baudRate, bufferSize: 4096 });
      this.port = port;
      this.writer = port.writable.getWriter();
      this.onStatus('connected');
      this.onLog('system', `SPP port opened${service ? ` · ${service}` : ''}`);
      void this.readLoop();
    } catch (error) {
      if (port && !this.port) { try { await port.close(); } catch {} }
      this.onStatus('disconnected');
      throw error;
    }
  }

  async readLoop() {
    try {
      while (this.port?.readable) {
        this.reader = this.port.readable.getReader();
        try {
          while (true) {
            const { value, done } = await this.reader.read();
            if (done) break;
            if (value) this.decoder.push(value);
          }
        } finally {
          this.reader.releaseLock();
          this.reader = null;
        }
      }
    } catch (error) {
      this.onLog('error', `Read stopped: ${error.message}`);
    } finally {
      if (this.port) await this.disconnect();
    }
  }

  handleFrame(frame, header) {
    const flags = frame[header];
    const data = frame.slice(header + (flags & 3 ? 3 : 2));
    this.onLog('raw-rx', bytesToHex(frame));
    if (flags & 3) {
      this.onLog('system', 'Fragmented response received; raw frame shown below.');
      return;
    }
    const packet = parsePacket(data);
    if (packet) this.onPacket(packet);
  }

  async send(command, payload = new Uint8Array()) {
    const task = this.writeQueue.then(async () => {
      if (!this.connected) throw new Error('Connect the earbuds first.');
      const wait = Math.max(0, 50 - (Date.now() - this.lastWriteAt));
      if (wait) await new Promise((resolve) => setTimeout(resolve, wait));
      if (!this.connected) throw new Error('Connection closed before sending.');
      const transfer = this.transfer;
      this.transfer = (this.transfer + 1) & 0xff;
      const frame = wrapPacket(makePacket(command, transfer, payload));
      await this.writer.write(frame);
      this.lastWriteAt = Date.now();
      this.onLog('raw-tx', bytesToHex(frame));
      return transfer;
    });
    this.writeQueue = task.catch(() => {});
    return task;
  }

  async disconnect() {
    const port = this.port;
    this.port = null;
    try { await this.reader?.cancel(); } catch {}
    try { this.writer?.releaseLock(); } catch {}
    this.writer = null;
    try { await port?.close(); } catch {}
    this.onStatus('disconnected');
  }
}
