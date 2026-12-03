export function bytesToHex(bytes) {
  return [...bytes].map((byte) => byte.toString(16).padStart(2, '0')).join(' ').toUpperCase();
}

export function makePacket(command, transfer, payload = new Uint8Array()) {
  if (payload.length > 0xffff) throw new RangeError('Payload is too large');
  const data = new Uint8Array(5 + payload.length);
  const view = new DataView(data.buffer);
  view.setUint16(0, command, true);
  view.setUint8(2, transfer);
  view.setUint16(3, payload.length, true);
  data.set(payload, 5);
  return data;
}

function variableLength(length) {
  const bytes = [];
  do {
    let byte = length & 0x7f;
    length >>>= 7;
    if (length) byte |= 0x80;
    bytes.push(byte);
  } while (length);
  return bytes;
}

// OPPOv1Wrapper's single-frame layout.
export function wrapPacket(packet) {
  const contentLength = packet.length + 2; // control and sequence bytes
  const headerLength = variableLength(contentLength);
  const frame = new Uint8Array(1 + headerLength.length + contentLength);
  frame[0] = 0xaa;
  frame.set(headerLength, 1);
  frame[1 + headerLength.length] = 0; // single frame
  frame[2 + headerLength.length] = 0; // sequence
  frame.set(packet, 3 + headerLength.length);
  return frame;
}

export function parsePacket(bytes) {
  if (bytes.length < 5) return null;
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const length = view.getUint16(3, true);
  if (length > bytes.length - 5) return null;
  return {
    command: view.getUint16(0, true),
    transfer: bytes[2],
    payload: bytes.slice(5, 5 + length),
  };
}

export class FrameDecoder {
  constructor(onFrame) {
    this.onFrame = onFrame;
    this.buffer = new Uint8Array();
  }

  push(chunk) {
    const joined = new Uint8Array(this.buffer.length + chunk.length);
    joined.set(this.buffer);
    joined.set(chunk, this.buffer.length);
    this.buffer = joined;
    while (this.buffer.length) {
      const start = this.buffer.indexOf(0xaa);
      if (start < 0) { this.buffer = new Uint8Array(); return; }
      if (start) this.buffer = this.buffer.slice(start);
      let length = 0;
      let shift = 0;
      let header = 1;
      let ended = false;
      for (; header < this.buffer.length && header < 4; header++) {
        const byte = this.buffer[header];
        length |= (byte & 0x7f) << shift;
        shift += 7;
        if (!(byte & 0x80)) { ended = true; header++; break; }
      }
      if (!ended) {
        if (header >= 4) this.buffer = this.buffer.slice(1);
        return;
      }
      const frameLength = header + length;
      if (length < 2 || frameLength > 65540) { this.buffer = this.buffer.slice(1); continue; }
      if (this.buffer.length < frameLength) return;
      const frame = this.buffer.slice(0, frameLength);
      this.buffer = this.buffer.slice(frameLength);
      this.onFrame(frame, header);
    }
  }
}

