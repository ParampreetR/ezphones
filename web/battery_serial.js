(() => {
  const serialPortProfile = '00001101-0000-1000-8000-00805f9b34fb';

  class SerialConnection {
    port = null;
    reader = null;
    writer = null;
    closing = false;

    async open() {
      // Chrome includes paired Bluetooth SPP devices in its serial chooser.
      const port = await navigator.serial.requestPort();
      if (this.closing) return;

      const service = String(port.getInfo().bluetoothServiceClassId).toLowerCase();
      if (![serialPortProfile, '0x1101', '1101', '4353'].includes(service)) {
        throw new Error('Select a Bluetooth Serial Port Profile device.');
      }

      await port.open({ baudRate: 9600, bufferSize: 4096 });
      // Permission or connection can finish after the Dart probe times out.
      if (this.closing) {
        await port.close();
        return;
      }
      this.port = port;
      this.reader = port.readable.getReader();
      this.writer = port.writable.getWriter();
    }

    async write(bytes) {
      await this.writer.write(bytes);
    }

    async read() {
      const { done, value } = await this.reader.read();
      return done ? new Uint8Array() : value;
    }

    async close() {
      this.closing = true;
      const { port, reader, writer } = this;
      this.port = this.reader = this.writer = null;
      try {
        await reader?.cancel();
      } finally {
        reader?.releaseLock();
        writer?.releaseLock();
        await port?.close();
      }
    }
  }

  globalThis.ezphonesWebSerial = {
    get available() {
      return globalThis.isSecureContext &&
        typeof navigator.serial?.requestPort === 'function';
    },
    createConnection: () => new SerialConnection(),
  };
})();
