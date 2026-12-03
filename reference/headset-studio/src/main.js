import './style.css';
import { SerialHeadsetTransport } from './serial.js';
import { bytesToHex } from './protocol.js';
import { devices, getDevice } from './devices/index.js';
import { supportsBluetoothSpp } from './browser-support.js';

const activeProfile = getDevice(localStorage.getItem('headset-studio-device')) ?? devices[0];
const serialSupported = supportsBluetoothSpp({
  userAgent: navigator.userAgent,
  mobile: navigator.userAgentData?.mobile,
  serial: navigator.serial,
  secureContext: window.isSecureContext,
});
const connectionHint = 'Live Bluetooth SPP control requires desktop Chrome 117+ on HTTPS or localhost. Mobile browsers can browse this workspace but cannot connect to this model.';

const icon = (name, size = 20) => {
  const paths = {
    bluetooth: '<path d="m7 7 10 10-5 4V3l5 4L7 17"/>',
    power: '<path d="M12 2v10"/><path d="M18.4 6.6a9 9 0 1 1-12.8 0"/>',
    wave: '<path d="M2 12h2l2-6 4 12 4-12 4 12 2-6h2"/>',
    spark: '<path d="m12 3 1.8 6.2L20 11l-6.2 1.8L12 19l-1.8-6.2L4 11l6.2-1.8L12 3Z"/><path d="m20 19 .5 1.5L22 21l-1.5.5L20 23l-.5-1.5L18 21l1.5-.5L20 19Z"/>',
    locate: '<circle cx="12" cy="12" r="7"/><circle cx="12" cy="12" r="2"/><path d="M12 1v4m0 14v4M1 12h4m14 0h4"/>',
    battery: '<rect x="2" y="6" width="18" height="12" rx="2"/><path d="M22 10v4M6 10h8"/>',
    arrow: '<path d="M5 12h14m-6-6 6 6-6 6"/>',
    refresh: '<path d="M20 11a8 8 0 0 0-14-5L4 8m0-5v5h5M4 13a8 8 0 0 0 14 5l2-2m0 5v-5h-5"/>',
    info: '<circle cx="12" cy="12" r="10"/><path d="M12 11v6m0-10h.01"/>',
    check: '<path d="m5 12 4 4L19 6"/>',
    chevron: '<path d="m9 18 6-6-6-6"/>',
    volume: '<path d="M3 9v6h4l5 4V5L7 9H3Z"/><path d="M16 9a5 5 0 0 1 0 6m3-9a9 9 0 0 1 0 12"/>',
  };
  return `<svg width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${paths[name]}</svg>`;
};

document.querySelector('#app').innerHTML = `
  <div class="shell">
    <aside class="rail" aria-label="Primary navigation">
      <div class="brand-mark" title="Headset Studio">h<span>s</span></div>
      <div class="rail-line"></div>
      <button class="rail-button active" id="rail-overview" aria-label="Overview" title="Overview">${icon('wave')}</button>
      <button class="rail-button" id="rail-devices" aria-label="Devices" title="Devices">${icon('volume')}</button>
      <button class="rail-button" id="rail-connect" aria-label="Connect device" title="Connect device">${icon('bluetooth')}</button>
      <button class="rail-button" id="rail-activity" aria-label="Activity log" title="Activity log">${icon('spark')}</button>
      <button class="rail-button rail-settings" id="rail-settings" aria-label="Settings" title="Settings">${icon('info')}</button>
      <div class="rail-bottom"><span class="rail-dot"></span><small>HEADSET<br>STUDIO</small></div>
    </aside>

    <main class="main">
      <header class="topbar">
        <button class="breadcrumbs breadcrumb-button" id="device-picker"><span>Devices</span>${icon('chevron', 15)}<strong>${activeProfile.name}</strong>${icon('chevron', 14)}</button>
        <div class="topbar-right"><span class="version-pill">MODEL ${activeProfile.modelId}</span><span class="avatar">HS</span></div>
      </header>

      <section class="intro" aria-labelledby="page-title">
        <div><div class="eyebrow"><span class="eyebrow-line"></span> HEADSET STUDIO</div><h1 id="page-title">Your sound.<br><em>Your way.</em></h1><p>One place to shape how every headset sounds and feels.</p></div>
        <div class="connection-chip" id="connection-chip"><span class="status-light"></span><span id="status-text">Not connected</span></div>
      </section>

      <div class="compat-banner" id="compat-banner" hidden>${icon('info', 20)}<span>${connectionHint}</span></div>

      <div class="dashboard-grid">
        <section class="device-card panel" aria-label="Device connection">
          <div class="device-card-top"><div class="device-kicker">CURRENT HEADSET <span class="kicker-index">/ ${activeProfile.brand.toUpperCase()}</span></div><div class="device-orbit-icon">${icon('bluetooth', 18)}</div></div>
          <div class="device-art" aria-hidden="true"><div class="art-halo halo-one"></div><div class="art-halo halo-two"></div><div class="art-disc"></div><div class="earbud left"><div class="bud-head"><div class="bud-core"></div></div><div class="bud-stem"><div class="stem-shine"></div></div></div><div class="earbud right"><div class="bud-head"><div class="bud-core"></div></div><div class="bud-stem"><div class="stem-shine"></div></div></div><div class="art-spark spark-one">✦</div><div class="art-spark spark-two">✧</div></div>
          <div class="device-card-bottom"><div><div class="device-name">${activeProfile.name}</div><div class="device-sub" id="device-sub">Ready to pair with your browser</div></div><button class="connect-button" id="connect-button">Connect ${icon('arrow', 18)}</button></div>
        </section>

        <section class="panel noise-panel" aria-labelledby="noise-title">
          <div class="panel-heading"><div class="panel-icon purple">${icon('wave', 21)}</div><span>01 / LISTENING</span></div>
          <h2 id="noise-title">Noise control</h2><p class="panel-description">Choose how much of the world you let in.</p>
          <div class="mode-options" role="group" aria-label="Noise control mode">
            <button class="mode-option" data-mode="anc" disabled><span class="mode-symbol">◉</span><span><strong>Noise cancelling</strong><small>Keep the noise out</small></span><span class="mode-radio"></span></button>
            <button class="mode-option" data-mode="transparency" disabled><span class="mode-symbol">◌</span><span><strong>Transparency</strong><small>Stay in the moment</small></span><span class="mode-radio"></span></button>
            <button class="mode-option" data-mode="off" disabled><span class="mode-symbol">○</span><span><strong>Off</strong><small>Just the music</small></span><span class="mode-radio"></span></button>
          </div>
          <button class="subtle-button" id="noise-refresh" disabled>${icon('refresh', 17)} Refresh current mode</button>
          <p class="control-note" id="noise-note">Connect to change modes.</p>
        </section>

        <section class="panel status-panel" aria-labelledby="status-title">
          <div class="panel-heading"><div class="panel-icon peach">${icon('battery', 21)}</div><span>02 / DEVICE STATUS</span></div>
          <h2 id="status-title">In the loop.</h2><p class="panel-description">A little check-in with your earbuds.</p>
          <div class="battery-visual"><div class="battery-graphic"><div class="battery-fill" id="battery-fill"></div></div><div><strong id="battery-main">—</strong><small id="battery-caption">Waiting for a reading</small></div></div>
          <div class="battery-levels" id="battery-levels" aria-live="polite"></div>
          <button class="subtle-button" id="battery-button" disabled>${icon('refresh', 17)} Request battery status</button>
          <div class="status-detail"><span>Latest device response</span><code id="battery-raw">No data yet</code></div>
        </section>

        <section class="panel feature-panel" aria-labelledby="feature-title"><div class="panel-heading"><div class="panel-icon purple">${icon('spark', 20)}</div><span>03 / FINE TUNE</span></div><h2 id="feature-title">Make it yours.</h2><p class="panel-description">Small details. Big difference.</p><div class="feature-list">${activeProfile.controls.features.map((feature) => `<button class="feature-toggle" data-feature="${feature.id}" disabled><span><strong>${feature.name}</strong><small>${feature.description}</small></span><i></i></button>`).join('')}</div><p class="control-note" id="feature-note">Connect to tune your earbuds.</p></section>

        <section class="panel find-panel" aria-labelledby="find-title"><div class="find-content"><div class="panel-heading"><div class="panel-icon mint">${icon('locate', 21)}</div><span>04 / FIND MY BUDS</span></div><h2 id="find-title">Lost in the cushions?</h2><p class="panel-description">Switch on find mode to help locate your earbuds nearby.</p><button class="find-button" id="find-button" disabled>Turn on find mode ${icon('arrow', 17)}</button><p class="control-note" id="find-note">Connect to use find mode.</p></div><div class="find-rings" aria-hidden="true"><i></i><i></i><i></i><span>⌖</span></div></section>

        <section class="panel activity-panel" id="activity" aria-labelledby="activity-title"><div class="activity-header"><div><div class="panel-heading"><div class="panel-icon slate">${icon('spark', 20)}</div><span>05 / ACTIVITY</span></div><h2 id="activity-title">Connection log</h2></div><button class="text-button" id="clear-log">Clear</button></div><div class="activity-list" id="activity-list"><div class="empty-log">No activity yet. Connect your earbuds to get started.</div></div></section>
      </div>
      <footer class="footer"><span>Headset Studio · ${devices.length} supported model${devices.length === 1 ? '' : 's'}</span><span>${activeProfile.name} · Bluetooth SPP</span></footer>
    </main>
  </div>
  <dialog class="studio-dialog" id="device-dialog" aria-labelledby="device-dialog-title"><div class="dialog-header"><div><div class="eyebrow">DEVICE LIBRARY</div><h2 id="device-dialog-title">Choose a headset</h2></div><button class="dialog-close" data-close="device-dialog" aria-label="Close">×</button></div><p class="dialog-description">Profiles contain each model's connection details and controls.</p><div class="device-list">${devices.map((device) => `<button class="device-list-item ${device.id === activeProfile.id ? 'current' : ''}" data-device="${device.id}"><span class="device-list-icon">${icon('volume', 22)}</span><span><strong>${device.name}</strong><small>${device.brand} · ${device.description}</small></span><span class="device-list-status">${device.id === activeProfile.id ? 'CURRENT' : 'SELECT'}</span></button>`).join('')}</div><p class="dialog-footnote">New brands can be added as separate device profiles.</p></dialog>
  <dialog class="studio-dialog" id="settings-dialog" aria-labelledby="settings-dialog-title"><div class="dialog-header"><div><div class="eyebrow">WORKSPACE SETTINGS</div><h2 id="settings-dialog-title">Settings</h2></div><button class="dialog-close" data-close="settings-dialog" aria-label="Close">×</button></div><div class="settings-group"><span>Current profile</span><strong>${activeProfile.name}</strong></div><div class="settings-group"><span>Connection method</span><strong>Bluetooth SPP · Web Serial</strong></div><div class="settings-group"><span>Browser support</span><strong id="settings-support">Checking…</strong></div><label class="settings-switch"><span><strong>Show raw frames</strong><small>Include hexadecimal traffic in the activity log</small></span><input type="checkbox" id="raw-frames-setting" checked></label><p class="dialog-footnote">Settings are saved in this browser. Hardware control currently requires desktop Chrome.</p></dialog>
  <div class="toast" id="toast" role="status" aria-live="polite"></div>
`;

const $ = (selector) => document.querySelector(selector);
const elements = {
  status: $('#status-text'), chip: $('#connection-chip'), connect: $('#connect-button'),
  sub: $('#device-sub'), battery: $('#battery-button'), batteryRaw: $('#battery-raw'),
  batteryCaption: $('#battery-caption'), find: $('#find-button'), findNote: $('#find-note'),
  noiseNote: $('#noise-note'), noiseRefresh: $('#noise-refresh'), activity: $('#activity-list'), toast: $('#toast'),
  featureNote: $('#feature-note'),
};
let findEnabled = false;
let toastTimer;
let batteryTimeout;
let noiseTimeout;
let refreshTimer;
let showRawFrames = localStorage.getItem('headset-studio-raw-frames') !== 'false';
const delay = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

function showNoise(mode) {
  clearTimeout(noiseTimeout);
  document.querySelectorAll('.mode-option').forEach((button) => {
    const selected = button.dataset.mode === mode;
    button.classList.toggle('selected', selected);
    button.setAttribute('aria-pressed', String(selected));
  });
  elements.noiseNote.textContent = mode
    ? `Current mode: ${document.querySelector(`.mode-option[data-mode="${mode}"] strong`).textContent}.`
    : 'Current mode unavailable. Try refreshing the connection.';
}

function showBattery(items) {
  clearTimeout(batteryTimeout);
  const roleName = { 1: 'Left', 2: 'Right', 3: 'Case' };
  const buds = items.filter((item) => item.role !== 3);
  const summary = buds.length ? Math.min(...buds.map((item) => item.level)) : items[0].level;
  $('#battery-main').textContent = `${summary}%`;
  $('#battery-fill').style.width = `${summary}%`;
  $('#battery-fill').style.opacity = '1';
  elements.batteryCaption.textContent = buds.length ? 'Lowest earbud battery' : 'Case battery';
  $('#battery-levels').innerHTML = items.map((item) => `<span>${roleName[item.role]} <strong>${item.level}%</strong>${item.charging ? ' ⚡' : ''}</span>`).join('');
}

async function requestBattery() {
  $('#battery-main').textContent = '—';
  $('#battery-fill').style.opacity = '.35';
  $('#battery-levels').innerHTML = '';
  elements.batteryCaption.textContent = 'Reading battery…';
  await serial.send(activeProfile.commands.battery);
  clearTimeout(batteryTimeout);
  batteryTimeout = setTimeout(() => {
    if ($('#battery-main').textContent === '—') elements.batteryCaption.textContent = 'No battery reading received';
  }, 5000);
}

async function requestNoise() {
  document.querySelectorAll('.mode-option').forEach((button) => { button.classList.remove('selected'); button.setAttribute('aria-pressed', 'false'); });
  elements.noiseNote.textContent = 'Reading current mode…';
  await serial.send(activeProfile.commands.noiseStatus, activeProfile.encode.noiseStatus());
  clearTimeout(noiseTimeout);
  noiseTimeout = setTimeout(() => {
    if (!document.querySelector('.mode-option.selected')) elements.noiseNote.textContent = 'No current mode reported by the earbuds.';
  }, 5000);
}

async function refreshState() {
  await requestBattery();
  await delay(60);
  await requestNoise();
  await delay(60);
  await serial.send(activeProfile.commands.featureStatus, activeProfile.encode.featureStatus(activeProfile.controls.features.map((feature) => feature.id)));
  await delay(60);
  await serial.send(activeProfile.commands.notificationCapabilities);
}

function toast(message) {
  elements.toast.textContent = message;
  elements.toast.classList.add('visible');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => elements.toast.classList.remove('visible'), 4300);
}

function log(type, message) {
  if (!showRawFrames && type.startsWith('raw-')) return;
  elements.activity.querySelector('.empty-log')?.remove();
  const item = document.createElement('div');
  item.className = `activity-item ${type}`;
  const now = new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', second: '2-digit' });
  item.innerHTML = `<span class="activity-bullet"></span><span class="activity-message"></span><time>${now}</time>`;
  item.querySelector('.activity-message').textContent = message;
  elements.activity.prepend(item);
  while (elements.activity.children.length > 12) elements.activity.lastChild.remove();
}

function setStatus(status) {
  const connected = status === 'connected';
  elements.chip.classList.toggle('connected', connected);
  elements.chip.classList.toggle('connecting', status === 'connecting');
  elements.status.textContent = connected ? 'Connected to device' : status === 'connecting' ? 'Connecting…' : 'Not connected';
  elements.connect.innerHTML = connected ? `Disconnect ${icon('power', 18)}` : status === 'connecting' ? 'Connecting…' : `Connect ${icon('arrow', 18)}`;
  elements.connect.disabled = status === 'connecting' || !serialSupported;
  elements.sub.textContent = connected ? 'Bluetooth SPP connection active' : serialSupported ? 'Ready to pair with your browser' : 'Live connection needs desktop Chrome';
  elements.battery.disabled = !connected;
  elements.noiseRefresh.disabled = !connected;
  elements.find.disabled = !connected;
  document.querySelectorAll('.mode-option').forEach((button) => { button.disabled = !connected; });
  document.querySelectorAll('.feature-toggle').forEach((button) => { button.disabled = !connected; });
  elements.noiseNote.textContent = connected ? 'Mode changes are sent directly to your earbuds.' : serialSupported ? 'Connect to change modes.' : 'Live controls need desktop Chrome.';
  elements.findNote.textContent = connected ? 'Find mode is controlled by the earbuds.' : 'Connect to use find mode.';
  elements.featureNote.textContent = connected ? 'Switch changes are sent to the earbuds.' : 'Connect to tune your earbuds.';
  if (!connected) {
    clearTimeout(batteryTimeout);
    clearTimeout(noiseTimeout);
    clearTimeout(refreshTimer);
    $('#battery-main').textContent = '—';
    $('#battery-fill').style.opacity = '.35';
    $('#battery-levels').innerHTML = '';
    elements.batteryRaw.textContent = 'No data yet';
    elements.batteryCaption.textContent = 'Waiting for a reading';
    document.querySelectorAll('.mode-option').forEach((button) => { button.classList.remove('selected'); button.setAttribute('aria-pressed', 'false'); });
    findEnabled = false;
    elements.find.innerHTML = `Turn on find mode ${icon('arrow', 17)}`;
    elements.find.classList.remove('active');
    document.querySelectorAll('.feature-toggle').forEach((button) => button.classList.remove('enabled'));
  }
}

const serial = new SerialHeadsetTransport({
  profile: activeProfile,
  onStatus: setStatus,
  onLog: log,
  onPacket(packet) {
    log('rx', `Command 0x${packet.command.toString(16).padStart(4, '0').toUpperCase()} · transfer ${packet.transfer} · ${bytesToHex(packet.payload) || 'empty payload'}`);
    if (packet.command === activeProfile.commands.batteryReply) {
      elements.batteryRaw.textContent = bytesToHex(packet.payload) || 'Empty response';
      const items = packet.payload[0] === 0 ? activeProfile.decode.battery(packet.payload) : null;
      if (items) showBattery(items);
      else { clearTimeout(batteryTimeout); elements.batteryCaption.textContent = 'Battery response could not be read'; }
    } else if (packet.command === activeProfile.commands.noiseStatusReply) {
      const mode = packet.payload[0] === 0 ? activeProfile.decode.noise(packet.payload) : null;
      if (mode) showNoise(mode);
      else { clearTimeout(noiseTimeout); elements.noiseNote.textContent = 'Current mode could not be read.'; }
    } else if (packet.command === activeProfile.commands.featureStatusReply) {
      const features = activeProfile.decode.features(packet.payload);
      features?.forEach(({ id, enabled }) => document.querySelector(`.feature-toggle[data-feature="${id}"]`)?.classList.toggle('enabled', enabled));
      if (features) elements.featureNote.textContent = 'Current settings reported by the earbuds.';
    } else if (packet.command === activeProfile.commands.notificationCapabilitiesReply) {
      const payload = packet.payload;
      if (payload[0] === 0 && payload.length >= 2 + payload[1]) {
        for (const eventId of [1, 3]) {
          if (payload.slice(2, 2 + payload[1]).includes(eventId)) {
            void serial.send(activeProfile.commands.registerNotification, new Uint8Array([eventId])).catch((error) => log('error', error.message));
          }
        }
      }
    } else if (packet.command === activeProfile.commands.notification) {
      const [eventId, ...body] = packet.payload;
      if (eventId === 1) {
        const items = activeProfile.decode.battery(body, 0);
        if (items) { elements.batteryRaw.textContent = bytesToHex(packet.payload); showBattery(items); }
      } else if (eventId === 3) {
        const data = body.length === 2 ? new Uint8Array([1, ...body]) : new Uint8Array(body);
        const mode = activeProfile.decode.noise(data, 0);
        if (mode) showNoise(mode);
      }
    }
  },
});

elements.connect.addEventListener('click', async () => {
  try {
    if (serial.connected) { await serial.disconnect(); log('system', 'Disconnected from earbuds'); }
    else { await serial.connect(); log('system', `Connected to ${activeProfile.name}; reading current state`); await refreshState(); }
  } catch (error) {
    if (error.name !== 'NotFoundError') { log('error', error.message); toast(error.message); }
  }
});

document.querySelectorAll('.mode-option').forEach((button) => button.addEventListener('click', async () => {
  try {
    await serial.send(activeProfile.commands.noise, activeProfile.encode.noise(button.dataset.mode));
    document.querySelectorAll('.mode-option').forEach((item) => { item.classList.remove('selected'); item.setAttribute('aria-pressed', 'false'); });
    elements.noiseNote.textContent = `${button.querySelector('strong').textContent} command sent · awaiting device response.`;
    toast(`${button.querySelector('strong').textContent} command sent`);
    clearTimeout(refreshTimer);
    refreshTimer = setTimeout(() => { void requestNoise().catch((error) => log('error', error.message)); }, 180);
  } catch (error) { log('error', error.message); toast(error.message); }
}));

document.querySelectorAll('.feature-toggle').forEach((button) => button.addEventListener('click', async () => {
  try {
    const enabled = !button.classList.contains('enabled');
    await serial.send(activeProfile.commands.feature, activeProfile.encode.feature(Number(button.dataset.feature), enabled));
    elements.featureNote.textContent = `${button.querySelector('strong').textContent} ${enabled ? 'on' : 'off'} command sent · awaiting response.`;
    toast(`${button.querySelector('strong').textContent} command sent`);
    clearTimeout(refreshTimer);
    refreshTimer = setTimeout(() => { void serial.send(activeProfile.commands.featureStatus, activeProfile.encode.featureStatus([Number(button.dataset.feature)])).catch((error) => log('error', error.message)); }, 180);
  } catch (error) { log('error', error.message); toast(error.message); }
}));

elements.battery.addEventListener('click', async () => {
  try {
    await requestBattery();
    toast('Battery status requested');
  } catch (error) { log('error', error.message); toast(error.message); }
});
elements.noiseRefresh.addEventListener('click', async () => {
  try { await requestNoise(); toast('Current mode requested'); }
  catch (error) { log('error', error.message); toast(error.message); }
});

elements.find.addEventListener('click', async () => {
  try {
    const next = !findEnabled;
    await serial.send(activeProfile.commands.find, activeProfile.encode.find(next));
    findEnabled = next;
    elements.find.classList.toggle('active', findEnabled);
    elements.find.innerHTML = findEnabled ? `Turn off find mode ${icon('power', 17)}` : `Turn on find mode ${icon('arrow', 17)}`;
    elements.findNote.textContent = `Find mode ${next ? 'on' : 'off'} command sent · awaiting device response.`;
    toast(`Find mode ${next ? 'on' : 'off'} command sent`);
  } catch (error) { log('error', error.message); toast(error.message); }
});

$('#clear-log').addEventListener('click', () => { elements.activity.innerHTML = '<div class="empty-log">Activity cleared.</div>'; });
$('#rail-overview').addEventListener('click', () => window.scrollTo({ top: 0, behavior: 'smooth' }));
$('#rail-devices').addEventListener('click', () => $('#device-dialog').showModal());
$('#device-picker').addEventListener('click', () => $('#device-dialog').showModal());
$('#rail-connect').addEventListener('click', () => elements.connect.click());
$('#rail-activity').addEventListener('click', () => $('#activity').scrollIntoView({ behavior: 'smooth', block: 'center' }));
$('#rail-settings').addEventListener('click', () => $('#settings-dialog').showModal());
document.querySelectorAll('[data-close]').forEach((button) => button.addEventListener('click', () => document.getElementById(button.dataset.close).close()));
document.querySelectorAll('.device-list-item').forEach((button) => button.addEventListener('click', async () => {
  if (button.dataset.device === activeProfile.id) { $('#device-dialog').close(); return; }
  if (serial.connected) await serial.disconnect();
  localStorage.setItem('headset-studio-device', button.dataset.device);
  location.reload();
}));
$('#raw-frames-setting').checked = showRawFrames;
$('#raw-frames-setting').addEventListener('change', (event) => {
  showRawFrames = event.target.checked;
  localStorage.setItem('headset-studio-raw-frames', String(showRawFrames));
});
$('#settings-support').textContent = serialSupported ? 'Desktop serial access available' : 'Live connection unavailable here';
$('#compat-banner').hidden = serialSupported;
setStatus('disconnected');

if (!serialSupported) {
  elements.connect.title = connectionHint;
}
