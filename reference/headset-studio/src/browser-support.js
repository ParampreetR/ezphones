export function supportsBluetoothSpp({ userAgent, mobile, serial, secureContext }) {
  const isMobile = mobile ?? /Android|iPhone|iPad|iPod/i.test(userAgent);
  const chromiumVersion = /(?:Chrome|Chromium)\/(\d+)/.exec(userAgent)?.[1];
  const isSupportedBrowser = !/Firefox|OPR\//.test(userAgent) && Number(chromiumVersion) >= 117;
  return !isMobile && isSupportedBrowser && secureContext && typeof serial?.requestPort === 'function';
}
